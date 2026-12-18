# == Schema Information
#
# Table name: organizations
#
#  id                 :bigint           not null, primary key
#  address            :text
#  became_customer_at :datetime
#  became_prospect_at :datetime
#  cfdi_use           :string(4)
#  charge_taxes       :boolean          default(TRUE), not null
#  credit_limit       :decimal(14, 2)   default(0.0), not null
#  custom_attributes  :jsonb            not null
#  email              :string
#  email_domain       :string
#  hourly_rate        :decimal(14, 2)
#  internal_use       :boolean          default(FALSE), not null
#  invoice_email      :string
#  key                :string(20)
#  kind               :integer          default("company"), not null
#  legal_name         :string(100)
#  name               :string           not null
#  notes              :text
#  phone_number       :string
#  respect_seller     :boolean          default(FALSE), not null
#  sat_payment_form   :string(3)
#  stage              :integer          default("prospect"), not null
#  status             :string(1)        default("active"), not null
#  suspended_on       :date
#  suspension_reason  :string(250)
#  website            :string
#  withholds_taxes    :boolean          default(FALSE), not null
#  erp_id             :string
#  erp_synced_at      :datetime
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  account_id         :bigint           not null
#  collector_id       :bigint
#  created_by_id      :bigint
#  currency_id        :bigint
#  customer_type_id   :bigint
#  industry_id        :bigint
#  origin_id          :bigint
#  owner_id           :bigint
#  payment_term_id    :bigint
#  rating_id          :bigint
#  tax_id             :string
#  updated_by_id      :bigint
#  zone_id            :bigint
#
# Indexes
#
#  index_organizations_internal_use              (account_id) WHERE internal_use
#  index_organizations_on_erp_id                 (account_id,erp_id) UNIQUE WHERE (erp_id IS NOT NULL)
#  index_organizations_on_account_id             (account_id)
#  index_organizations_on_account_id_and_stage   (account_id,stage)
#  index_organizations_on_account_id_and_tax_id  (account_id,tax_id) UNIQUE WHERE (tax_id IS NOT NULL)
#  index_organizations_on_owner_id               (owner_id)
#  index_organizations_on_payment_term_id        (payment_term_id)
#  index_organizations_unique_company_name       (account_id, lower((name)::text)) UNIQUE WHERE (kind = 0)
#  index_organizations_unique_key                (account_id, lower((key)::text)) UNIQUE WHERE (key IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (collector_id => crm_lookups.id) ON DELETE => nullify
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (currency_id => crm_currencies.id) ON DELETE => nullify
#  fk_rails_...  (customer_type_id => crm_lookups.id) ON DELETE => nullify
#  fk_rails_...  (industry_id => crm_lookups.id) ON DELETE => nullify
#  fk_rails_...  (origin_id => crm_lookups.id) ON DELETE => nullify
#  fk_rails_...  (owner_id => users.id) ON DELETE => nullify
#  fk_rails_...  (payment_term_id => payment_terms.id) ON DELETE => nullify
#  fk_rails_...  (rating_id => crm_lookups.id) ON DELETE => nullify
#  fk_rails_...  (updated_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (zone_id => crm_lookups.id) ON DELETE => nullify
#
# Plan-Organizaciones O1 — la empresa o el público en general detrás de los contactos.
#
# Dos cosas aparte:
#   stage  prospecto o cliente: lo que cambia con el tiempo. Pasar a cliente solo cambia
#          esto (y la fecha); lo demás queda igual.
#   kind   empresa (se le factura: RFC y datos fiscales; incluye persona física con RFC) o
#          público en general (sin factura).
# El contacto apunta a una sola organización (contacts.organization_id); sin ella es
# «contacto», como siempre.
class Organization < ApplicationRecord
  belongs_to :account
  belongs_to :owner, class_name: 'User', optional: true
  # Catálogos › Condiciones de pago: la que toman sus cotizaciones nuevas (PaymentTerm.for_client).
  belongs_to :payment_term, optional: true
  has_many :contacts, dependent: :nullify
  # Contactos de otras organizaciones que también trabajan con esta (contador, compras…), 2026-12-09.
  has_many :contact_organizations, dependent: :destroy
  has_many :related_contacts, through: :contact_organizations, source: :contact
  # Su contacto principal (2026-12-07): a él van los avisos de lo que es de la organización y no tiene contacto.
  belongs_to :primary_contact, class_name: 'Contact', optional: true
  validate :primary_contact_is_ours, if: :will_save_change_to_primary_contact_id?
  has_many :events, class_name: 'OrganizationEvent', dependent: :destroy
  has_many :client_deadlines, dependent: :destroy # Vencimientos del cliente (e.firma, CSD…)

  # Migración CRM Zeus F1 — campos de la organización de CRM Zeus, con el nombre que usa la sincronización con
  # Microsip. Lo que Kontrolya ya tenía se queda con su nombre: name (= trade_name), phone_number (= phone),
  # stage (= organization_type), owner_id (= seller: el vendedor es el responsable) y payment_term_id.
  LOOKUP_REFERENCES = %i[customer_type rating industry origin zone collector].freeze
  LOOKUP_REFERENCES.each { |name| belongs_to name, class_name: 'CrmLookup', optional: true }
  belongs_to :currency, class_name: 'CrmCurrency', optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :updated_by, class_name: 'User', optional: true
  has_many :addresses, -> { order(is_primary: :desc, id: :asc) }, class_name: 'CrmOrganizationAddress',
                                                                  inverse_of: :organization, dependent: :destroy

  enum stage: { prospect: 0, customer: 1 }
  enum kind: { company: 0, general_public: 1 }
  # «Estatus» (no «Estado», que se confunde con la etapa): mismas letras que ESTATUS de Microsip.
  enum status: { active: 'A', credit_suspended: 'C', sales_suspended: 'V', delinquent: 'M', inactive: 'B' }, _prefix: :status

  before_validation :normalize

  validates :name, presence: true, length: { maximum: 200 }
  # Nombre único por cuenta, salvo «público en general» (una por contacto, con su nombre).
  validates :name, uniqueness: { scope: :account_id, case_sensitive: false }, unless: :general_public?
  validates :tax_id, uniqueness: { scope: :account_id, case_sensitive: false }, allow_nil: true
  validates :key, length: { maximum: 20 }, uniqueness: { scope: :account_id, case_sensitive: false }, allow_nil: true
  validates :legal_name, length: { maximum: 100 }
  validates :cfdi_use, length: { maximum: 4 }
  validates :sat_payment_form, length: { maximum: 3 }
  validates :credit_limit, numericality: { greater_than_or_equal_to: 0 }
  validates :suspension_reason, length: { maximum: 250 }
  validate :lookups_of_their_kind
  validate :owner_in_account
  validate -> { errors.add(:payment_term_id, 'no es de la cuenta') if payment_term && payment_term.account_id != account_id }

  scope :ordered, -> { order(:name) }
  # «Uso interno»: la propia empresa (sucursales, áreas). Se marca en Ajustes › Tu empresa › Uso interno.
  scope :internal_use, -> { where(internal_use: true) }
  scope :external, -> { where(internal_use: false) }

  # Ajustes › Tu empresa › Uso interno: deja marcadas exactamente esas (de la cuenta) y desmarca las demás.
  def self.set_internal_use!(account, ids)
    ids = account.organizations.where(id: Array(ids).map(&:to_i)).pluck(:id)
    account.organizations.where(internal_use: true).where.not(id: ids).update_all(internal_use: false) # rubocop:disable Rails/SkipsModelValidations
    account.organizations.where(id: ids).update_all(internal_use: true) # rubocop:disable Rails/SkipsModelValidations
    account.reload
  end

  def self.search(term)
    return all if term.blank?

    like = "%#{sanitize_sql_like(term.to_s.strip)}%"
    where('organizations.name ILIKE :q OR organizations.tax_id ILIKE :q OR organizations.email_domain ILIKE :q', q: like)
  end

  # Nueva desde un contacto: con el nombre de empresa que llegue en attrs[:name] (lista fría, cobranza) es empresa;
  # sin él, público en general con el nombre del contacto. El campo «Empresa» del contacto ya no se usa.
  def self.build_for(contact, attrs = {})
    company = attrs[:name].to_s.strip.presence
    new({ account: contact.account, name: company || contact.name, kind: company ? :company : :general_public,
          email_domain: contact.email.to_s.split('@')[1] }.merge(attrs.compact))
  end

  # reason: la regla automática que lo hizo (Organizations::StageRules); sin ella, a mano.
  # data: lo extra del evento (CrmZeus E2: crmzeus_id y notas del alta en Kontrolya CRM Administrativo).
  def change_stage!(new_stage, user, reason: nil, data: {})
    return if stage == new_stage.to_s

    ensure_can_go_back_to_prospect!(new_stage)
    from = stage
    self.stage = new_stage
    self.became_customer_at ||= Time.current if customer?
    transaction do
      save!
      events.create!(user: user, action: 'stage', data: { from: from, to: stage, reason: reason }.compact.merge(data))
    end
  end

  # CrmZeus E2: un cliente ligado a Kontrolya CRM Administrativo no regresa a prospecto (allá ya es cliente).
  def ensure_can_go_back_to_prospect!(new_stage)
    return unless new_stage.to_s == 'prospect' && crmzeus_id.present?

    errors.add(:base, I18n.t('organizations.errors.crmzeus_linked'))
    raise ActiveRecord::RecordInvalid, self
  end

  # «Estatus» en palabras (Dali, agentes): «activa», «morosa»…
  STATUS_LABELS = { 'active' => 'activa', 'credit_suspended' => 'crédito suspendido', 'sales_suspended' => 'ventas suspendidas',
                    'delinquent' => 'morosa', 'inactive' => 'inactiva' }.freeze

  def status_label = STATUS_LABELS[status]

  # Lo que Dali sabe de la organización (Migración CRM Zeus F2): datos comerciales y de crédito, sin vacíos.
  def assistant_brief
    { id: id, name: name, legal_name: legal_name, tax_id: tax_id, stage: stage, status: status_label,
      seller: owner&.name, industry: industry_name, customer_type: customer_type&.name, zone: zone&.name,
      credit_limit: credit_limit.to_f.positive? ? credit_limit.to_f : nil, payment_term: payment_term&.name,
      suspension_reason: status_active? ? nil : suspension_reason }.compact
  end

  # Giro por nombre (importar CSV, formulario de texto): la opción del catálogo «Giro», creándola si no existe.
  def industry_name = industry&.name

  def industry_name=(value)
    name = value.to_s.strip.first(100)
    self.industry = name.presence && (
      CrmLookup.where(account_id: account_id, kind: :industry).where('lower(name) = ?', name.downcase).first ||
      CrmLookup.new(account_id: account_id, kind: :industry, name: name)
    )
  end

  # A quién avisarle por la organización: su contacto principal o, si no hay, el que platicó más reciente.
  def main_contact
    return primary_contact if primary_contact && primary_contact.organization_id == id

    contacts.order(Arel.sql('last_activity_at DESC NULLS LAST'), :id).first
  end

  private

  def primary_contact_is_ours
    return if primary_contact.nil? || primary_contact.organization_id == id

    errors.add(:primary_contact_id, I18n.t('client_records.errors.primary_not_ours'))
  end

  def normalize
    self.name = name.to_s.strip
    %i[website email_domain phone_number key legal_name email invoice_email].each do |field|
      self[field] = self[field].to_s.strip.presence
    end
    self.email_domain = email_domain&.downcase
    # Público en general no factura: sin RFC.
    self.tax_id = general_public? ? nil : tax_id.to_s.strip.upcase.presence
    stamp_stage
  end

  # Cada subcatálogo solo acepta opciones de su lista y de la cuenta.
  def lookups_of_their_kind
    LOOKUP_REFERENCES.each do |name|
      lookup = public_send(name)
      next if lookup.nil? || (lookup.kind == name.to_s && lookup.account_id == account_id)

      errors.add(:"#{name}_id", 'no es de esa lista')
    end
  end

  def stamp_stage
    self.became_prospect_at ||= Time.current
    self.became_customer_at ||= Time.current if customer?
  end

  def owner_in_account
    return if owner_id.nil? || account.account_users.exists?(user_id: owner_id)

    errors.add(:owner_id, 'no es un usuario de la cuenta')
  end
end
