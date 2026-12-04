# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-PAGO-CLI — los avisos de un pago del cliente:
#   remind!   al cliente, 3 días antes y el día de la fecha límite (una vez cada uno; reminded_on), con la liga de
#             su portal para subir el comprobante (CustomerNotice: su conversación más reciente).
#   reported! al responsable, cuando el cliente subió su comprobante (una tarea para revisarlo).
class ClientPayments::Notices
  DAYS_BEFORE = 3

  def initialize(payment)
    @payment = payment
    @account = payment.account
  end

  # Le toca recordatorio hoy: el primero desde 3 días antes; el del día, en la fecha límite (si el primero fue antes).
  def due?(today = Date.current)
    return false unless @payment.status == 'pending'
    return false if today < @payment.due_on - DAYS_BEFORE || today > @payment.due_on

    last = @payment.reminded_on
    last.nil? || (today == @payment.due_on && last < @payment.due_on)
  end

  def remind!(today = Date.current)
    return false unless due?(today)

    contact = @payment.recipient
    CustomerNotice.new(@account, contact, sender: @payment.owner).deliver(reminder_text(today)) if contact
    @payment.update!(reminded_on: today)
    true
  end

  def reported!(contact)
    owner = @payment.owner
    return unless owner

    who = contact&.name || @payment.client_name
    CaseTask.create!(account: @account, assignee: owner, organization_id: @payment.organization_id,
                     contact_id: @payment.contact_id || contact&.id, due_at: Time.current.end_of_day,
                     title: I18n.t('client_payments.task.title', concept: @payment.concept, client: @payment.client_name).first(255),
                     description: I18n.t('client_payments.task.body', who: who))
  end

  private

  def reminder_text(today)
    key = today == @payment.due_on ? 'today' : 'soon'
    I18n.t("client_payments.reminder.#{key}", concept: @payment.concept, amount: amount_text,
                                              date: I18n.l(@payment.due_on, format: '%d/%m/%Y'), url: portal_url)
  end

  def amount_text
    return '' if @payment.amount.blank?

    " por #{ActiveSupport::NumberHelper.number_to_currency(@payment.amount, unit: '$')} #{@payment.currency}"
  end

  def portal_url
    ClientPortalLink.for!(account: @account, organization: @payment.organization,
                          contact: @payment.organization ? nil : @payment.contact).url
  end
end
