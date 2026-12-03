# CrmZeus K0.1 — almacenes (ABC de master2 7aa2b335c; solo Administrador).
#
#   GET /crm/warehouses · POST /crm/warehouses · PATCH/DELETE /crm/warehouses/:id
class Api::V1::Accounts::Crm::WarehousesController < Api::V1::Accounts::Crm::CatalogBaseController
  def destroy
    return render json: { message: 'El almacén principal no se puede eliminar.' }, status: :unprocessable_entity if @record.is_default?

    super
  end

  private

  def relation
    Current.account.crm_warehouses
  end

  def record_params
    params.require(:warehouse).permit(:name, :short_name, :is_default, :active)
  end

  def record_json(record)
    Crm::CatalogJson.warehouse(record)
  end

  # K0.2 — lo usan las cotizaciones (encabezado o partida), como el `whereIs` de master2 (DCDOCTOS_PDV(_DET)).
  def usage_count(record)
    CrmQuote.where(account_id: record.account_id)
            .where(warehouse_id: record.id)
            .or(CrmQuote.where(account_id: record.account_id, id: CrmQuoteItem.where(warehouse_id: record.id).select(:quote_id)))
            .count
  end

  def in_use_message(count)
    "#{used_by(count, 'cotización', 'cotizaciones')}; desactívalo en lugar de borrarlo"
  end
end
