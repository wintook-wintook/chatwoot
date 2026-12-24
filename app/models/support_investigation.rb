# Investigador de soporte · F6 (docs/soporte_eficiente_plan.md §6): una investigación de un caso, con sus topes y su bitácora.
# La empresa que se investiga sale del CASO, nunca de quien pregunta ni del modelo.
class SupportInvestigation < ApplicationRecord
  STATUSES = %w[running finished stopped].freeze
  STEPS_MAX = 25
  COST_MAX = 0.50
  DAILY_COST_MAX = 5.0

  belongs_to :account
  belongs_to :case_ticket
  belongs_to :requested_by, class_name: 'User', optional: true
  has_many :steps, class_name: 'SupportInvestigationStep', dependent: :delete_all, inverse_of: :support_investigation

  validates :status, inclusion: { in: STATUSES }

  def self.start!(case_ticket:, requested_by: nil)
    raise Support::Investigator::LimitReached, 'Se llegó al tope de gasto de hoy.' if spent_today >= DAILY_COST_MAX

    create!(account: company_of(case_ticket), case_ticket: case_ticket, requested_by: requested_by)
  end

  def self.spent_today = where(created_at: Time.current.beginning_of_day..).sum(:cost_usd)

  # El caso vive en Tickets de Kontrolya; la empresa es la de quien lo levantó primero (otras pueden sumarse al mismo caso).
  def self.company_of(case_ticket)
    unless case_ticket.account_id == Support::Escalation.portal&.account_id
      raise Support::Investigator::Denied, 'Solo se investigan los casos de soporte de Kontrolya.'
    end

    SupportSession.where(case_ticket_id: case_ticket.id).order(:id).first&.account ||
      PortalChatMessage.where(case_ticket_id: case_ticket.id).where.not(support_account_id: nil).order(:id).first&.support_account ||
      raise(Support::Investigator::Denied, 'Este caso no dice de qué empresa es.')
  end

  def spend_step!
    with_lock do
      raise Support::Investigator::LimitReached, 'Esta investigación ya terminó.' unless status == 'running'
      raise Support::Investigator::LimitReached, 'Se acabaron los pasos.' if steps_count >= STEPS_MAX
      raise Support::Investigator::LimitReached, 'Se llegó al tope de gasto.' if cost_usd >= COST_MAX

      update!(steps_count: steps_count + 1)
    end
  end

  def add_cost!(usd) = with_lock { update!(cost_usd: cost_usd + usd.to_d) }
  def finish! = update!(status: 'finished', finished_at: Time.current)
  def stop!(reason) = update!(status: 'stopped', stop_reason: reason.to_s.truncate(255), finished_at: Time.current)
end
