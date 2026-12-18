# CrmZeus S0.1 — Ajustes › Integraciones › «Sistema administrativo (ERP)» (solo Administrador): la conexión con el ERP
# de la cuenta, una sola. Es la conexión ERP que usa la sincronización (crm_settings.external_db_connection_id); antes se
# elegía en Parámetros de CrmZeus. Por dentro es un registro de external_db_connections (contraseña cifrada, adaptadores
# y prueba de conexión de siempre), así que también aparece en Fuentes de conocimiento › Conexiones ERP.
#
#   GET    /integrations/erp        { connection: {…} | null, company: { name, rfc } | null, linked_count }
#   PUT    /integrations/erp        { connection: { erp_type, engine, host, port, database, company_suffix, username,
#                                   password, tds_version } } → igual que GET (contraseña vacía = conservar la actual)
#   POST   /integrations/erp/test   prueba la conexión guardada → { ok, info, company } o { ok: false, error }
#   DELETE /integrations/erp        la desconecta (y la borra si la creó esta pantalla y nada más la usa)
class Api::V1::Accounts::Integrations::ErpController < Api::V1::Accounts::BaseController
  NAME = 'Sistema administrativo (ERP)'.freeze

  before_action :check_admin_authorization?

  def show
    render json: payload
  end

  def update
    connection = setting.external_db_connection || Current.account.external_db_connections.new(name: free_name)
    connection.assign_attributes(connection_attributes(connection))
    unless CrmSetting::SYNC_ERP_TYPES.include?(connection.erp_type)
      return render(json: { error: I18n.t('integration_apps.erp.invalid_type') }, status: :unprocessable_entity)
    end

    ActiveRecord::Base.transaction do
      connection.save!
      setting.update!(external_db_connection: connection)
    end
    render json: payload
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  def test
    connection = setting.external_db_connection
    return render(json: { ok: false, error: I18n.t('integration_apps.erp.not_connected') }) unless connection

    adapter = ExternalDb::AdapterFactory.build(connection)
    render json: { ok: true, info: adapter.ping, company: company_of(connection) }
  rescue StandardError => e
    render json: { ok: false, error: e.message }
  ensure
    adapter&.close
  end

  def destroy
    connection = setting.external_db_connection
    setting.update!(external_db_connection: nil)
    connection.destroy! if connection && created_here?(connection) && unused?(connection)
    render json: payload
  end

  private

  def setting
    @setting ||= CrmSetting.for_account(Current.account)
  end

  def payload
    connection = setting.external_db_connection
    stored = setting.erp_fingerprint.presence
    { connection: connection && connection_json(connection),
      company: stored&.slice('name', 'rfc'),
      linked_count: connection ? Crm::Sync::Links.new(Current.account).count : 0 }
  end

  # La empresa a la que apunta (nombre y RFC), si ya hay lector para ese ERP; si no, nil.
  def company_of(connection)
    reader = Crm::Sync::Readers.for(connection)
    begin
      reader.company.slice('name', 'rfc')
    ensure
      reader.close
    end
  rescue Crm::Sync::Error
    nil
  end

  def connection_attributes(connection)
    attrs = params.require(:connection).permit(:erp_type, :engine, :host, :port, :database, :company_suffix, :username, :password).to_h
    attrs.delete('password') if attrs['password'].blank? && connection.persisted?
    attrs['company_suffix'] = attrs['company_suffix'].presence if attrs.key?('company_suffix')
    attrs.merge('options' => connection_options(connection, attrs['engine']), 'active' => true, 'read_only' => true)
  end

  # La versión TDS solo aplica a SQL Server; la marca dice que esta pantalla la creó.
  def connection_options(connection, engine)
    options = connection.options.to_h.merge('erp_integration' => true)
    return options.except('tds_version') unless engine == 'mssql'

    options.merge('tds_version' => params.dig(:connection, :tds_version).presence || options['tds_version'] || '7.0')
  end

  def created_here?(connection) = connection.options.to_h['erp_integration'] == true

  def unused?(connection)
    !connection.external_db_queries.exists? && !ErpCollectionBot.exists?(external_db_connection_id: connection.id)
  end

  # El nombre es único por cuenta: si alguien ya usa el de la integración, se numera.
  def free_name
    names = Current.account.external_db_connections.pluck(:name)
    return NAME if names.exclude?(NAME)

    number = 2
    number += 1 while names.include?("#{NAME} #{number}")
    "#{NAME} #{number}"
  end

  def connection_json(conn)
    { id: conn.id, name: conn.name, erp_type: conn.erp_type, engine: conn.engine, host: conn.host, port: conn.port,
      database: conn.database, company_suffix: conn.company_suffix, username: conn.username, has_password: conn.password.present?,
      tds_version: conn.options.to_h['tds_version'], active: conn.active }
  end
end
