# == Schema Information
#
# Table name: quotes
#
#  id                     :bigint           not null, primary key
#  accepted_by_name       :string
#  accepted_signature     :text
#  apply_withholdings     :boolean          default(FALSE), not null
#  client_ref             :string
#  currency               :string(3)        default("MXN"), not null
#  decided_at             :datetime
#  discount_total         :decimal(14, 2)   default(0.0), not null
#  exchange_rates         :jsonb            not null
#  general_condition_text :text
#  notes                  :text
#  number                 :integer          not null
#  order_status           :string
#  outcome_note           :text
#  payment_term_name      :string(60)
#  postponed_until        :date
#  public_token           :string           not null
#  sent_at                :datetime
#  status                 :integer          default("draft"), not null
#  subtotal               :decimal(14, 2)   default(0.0), not null
#  tax_total              :decimal(14, 2)   default(0.0), not null
#  terms                  :text
#  terms_legacy           :boolean          default(FALSE), not null
#  total                  :decimal(14, 2)   default(0.0), not null
#  valid_until            :date
#  version                :integer          default(1), not null
#  viewed_at              :datetime
#  withholding_total      :decimal(14, 2)   default(0.0), not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :bigint           not null
#  assignee_id            :bigint
#  contact_id             :bigint           not null
#  general_condition_id   :bigint
#  opportunity_id         :bigint
#  organization_id        :bigint
#  origin_ticket_id       :bigint
#  outcome_reason_id      :bigint
#  parent_quote_id        :bigint
#  payment_term_id        :bigint
#  price_list_id          :bigint
#  quote_format_id        :bigint
#  route_visit_id         :bigint
#
# Indexes
#
#  index_quotes_on_account_id                         (account_id)
#  index_quotes_on_account_id_and_client_ref          (account_id,client_ref) UNIQUE WHERE (client_ref IS NOT NULL)
#  index_quotes_on_account_id_and_number_and_version  (account_id,number,version) UNIQUE
#  index_quotes_on_account_id_and_order_status        (account_id,order_status)
#  index_quotes_on_account_id_and_status              (account_id,status)
#  index_quotes_on_assignee_id                        (assignee_id)
#  index_quotes_on_contact_id                         (contact_id)
#  index_quotes_on_general_condition_id               (general_condition_id)
#  index_quotes_on_opportunity_id                     (opportunity_id)
#  index_quotes_on_organization_id                    (organization_id)
#  index_quotes_on_origin_ticket_id                   (origin_ticket_id)
#  index_quotes_on_outcome_reason_id                  (outcome_reason_id)
#  index_quotes_on_parent_quote_id                    (parent_quote_id)
#  index_quotes_on_payment_term_id                    (payment_term_id)
#  index_quotes_on_price_list_id                      (price_list_id)
#  index_quotes_on_public_token                       (public_token) UNIQUE
#  index_quotes_on_quote_format_id                    (quote_format_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (assignee_id => users.id) ON DELETE => nullify
#  fk_rails_...  (contact_id => contacts.id)
#  fk_rails_...  (general_condition_id => general_conditions.id) ON DELETE => nullify
#  fk_rails_...  (opportunity_id => case_tickets.id) ON DELETE => nullify
#  fk_rails_...  (organization_id => organizations.id) ON DELETE => nullify
#  fk_rails_...  (origin_ticket_id => case_tickets.id) ON DELETE => nullify
#  fk_rails_...  (outcome_reason_id => case_outcome_reasons.id) ON DELETE => nullify
#  fk_rails_...  (parent_quote_id => quotes.id) ON DELETE => nullify
#  fk_rails_...  (payment_term_id => payment_terms.id) ON DELETE => nullify
#  fk_rails_...  (price_list_id => crm_lookups.id) ON DELETE => nullify
#  fk_rails_...  (quote_format_id => quote_formats.id) ON DELETE => nullify
#

# Plan-Catalogo-Cotizaciones V1 — una cotización. Puede vivir sola (el vendedor
# controla su estado) o ligarse a una oportunidad (`opportunity`, se sincronizan:
# Quotes::OpportunitySync) y/o al caso que la originó (`origin_ticket`: proyecto,
# orden o soporte; al ganarse, sus partidas pasan ahí: Quotes::ApplyToOrigin).
#
# Estados = los de la oportunidad: borrador, enviada, ganada, perdida, pospuesta,
# cancelada. «Vencida» no es estado: una enviada con la vigencia pasada.
class Quote < ApplicationRecord
  OPEN_STATUSES = %w[draft sent].freeze
  LIVE_STATUSES = %w[draft sent postponed].freeze
  CLOSED_STATUSES = %w[won lost cancelled].freeze

  belongs_to :account
  belongs_to :contact
  # Venta en ruta: un pedido es una cotización con order_status (RouteSales::Orders).
  ORDER_STATUSES = %w[to_fulfill in_delivery delivered partial cancelled].freeze
  belongs_to :route_visit, optional: true
  scope :orders, -> { where.not(order_status: nil) }
  scope :not_orders, -> { where(order_status: nil) } # Cotizaciones (los pedidos de ruta van en Ventas › Pedidos)
  include OrganizationLinked # Plan-Organizaciones O2
  include QuoteActivity # Plan Actividad del caso
  belongs_to :assignee, class_name: 'User', optional: true
  belongs_to :opportunity, class_name: 'CaseTicket', optional: true
  belongs_to :origin_ticket, class_name: 'CaseTicket', optional: true
  belongs_to :parent_quote, class_name: 'Quote', optional: true
  belongs_to :outcome_reason, class_name: 'CaseOutcomeReason', optional: true
  belongs_to :quote_format, optional: true # Cotizaciones › Formatos (sin él, el de por omisión)
  # Catálogos › Condiciones de pago: la elegida y la copia de su nombre (la que sale en el documento).
  belongs_to :payment_term, optional: true
  # Catálogos › Condiciones generales: la elegida y la copia de su contenido. terms_legacy: enviada o cerrada antes
  # de esto (sus condiciones escritas tapan las del formato, como antes; Quotes::Document#terms).
  belongs_to :general_condition, optional: true
  # Migración CRM Zeus: la lista de precios de la cotización (crm_lookups kind price_list); sin ella, el precio base.
  belongs_to :price_list, class_name: 'CrmLookup', optional: true
  has_many :items, -> { order(:position, :id) }, class_name: 'QuoteItem', dependent: :destroy, inverse_of: :quote
  # Plan-Organizador-Sectores F1.6 — cobro por hitos (anticipo, avances, finiquito).
  has_many :milestones, -> { order(:position, :id) }, class_name: 'QuoteMilestone', dependent: :destroy, inverse_of: :quote

  has_secure_token :public_token

  enum status: { draft: 0, sent: 1, won: 2, lost: 3, postponed: 4, cancelled: 5 }

  before_validation :assign_number, on: :create
  validate -> { errors.add(:quote_format, :invalid) if quote_format && quote_format.account_id != account_id }
  validate -> { errors.add(:price_list, :invalid) if price_list && (!price_list.price_list? || price_list.account_id != account_id) }
  before_validation -> { self.currency = currency.to_s.upcase.presence || 'MXN' }
  before_save -> { self.payment_term_name = payment_term&.name }, if: :payment_term_id_changed?
  before_save -> { self.general_condition_text = general_condition&.body }, if: :general_condition_id_changed?
  # Tipo de cambio (2026-12-08): nace con el del catálogo de Monedas; luego se ajusta en la cotización (Quotes::Exchange).
  before_create -> { self.exchange_rates = Quotes::Exchange.catalog_rates(account) if exchange_rates.blank? && account }
  # Plan-Organizaciones O3 — enviada → prospecto; aceptada → cliente (si la regla está encendida).
  after_commit -> { Organizations::StageRules.call(:prospect_on_quote_sent, self) },
               on: %i[create update], if: -> { saved_change_to_status? && sent? }
  # La armó un agente listo: a los N días le pregunta por ella (Motor2::QuoteFollowUpJob).
  after_commit -> { Motor2::QuoteFollowUpJob.schedule(self) }, on: %i[create update], if: -> { saved_change_to_status? && sent? }
  after_commit -> { Organizations::StageRules.call(:customer_on_quote_accepted, self) },
               on: %i[create update], if: -> { saved_change_to_status? && won? }

  validates :currency, format: { with: /\A[A-Z]{3}\z/ }
  # Condiciones adicionales: el mismo tope que las del formato y las condiciones generales. Solo al cambiarlas, para
  # no trabar al editar otra cosa una que ya tuviera más.
  validates :terms, length: { maximum: GeneralCondition::BODY_MAX }, if: :terms_changed?
  validate :links_belong_to_account

  scope :live, -> { where(status: LIVE_STATUSES) }
  scope :open_quotes, -> { where(status: OPEN_STATUSES) }
  scope :expired, -> { sent.where(valid_until: ...Date.current) }

  # Lo vendido sin IVA: subtotal menos descuentos (lo que cuenta en ventas y presupuesto).
  def net_total
    (subtotal - discount_total).round(2)
  end

  def folio
    base = format('COT-%04d', number)
    version > 1 ? "#{base} v#{version}" : base
  end

  # Plan-Servicio-Taller-Equipos T3 — la de una orden de taller con varias partidas se autoriza por partes.
  def by_parts? = origin_ticket&.workshop? == true && items.size > 1

  def open?
    OPEN_STATUSES.include?(status)
  end

  def live?
    LIVE_STATUSES.include?(status)
  end

  def expired?
    sent? && valid_until.present? && valid_until < Date.current
  end

  def editable?
    draft? || sent?
  end

  # Suma las partidas: subtotal (sin descuento), descuento, impuestos y total.
  # { 'Ret. IVA 10.67 %' => 106.67, … } — lo retenido por cada retención (vacío si no aplica).
  def withholding_breakdown
    return {} unless apply_withholdings? && withholding_total.positive?

    items.each_with_object(Hash.new(0)) do |item, sums|
      Array(item.withholdings).each { |row| sums[row['name']] += (item.net_amount * row['percent'].to_d / 100).round(2) }
    end
  end

  def recalculate!
    rows = items.reload
    gross = rows.sum { |item| item.quantity * item.unit_price }
    net = rows.sum(&:net_amount)
    tax = rows.sum(&:tax_amount)
    withheld = apply_withholdings? ? rows.sum(&:withholding_amount) : 0 # solo persona moral (Quotes::Withholdings)
    update!(subtotal: gross.round(2), discount_total: (gross - net).round(2), tax_total: tax.round(2),
            withholding_total: withheld.round(2), total: (net + tax - withheld).round(2))
    mirror_amount_on_opportunity
  end

  private

  # Con una sola cotización, la oportunidad abierta lleva su monto (espejo), SIN IVA:
  # el monto de las oportunidades es siempre antes de impuestos (presupuesto e informes).
  def mirror_amount_on_opportunity
    return if opportunity.nil? || opportunity.closed? || opportunity.cancelled?
    return unless opportunity.quotes.count == 1

    opportunity.update!(amount: net_total, currency: currency)
  end

  def assign_number
    self.number ||= parent_quote&.number || (account.quotes.maximum(:number).to_i + 1)
  end

  def links_belong_to_account
    %i[contact origin_ticket payment_term general_condition].each do |link|
      errors.add(link, 'no es de la cuenta') if foreign?(public_send(link))
    end
    errors.add(:opportunity, 'no es una oportunidad de la cuenta') if opportunity && (foreign?(opportunity) || !opportunity.commercial?)
  end

  def foreign?(record)
    record.present? && record.account_id != account_id
  end
end
