# Investigador de soporte · F6 (docs/soporte_eficiente_plan.md §6): una investigación de un caso, con sus topes y su bitácora.
# La empresa que se investiga sale del CASO, o de la revisión si salió de una plática (I2); nunca del modelo.
class SupportInvestigation < ApplicationRecord
  STATUSES = %w[running finished stopped].freeze
  STEPS_MAX = 40 # con 25 casi siempre se le acababan (banco F7, 24/12/2026)
  COST_MAX = 0.50
  DAILY_COST_MAX = 5.0
  # Las de una plática llevan sus propios topes, aparte de los de arriba (docs/dali_investiga_en_la_platica_plan.md D4).
  CHAT_PER_PERSON = 2
  CHAT_PER_COMPANY = 5
  CHAT_DAILY_COST_MAX = 3.0
  CHAT_LOCK = 'support_investigations_chat'.freeze
  STUCK_AFTER = 20.minutes # el proceso se cayó a la mitad: se puede volver a pedir

  belongs_to :account
  belongs_to :case_ticket, optional: true
  belongs_to :support_session, optional: true # solo si salió de una plática
  belongs_to :requested_by, class_name: 'User', optional: true
  has_many :steps, class_name: 'SupportInvestigationStep', dependent: :delete_all, inverse_of: :support_investigation
  has_many :notifications, as: :primary_actor, dependent: :delete_all

  validates :status, inclusion: { in: STATUSES }
  validates :case_ticket, presence: true, unless: :support_session

  scope :from_chat, -> { where.not(support_session_id: nil) }
  scope :today, -> { where(created_at: Time.current.beginning_of_day..) }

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

  # De una plática, sin caso. Solo quien hizo esa revisión y sigue en esa empresa. Si ya hay una en curso de esa revisión, esa misma.
  def self.start_from_chat!(session)
    raise Support::Investigator::Denied, 'Esa persona no está en la empresa.' unless session.account.account_users.exists?(user_id: session.user_id)
    raise Support::Investigator::NotReady, 'Falta el rol de solo lectura.' unless Support::Investigator::Database.role?

    transaction do
      connection.execute("SELECT pg_advisory_xact_lock(hashtext('#{CHAT_LOCK}'))") # el tope de gasto es de todas las empresas juntas
      last = from_chat.where(support_session_id: session.id).order(:id).last
      next last if last&.live_status == 'running'

      check_chat_limits!(session)
      create!(account: session.account, support_session: session, requested_by: session.user)
    end
  end

  # Las que se detuvieron sin gastar (la IA no contestó) no le cuentan a nadie.
  def self.check_chat_limits!(session)
    used = from_chat.today.where.not('support_investigations.status = ? AND cost_usd = 0', 'stopped')
    over = if used.where(requested_by_id: session.user_id).count >= CHAT_PER_PERSON then 'Esa persona ya llegó a su tope de hoy.'
           elsif used.where(account_id: session.account_id).count >= CHAT_PER_COMPANY then 'La empresa ya llegó a su tope de hoy.'
           elsif chat_committed_today + COST_MAX > CHAT_DAILY_COST_MAX then 'Se llegó al tope de gasto de hoy.'
           end
    raise Support::Investigator::LimitReached, over if over
  end

  # Lo gastado hoy en pláticas; una en curso cuenta por lo más que puede gastar.
  def self.chat_committed_today
    from_chat.today.sum { |each| each.live_status == 'running' ? [each.cost_usd, COST_MAX].max : each.cost_usd }
  end

  def self.available_for?(case_ticket)
    company_of(case_ticket).present?
  rescue Support::Investigator::Denied
    false
  end

  def self.spent_today = today.where(support_session_id: nil).sum(:cost_usd)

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

  # La plática espera su respuesta. Con tope, por si el servidor se cayó a la mitad.
  def awaited? = from_chat? && delivered_at.nil? && created_at > STUCK_AFTER.ago

  # Lo ve la persona en su campanita: nada de lo investigado.
  def push_event_data = { id: id }

  def from_chat? = support_session_id.present?

  # La revisión de Dali de donde salió, si la hay: qué se reportó y quién.
  def reported = @reported ||= support_session || SupportSession.where(case_ticket_id: case_ticket_id, account_id: account_id).order(:id).first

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
  # found: confidence, verdict y, si salió de una plática, result
  def finish!(**found) = update!(status: 'finished', finished_at: Time.current, **found)
  def stop!(reason) = update!(status: 'stopped', stop_reason: reason.to_s.truncate(255), finished_at: Time.current)
end
