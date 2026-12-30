# == Schema Information
#
# Table name: support_sessions
#
#  id                     :bigint           not null, primary key
#  checks                 :jsonb            not null
#  closed_at              :datetime
#  findings               :jsonb            not null
#  problem                :text             not null
#  resolution             :text
#  source                 :string           default("panel"), not null
#  still_failing_count    :integer          default(0), not null
#  status                 :string           default("open"), not null
#  suggested_solution_ids :jsonb            not null
#  topic                  :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :bigint           not null
#  case_ticket_id         :bigint
#  solution_id            :bigint
#  user_id                :bigint
#
# Indexes
#
#  index_support_sessions_on_account_id                 (account_id)
#  index_support_sessions_on_account_id_and_created_at  (account_id,created_at)
#  index_support_sessions_on_case_ticket_id             (case_ticket_id)
#  index_support_sessions_on_solution_id                (solution_id)
#  index_support_sessions_on_status_and_created_at      (status,created_at)
#  index_support_sessions_on_user_id                    (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (case_ticket_id => case_tickets.id) ON DELETE => nullify
#  fk_rails_...  (solution_id => support_solutions.id) ON DELETE => nullify
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
class SupportSession < ApplicationRecord
  SOURCES = %w[panel portal].freeze
  # unconfirmed: nadie dijo cómo terminó en CONFIRM_WITHIN (Support::UnconfirmedSessionsJob); no cuenta como resuelta.
  STATUSES = %w[open resolved unresolved escalated unconfirmed].freeze
  CONFIRM_WITHIN = 3.days
  PROBLEM_MAX = 1000
  NOTE_MAX = 2000

  belongs_to :account
  belongs_to :user, optional: true
  belongs_to :solution, class_name: 'SupportSolution', optional: true, inverse_of: :support_sessions
  belongs_to :case_ticket, optional: true

  validates :source, inclusion: { in: SOURCES }
  validates :status, inclusion: { in: STATUSES }
  validates :topic, inclusion: { in: Support::Report::TOPICS }, allow_nil: true
  validates :problem, presence: true, length: { maximum: PROBLEM_MAX }
  validates :resolution, length: { maximum: NOTE_MAX }

  scope :open_sessions, -> { where(status: 'open') }

  def self.open!(account:, problem:, user: nil, source: 'panel', topic: nil)
    create!(account: account, user: user, source: source, topic: topic, problem: problem.to_s.squish.truncate(PROBLEM_MAX))
  end

  def open? = status == 'open'

  # Todavía puede terminar, aunque ya haya pasado a «sin confirmar».
  def endable? = open? || status == 'unconfirmed'

  # Esa persona, en esa empresa, todavía puede decir cómo terminó.
  def awaiting?(person, company_id) = endable? && user_id == person.id && account_id == company_id

  # Guarda una revisión: el resumen en `checks` y sus hallazgos (sin repetir el mismo código del mismo objetivo).
  def record!(report)
    with_lock do
      self.topic ||= report.check
      self.checks = checks + [check_entry(report)]
      self.findings = (findings + findings_of(report)).uniq { |finding| finding.values_at('check', 'target', 'code', 'signature') }
      save!
    end
  end

  def problem_findings = findings.select { |finding| Support::Finding::PROBLEMS.include?(finding['status']) }

  # Lo que explica el problema; un vistazo (*.overview) solo dice cuál bandeja revisar.
  def causes = problem_findings.reject { |finding| finding['code'].to_s.end_with?('.overview') }

  # De qué hallazgo fue la solución cuando dice «Ya quedó»: el que arregló con el botón o, si solo había uno, ese. Con varios no
  # se adivina: se cierra sin aprender.
  def solved_code
    learnable = causes.select { |finding| finding['action'].present? }.pluck('code').uniq
    fixed = SupportFixLog.where(support_session_id: id, undone_at: nil).order(:id).last&.finding_code
    learnable.include?(fixed) ? fixed : (learnable.first if learnable.one?)
  end

  def problem_codes = problem_findings.pluck('code').uniq.sort

  # Lo que a otras empresas les funcionó con el mismo problema (solo aprobadas). Se anota qué se sugirió.
  # Por cada revisión con problemas (su tema y sus códigos), no solo por el primer tema de la sesión: quien empezó por
  # «pantalla» y resultó ser su canal también recibe lo que funcionó con ese canal.
  def suggestions(limit: Support::Solutions::LIMIT)
    found = problem_findings.group_by { |finding| finding['check'].presence || topic }
                            .flat_map { |check, items| Support::Solutions.suggest(topic: check, codes: items.pluck('code'), limit: limit) }
                            .uniq.first(limit)
    update!(suggested_solution_ids: (suggested_solution_ids + found.map(&:id)).uniq) if found.any?
    found
  end

  def resolve!(solution: nil, finding_code: nil, note: nil)
    ensure_endable!
    transaction do
      learned = learn(solution, finding_code, note)
      update!(status: 'resolved', solution: learned, resolution: note.to_s.squish.truncate(NOTE_MAX).presence, closed_at: Time.current)
    end
  end

  def solution_failed!(solution) = solution.record_feedback!(worked: false, account_id: account_id)

  # «Sigue igual»: vuelve a estar abierta.
  def still_failing!
    ensure_endable!
    update!(status: 'open', closed_at: nil, still_failing_count: still_failing_count + 1)
  end

  def unresolved!(note = nil)
    ensure_open!
    update!(status: 'unresolved', resolution: note.to_s.squish.truncate(NOTE_MAX).presence, closed_at: Time.current)
  end

  def escalate!(ticket)
    ensure_open!
    update!(status: 'escalated', case_ticket: ticket, closed_at: Time.current)
  end

  # Dijo «Ya quedó» al aviso de que se corrigió la falla por la que se cerró esta revisión. No se aprende: la arreglamos nosotros.
  def fixed_by!(ticket)
    update!(status: 'resolved') if status == 'escalated' && case_ticket_id == ticket.id
  end

  private

  def check_entry(report)
    { 'check' => report.check, 'target' => report.target, 'status' => report.status, 'codes' => report.problem_codes,
      'at' => Time.current.iso8601 }.compact
  end

  def findings_of(report)
    report.findings.map do |finding|
      finding.to_h.merge('check' => report.check, 'target' => report.target, 'signature' => finding.signature).compact
    end
  end

  def ensure_endable!
    raise ArgumentError, 'Esta revisión ya terminó.' unless endable?
  end

  def ensure_open!
    raise ArgumentError, 'Esta revisión ya terminó.' unless open?
  end

  def learn(solution, finding_code, note)
    if solution
      solution.record_feedback!(worked: true, account_id: account_id)
      solution
    elsif finding_code
      Support::Solutions.learn_from_finding!(self, finding_code)
    elsif note.present?
      Support::Solutions.learn_written!(self, note)
    end
  end
end
