# frozen_string_literal: true

# Vencimientos del cliente — los avisos de un vencimiento, una vez por escalón (notified_days):
#   60, 30 y 7 días antes y el día (o ya vencido): una tarea al responsable para que el cliente lo renueve.
#   30 y 7 días antes y el día: también al cliente, por su conversación (CustomerNotice), con la liga de su portal.
class ClientDeadlines::Notices
  STEPS = [60, 30, 7, 0].freeze
  CLIENT_STEPS = [30, 7, 0].freeze

  def initialize(deadline)
    @deadline = deadline
    @account = deadline.account
  end

  # El escalón de hoy (el más chico que ya se alcanzó), si todavía no se avisó.
  def step(today = Date.current)
    left = @deadline.days_left(today)
    current = STEPS.select { |s| left <= s }.min
    return if current.nil?
    return if @deadline.notified_days && @deadline.notified_days <= current

    current
  end

  def remind!(today = Date.current)
    current = step(today)
    return false unless current

    I18n.with_locale(@account.locale.presence || I18n.default_locale) do
      task!(current, today)
      client!(current) if CLIENT_STEPS.include?(current)
    end
    @deadline.update_columns(notified_days: current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    true
  end

  private

  def task!(current, today)
    owner = @deadline.owner
    return unless owner

    CaseTask.create!(account: @account, assignee: owner, organization_id: @deadline.organization_id,
                     contact_id: @deadline.recipient&.id, due_at: today.in_time_zone.end_of_day,
                     title: I18n.t("client_deadlines.task.#{current.zero? ? 'today' : 'soon'}", name: @deadline.name,
                                                                                                client: client_name, days: current).first(255),
                     description: I18n.t('client_deadlines.task.body', name: @deadline.name, client: client_name, date: date))
  end

  def client!(current)
    contact = @deadline.recipient
    return unless contact

    text = I18n.t("client_deadlines.reminder.#{current.zero? ? 'today' : 'soon'}", name: @deadline.name, date: date,
                                                                                   days: current, url: portal_url)
    CustomerNotice.new(@account, contact, sender: @deadline.owner).deliver(text)
  end

  def client_name = @deadline.organization&.name.to_s

  def date = I18n.l(@deadline.expires_on, format: '%d/%m/%Y')

  def portal_url = ClientPortalLink.for!(account: @account, organization: @deadline.organization, contact: nil).url
end
