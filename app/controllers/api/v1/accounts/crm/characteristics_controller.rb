# CrmZeus K0.3 — características con sus valores (ABC de master2 `apiCrm/characteristics`; solo Administrador).
# Los valores llegan en `values_attributes` (con `_destroy`). No se borra la que usa algún artículo.
#
#   GET /crm/characteristics · POST /crm/characteristics · PATCH/DELETE /crm/characteristics/:id
class Api::V1::Accounts::Crm::CharacteristicsController < Api::V1::Accounts::Crm::CatalogBaseController
  private

  def relation
    Current.account.crm_characteristics.includes(:values)
  end

  def record_params
    params.require(:characteristic).permit(:name, values_attributes: %i[id name code position _destroy])
  end

  def record_json(record)
    Crm::CatalogJson.characteristic(record)
  end

  def usage_count(record)
    record.articles.count
  end

  def in_use_message(count)
    "#{used_by(count, 'artículo', 'artículos')}; quítala de esos artículos para poder eliminarla"
  end
end
