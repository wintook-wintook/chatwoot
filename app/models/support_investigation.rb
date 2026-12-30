# Investigador de soporte · F6 (docs/soporte_eficiente_plan.md §6): una investigación de un caso, con sus topes y su bitácora.
# La empresa que se investiga sale del CASO, nunca de quien pregunta ni del modelo.
class SupportInvestigation < ApplicationRecord
  STATUSES = %w[running finished stopped].freeze
  STEPS_MAX = 40 # con 25 casi siempre se le acababan (banco F7, 24/12/2026)
  COST_MAX = 0.50
  DAILY_COST_MAX = 5.0
  STUCK_AFTER = 20.minutes # el proceso se cayó a la mitad: se puede volver a pedir

  belongs_to :account
  belongs_to :case_ticket
  belongs_to :requested_by, class_name: 'User', optional: true
  has_many :steps, class_name: 'SupportInvestigationStep', dependent: :delete_all, inverse_of: :support_investigation

  validates :status, inclusion: { in: STATUSES }

  # Si ya hay una en curso de ese caso, esa misma: dos personas que le dan clic no gastan doble.
  def self.start!(case_ticket:, requested_by: nil)
    company = company_of(case_ticket)
    raise Support::Investigator::LimitReached, 'Se llegó al tope de gasto de hoy.' if spent_today >= DAILY_COST_MAX
    raise Support::Investigator::NotReady, 'Falta el rol de solo lectura.' unless Support::Investigator::Database.role?

    case_ticket.with_lock do
      where(case_ticket_id: case_ticket.id).order(:id).last.then { |last| last if last&.live_status == 'running' } ||
        create!(account: company, case_ticket: case_ticket, requested_by: requested_by)
    end
  end

  def self.available_for?(case_ticket)
    company_of(case_ticket).present?
  rescue Support::Investigator::Denied
    false
  end

  def self.spent_today = where(created_at: Time.current.beginning_of_day..).sum(:cost_usd)

  # El caso vive en Tickets de Kontrolya; la empresa es la de quien lo levantó primero (otras pueden sumarse al mismo caso).
  def self.company_of(case_ticket)
    unless case_ticket.account_id == Support::Escalation.portal&.account_id
      raise Support::Investigator::Denied, 'Solo se investigan los casos de soporte de Kontrolya.'
    end

    first_company(case_ticket) || raise(Support::Investigator::Denied, 'Este caso no dice de qué empresa es.')
  end

  # De la revisión, de la falla nuestra (Support::SystemFault) o de la plática.
  def self.first_company(case_ticket)
    session = SupportSession.where(case_ticket_id: case_ticket.id).order(:id).first
    return session.account if session

    affected = Support::SystemFault.affected(case_ticket).first
    return Account.find_by(id: affected['account_id']) if affected

    PortalChatMessage.where(case_ticket_id: case_ticket.id).where.not(support_account_id: nil).order(:id).first&.support_account
  end

  # La revisión de Dali de donde salió el caso, si la hay: qué se reportó y quién.
  def support_session = @support_session ||= SupportSession.where(case_ticket_id: case_ticket_id, account_id: account_id).order(:id).first

  def spend_step!
    with_lock do
      raise Support::Investigator::LimitReached, 'Esta investigación ya terminó.' unless status == 'running'
      raise Support::Investigator::LimitReached, 'Se acabaron los pasos.' if steps_count >= STEPS_MAX
      raise Support::Investigator::LimitReached, 'Se llegó al tope de gasto.' if cost_usd >= COST_MAX

      update!(steps_count: steps_count + 1)
    end
  end

  def add_cost!(usd) = with_lock { update!(cost_usd: cost_usd + usd.to_d) }
  def running? = status == 'running'
  def live_status = running? && created_at < STUCK_AFTER.ago ? 'stopped' : status
  def finish!(confidence: nil, verdict: nil) = update!(status: 'finished', confidence: confidence, verdict: verdict, finished_at: Time.current)
  def stop!(reason) = update!(status: 'stopped', stop_reason: reason.to_s.truncate(255), finished_at: Time.current)
end
