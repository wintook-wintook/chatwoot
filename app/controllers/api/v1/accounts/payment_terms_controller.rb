# Catálogos › Condiciones de pago («Contado», «Crédito 30 días»…): las que se eligen en la cotización y en el cliente.
#
#   GET    /payment_terms            todas, con cuántas cotizaciones y clientes usan cada una, y las comunes que faltan
#   POST   /payment_terms            PATCH /payment_terms/:id
#   DELETE /payment_terms/:id        solo si nadie la usa (si no: desactivarla)
#   POST   /payment_terms/presets    { names: [...] } agrega las comunes (PaymentTerm::PRESETS)
#
# La consulta quien ve cotizaciones o clientes; la cambia quien edita el catálogo (Ventas en «Todo»).
class Api::V1::Accounts::PaymentTermsController < Api::V1::Accounts::BaseController
  before_action :check_read_access, only: :index
  before_action :check_write_access, except: :index
  before_action :set_term, only: %i[update destroy]

  def index
    render json: payload
  end

  def create
    term = Current.account.payment_terms.new(term_params)
    term.save ? render(json: payload, status: :created) : render_errors(term)
  end

  def update
    @term.update(term_params) ? render(json: payload) : render_errors(@term)
  end

  def destroy
    return render_error(I18n.t('payment_terms.in_use')) if @term.in_use?

    @term.destroy!
    render json: payload
  end

  def presets
    names = PaymentTerm::PRESETS & Array(params[:names]).map(&:to_s)
    existing = Current.account.payment_terms.pluck(:name).map(&:downcase)
    names.reject { |name| existing.include?(name.downcase) }.each { |name| Current.account.payment_terms.create!(name: name) }
    render json: payload
  end

  private

  def check_read_access
    render_access_denied unless access_grant.case_area_allowed? || access_grant.allowed?(:clients)
  end

  def check_write_access
    render_access_denied unless access_grant.catalog_writable?
  end

  def set_term
    @term = Current.account.payment_terms.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('payment_terms.not_found') }, status: :not_found
  end

  def term_params
    # Migración CRM Zeus F2 — pronto pago y parcialidades (como las condiciones de pago de CRM Zeus).
    params.require(:payment_term).permit(:name, :active, :is_default, :early_payment_discount_percent, :early_payment_days,
                                         installments_attributes: %i[id days percent position _destroy])
  end

  def payload
    terms = Current.account.payment_terms.includes(:installments).ordered.to_a
    names = terms.map { |term| term.name.downcase }
    { payment_terms: terms_json(terms), presets: PaymentTerm::PRESETS.reject { |name| names.include?(name.downcase) },
      can_edit: access_grant.catalog_writable? }
  end

  def terms_json(terms)
    quotes = uses(Current.account.quotes)
    clients = uses(Current.account.organizations)
    terms.map do |term|
      term.slice(:id, :name, :active, :is_default, :early_payment_days)
          .merge(early_payment_discount_percent: term.early_payment_discount_percent.to_f,
                 installments: term.installments.map { |i| { id: i.id, days: i.days, percent: i.percent.to_f, position: i.position } },
                 quotes: quotes[term.id].to_i, clients: clients[term.id].to_i)
    end
  end

  # { payment_term_id => cuántos la usan }
  def uses(scope) = scope.where.not(payment_term_id: nil).group(:payment_term_id).count

  def render_error(message)
    render json: { error: message }, status: :unprocessable_entity
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end
end
