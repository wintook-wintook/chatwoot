# frozen_string_literal: true

# @query_databases
# Conexión read-only a la base de datos de un ERP del cliente (Firebird/SQL Server).
# La contraseña se guarda cifrada (2026-12-11, Tablero de control BI0: antes iba en texto plano): `password` la
# entrega ya descifrada a los adaptadores; las de antes, en claro, se siguen leyendo y se cifran al guardarlas o con
# `rake external_db:encrypt_passwords`. Nunca se exponen en logs ni en el JSON.
#
# == Schema Information
#
# Table name: external_db_connections
#
#  id                     :bigint           not null, primary key
#  active                 :boolean          default(TRUE), not null
#  company_suffix         :string
#  complementary_database :string
#  crm_database           :string
#  crm_host               :string
#  crm_password           :string
#  crm_port               :integer
#  crm_username           :string
#  database               :string           not null
#  engine                 :integer          default("firebird"), not null
#  erp_type               :integer          default("generic"), not null
#  host                   :string           not null
#  name                   :string           not null
#  options                :jsonb            not null
#  password               :string
#  port                   :integer          not null
#  read_only              :boolean          default(TRUE), not null
#  username               :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :bigint           not null
#
# Indexes
#
#  index_external_db_connections_on_account_id_and_name  (account_id,name) UNIQUE
#
class ExternalDbConnection < ApplicationRecord
  belongs_to :account
  has_many :external_db_queries, dependent: :destroy

  enum engine: { firebird: 0, mssql: 1 }
  # Tipo de ERP → determina la librería de consultas a sembrar (F6).
  enum erp_type: { generic: 0, sae: 1, microsip: 2, contpaq: 3, mybusiness: 4 }, _prefix: :erp # 4: CrmZeus S0

  validates :name, presence: true, uniqueness: { scope: :account_id }
  validates :engine, presence: true
  validates :host, presence: true
  validates :port, presence: true, numericality: { only_integer: true, greater_than: 0 }
  validates :database, presence: true

  validate :engine_matches_erp

  scope :active, -> { where(active: true) }

  # Motores en que viene cada ERP (CrmZeus S1): Microsip solo Firebird; SAE, Firebird o SQL Server; CONTPAQi y
  # MyBusiness POS solo SQL Server. Genérico, cualquiera.
  ERP_ENGINES = { 'microsip' => %w[firebird], 'contpaq' => %w[mssql], 'mybusiness' => %w[mssql] }.freeze
  ENGINE_NAMES = { 'firebird' => 'Firebird', 'mssql' => 'SQL Server' }.freeze

  ENCRYPTED = 'enc:'

  def password=(value)
    super(value.blank? || value.to_s.start_with?(ENCRYPTED) ? value : "#{ENCRYPTED}#{self.class.encryptor.encrypt_and_sign(value.to_s)}")
  end

  def password
    raw = super
    return raw unless raw.to_s.start_with?(ENCRYPTED)

    self.class.encryptor.decrypt_and_verify(raw.delete_prefix(ENCRYPTED))
  rescue ActiveSupport::MessageEncryptor::InvalidMessage, ActiveSupport::MessageVerifier::InvalidSignature
    nil
  end

  def password_encrypted? = self[:password].blank? || self[:password].start_with?(ENCRYPTED)

  def self.encryptor
    secret = Rails.application.key_generator.generate_key('kontrolya-external-db', ActiveSupport::MessageEncryptor.key_len)
    ActiveSupport::MessageEncryptor.new(secret)
  end

  # Firebird: "host/port:/ruta.fdb" · SQL Server lo arma el adaptador con host/port/database.
  def firebird_dsn
    "#{host}/#{port}:#{database}"
  end

  # No filtra credenciales al serializar para el frontend.
  def push_event_data
    { id: id, name: name, engine: engine, host: host, active: active }
  end

  private

  def engine_matches_erp
    allowed = ERP_ENGINES[erp_type.to_s]
    return if allowed.nil? || engine.nil? || allowed.include?(engine.to_s)

    errors.add(:engine, "debe ser #{allowed.map { |item| ENGINE_NAMES[item] }.to_sentence(last_word_connector: ' o ')} para este ERP")
  end
end
