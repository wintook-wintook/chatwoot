# CrmZeus S0.1 — Ajustes › Integraciones › «Sistema administrativo (ERP)» (solo Administrador): la conexión con el ERP
# de la cuenta, una sola, la que usa la sincronización. Es independiente de Fuentes de conocimiento › Conexiones ERP:
# vive en crm_settings.erp_connection (Crm::Sync::ErpConnection).
#
#   GET    /integrations/erp        { connection: {…} | null, company: { name, rfc } | null, linked_count }
#   PUT    /integrations/erp        { connection: { erp_type, engine, host, port, database, company_suffix, username,
#                                   password, tds_version } } → igual que GET (contraseña vacía = conservar la actual)
#   POST   /integrations/erp/test   prueba la conexión guardada → { ok, info, company } o { ok: false, error }
#   DELETE /integrations/erp        la desconecta
class Api::V1::Accounts::Integrations::ErpController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?

  def show
    render json: payload
  end

  def update
    Crm::Sync::ErpConnection.save!(Current.account, connection_params)
    render json: payload
  rescue Crm::Sync::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def test
    connection = Crm::Sync::ErpConnection.for(Current.account)
    return render(json: { ok: false, error: I18n.t('integration_apps.erp.not_connected') }) unless connection

    adapter = ExternalDb::AdapterFactory.build(connection)
    render json: { ok: true, info: adapter.ping, company: company_of(connection) }
  rescue StandardError => e
    render json: { ok: false, error: e.message }
  ensure
    adapter&.close
  end

  def destroy
    Crm::Sync::ErpConnection.disconnect!(Current.account)
    render json: payload
  end

  private

  def payload
    connection = Crm::Sync::ErpConnection.json(Current.account)
    stored = Current.account.crm_setting&.erp_fingerprint.presence
    { connection: connection, company: stored&.slice('name', 'rfc'),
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

  def connection_params
    params.require(:connection).permit(*Crm::Sync::ErpConnection::FIELDS, :password).to_h
  end
end
