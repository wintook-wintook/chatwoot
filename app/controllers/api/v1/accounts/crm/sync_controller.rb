# CrmZeus S1 — sincronización desde el ERP (solo Administrador), como la pantalla syncUM de master2: el navegador pide
# los datos del ERP y luego manda un renglón a la vez, con su bitácora.
#
#   GET  /crm/sync/catalogs             datos del ERP por sección (revisa antes que sea la misma empresa)
#   PUT  /crm/sync/catalogs/:section    { row: {...} } → { ok: true } o { error: "…" } (siempre 200, como master2)
#   POST /crm/sync/unlink               «Desligar todo»
class Api::V1::Accounts::Crm::SyncController < Api::V1::Accounts::Crm::BaseController
  ROW_FIELDS = %w[erp_id name code symbol amount_in_words iso_code characteristic_erp_id characteristic].freeze

  before_action :check_admin_access

  def catalogs
    guard = Crm::Sync::CompanyGuard.new(setting)
    connection = guard.connection
    reader = Crm::Sync::Readers.for(connection)
    begin
      company = reader.company
      guard.check!(company, connection.erp_type)
      render json: { company: company, erp_type: connection.erp_type, sections: reader.catalogs }
    ensure
      reader.close
    end
  rescue Crm::Sync::CompanyGuard::Mismatch => e
    render json: { message: e.message, company_mismatch: true }, status: :unprocessable_entity
  rescue Crm::Sync::Error => e
    render json: { message: e.message }, status: :unprocessable_entity
  rescue StandardError => e
    Rails.logger.warn "[CrmZeus sync] #{e.class}: #{e.message}"
    render json: { message: "No se pudo leer el ERP: #{e.message}" }, status: :unprocessable_entity
  end

  def write_catalog
    Crm::Sync::CatalogWriter.new(Current.account).write(params[:section], row_params)
    render json: { ok: true }
  rescue Crm::Sync::Error => e
    render json: { ok: false, error: e.message }
  end

  def unlink
    Crm::Sync::Links.new(Current.account).unlink_all!
    render json: { ok: true, linked_count: 0 }
  end

  private

  def setting
    CrmSetting.for_account(Current.account)
  end

  def row_params
    params.require(:row).permit(*ROW_FIELDS).to_h
  end
end
