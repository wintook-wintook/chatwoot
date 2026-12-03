# CrmZeus O1 — alta, cambio y baja de un catálogo de organizaciones (solo Administrador).
# Lo que ya se usa (organizaciones, cotizaciones, artículos…) no se borra: se desactiva (como CRMZeus/Microsip).
# Cada catálogo define `relation`, `record_params`, `record_json` y `usage_column`.
class Api::V1::Accounts::Crm::CatalogBaseController < Api::V1::Accounts::Crm::BaseController
  before_action :check_admin_access, except: %i[index]
  before_action :set_record, only: %i[update destroy]

  def index
    render json: { items: relation.ordered.map { |record| record_json(record) } }
  end

  def create
    record = relation.new(record_params)
    return render_errors(record) unless record.save

    render json: { item: record_json(record) }, status: :created
  end

  def update
    return render_errors(@record) unless @record.update(record_params)

    render json: { item: record_json(@record) }
  end

  def destroy
    in_use = usage_count(@record)
    return render json: { message: in_use_message(in_use) }, status: :unprocessable_entity if in_use.positive?

    @record.destroy!
    head :ok
  end

  private

  def set_record
    @record = relation.find(params[:id])
  end

  # Usos que impiden borrar: [[cuántos, singular, plural], ...]. Por omisión, las organizaciones que lo tienen; los
  # catálogos que también usan las cotizaciones o los artículos agregan los suyos.
  def usage_parts(record)
    [[Current.account.crm_organizations.where(usage_column => record.id).count, 'organización', 'organizaciones']]
  end

  def usage_count(record)
    @usage_parts = usage_parts(record)
    @usage_parts.sum(&:first)
  end

  def in_use_message(_count)
    "#{used_by_parts(@usage_parts)}; #{deactivate_hint}"
  end

  def deactivate_hint
    'desactívalo en lugar de borrarlo'
  end

  # «Lo usan 2 organizaciones y 1 cotización» (solo los usos que hay).
  def used_by_parts(parts)
    live = parts.select { |count, _singular, _plural| count.positive? }
    items = live.map { |count, singular, plural| "#{count} #{count == 1 ? singular : plural}" }
    "#{live.sum(&:first) == 1 ? 'Lo usa' : 'Lo usan'} #{items.to_sentence(two_words_connector: ' y ', last_word_connector: ' y ')}"
  end

  # Cotizaciones de la cuenta cuyo encabezado apunta al registro.
  def quotes_part(column, record)
    [Current.account.crm_quotes.where(column => record.id).count, 'cotización', 'cotizaciones']
  end

  # «Lo usa 1 organización» / «Lo usan 3 organizaciones».
  def used_by(count, singular, plural)
    count == 1 ? "Lo usa 1 #{singular}" : "Lo usan #{count} #{plural}"
  end
end
