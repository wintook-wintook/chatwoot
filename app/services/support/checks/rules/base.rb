# Soporte eficiente · F8 (docs/soporte_eficiente_plan.md): lo común de las reglas de Cotizaciones, Contratos, Portal del cliente,
# Google Drive y Visitas. Cada una define MODULE_KEY y #call; ninguna manda ni cambia nada.
class Support::Checks::Rules::Base
  STUCK_AFTER = 15.minutes

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  private

  def report(target, findings) = Support::Report.new(check: 'module_rules', target: target, findings: findings.flatten.compact)
  def finding(key, status, title, **) = Support::Finding.new(code: "rules.#{self.class::MODULE_KEY}.#{key}", status: status, title: title, **)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def day(date) = date.strftime('%d/%m/%Y')
  def today = Time.current.in_time_zone(@zone).to_date
  def like(text) = "%#{ActiveRecord::Base.sanitize_sql_like(text.to_s.squish)}%"
  def sales_writer? = @grant.admin? || @grant.writable?(:sales)

  # Los contactos y organizaciones que ve en Clientes («solo lo suyo» incluido).
  def visible_contacts = @grant.allowed?(:clients) ? @grant.contacts(@account.contacts) : @account.contacts.none
  def visible_organizations = @grant.allowed?(:clients) ? Organizations::Visible.scope(@account, @grant, @user) : @account.organizations.none

  # «de Acme»: por el nombre del contacto o el de su organización, sobre lo que ya ve.
  def of_client(scope, name)
    scope.left_joins(:contact, :organization)
         .where('contacts.name ILIKE :name OR organizations.name ILIKE :name', name: like(name))
  end

  # El mensaje con el que se mandó una liga (se reconoce por la liga misma) y cómo le fue.
  def message_with(link, contact_id)
    return if link.blank? || contact_id.blank?

    @account.messages.outgoing.where(conversation_id: @account.conversations.where(contact_id: contact_id).select(:id), private: false)
            .where('messages.content LIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(link)}%").order(:id).last
  end

  def message_finding(message, what)
    return failed_message(message, what) if message.failed?

    if message.progress? && message.created_at < STUCK_AFTER.ago
      return finding('message_stuck', 'warn', "#{what} se quedó «enviándose» desde el #{at(message.created_at)}",
                     detail: 'No salió ni dio error: suele ser una falla del sistema.', action: 'Vuelve a mandarla; si se repite, levanta un caso.')
    end

    state = { 'read' => 'y ya la leyó', 'delivered' => 'y le llegó' }.fetch(message.status, 'y salió sin error')
    finding('message_ok', 'ok', "#{what} se mandó el #{at(message.created_at)} #{state}")
  end

  # El motivo del proveedor, con el mismo código que la revisión de mensajes (así aprende de las soluciones pasadas).
  def failed_message(message, what)
    base = Support::ErrorCatalog.translate(provider: Support::ErrorCatalog.provider_for(message.inbox), error: message.external_error)
    Support::Finding.new(**base.to_h.symbolize_keys, detail: ["#{what} no salió el #{at(message.created_at)}", base.detail].compact.join(' · '))
  end

  # Un mensaje normal ahí no saldría: en WhatsApp pasaron las 24 horas.
  def closed_window(conversation, what)
    return if conversation.nil? || conversation.can_reply?

    finding('window_closed', 'fail', "Si #{what} ahora, no le va a llegar: pasaron más de 24 horas desde su último mensaje",
            detail: 'WhatsApp solo deja mandar plantillas aprobadas después de 24 horas, y la liga va en un mensaje normal.',
            action: 'Mándale una plantilla para que conteste y después la liga, o cópiala y envíasela por otro medio.')
  end
end
