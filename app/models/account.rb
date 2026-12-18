# == Schema Information
#
# Table name: accounts
#
#  id                    :integer          not null, primary key
#  auto_resolve_duration :integer
#  custom_attributes     :jsonb
#  domain                :string(100)
#  feature_flags         :bigint           default(0), not null
#  limits                :jsonb
#  locale                :integer          default("en")
#  name                  :string           not null
#  status                :integer          default("active")
#  support_email         :string(100)
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  parent_account_id     :integer
#
# Indexes
#
#  index_accounts_on_parent_account_id  (parent_account_id)
#  index_accounts_on_status             (status)
#
# Foreign Keys
#
#  fk_rails_...  (parent_account_id => accounts.id) ON DELETE => nullify
#

# KANBAN0725-MODEL

class Account < ApplicationRecord # rubocop:disable Metrics/ClassLength -- develop ya estaba en el tope (175)
  # used for single column multi flags
  include FlagShihTzu
  include Reportable
  include Featurable
  include CacheKeys
  include InternalChatToggle # feat/chat_interno
  include CrmZeusAccount # CrmZeus — tablas crm_* (app/models/concerns/crm_zeus_account.rb)

  has_many :scheduled_messages, dependent: :destroy

  # Cuentas alternas (2026-12-18): cuenta de práctica o demo de una principal (Alternates::Manager).
  belongs_to :parent_account, class_name: 'Account', optional: true
  has_many :alternate_accounts, class_name: 'Account', foreign_key: :parent_account_id, inverse_of: :parent_account,
                                dependent: :nullify
  has_many :agent_demo_links, dependent: :destroy # Liga de prueba de un agente (AgentDemos)

  # KANBAN0725
  has_many :kanban_type_processes, dependent: :destroy
  has_many :kanban_processes, dependent: :destroy
  # KANBAN0725

  has_many :tracking_templates, dependent: :destroy # proyecto@tracking_templates
  has_many :published_prompts, dependent: :destroy # proyecto@publicar_prompts
  has_many :tracking_campaigns, dependent: :destroy # @campanas_vendedor
  has_one :internal_channel, class_name: 'Channel::Internal', dependent: :destroy_async # feat/chat_interno (plan v2)
  has_many :case_tickets, dependent: :destroy # @tickets_cases
  has_many :case_tasks, dependent: :destroy # Plan-Agenda — incluye las que no tienen caso
  has_many :case_meetings, dependent: :destroy
  has_many :task_recurrences, dependent: :destroy # Tareas que se repiten
  has_many :task_outcomes, dependent: :destroy # Reporte de cierre
  has_many :task_reports, dependent: :destroy
  has_many :access_roles, dependent: :destroy # Plan-Roles-Permisos
  has_many :catalog_items, dependent: :destroy # Plan-Catalogo-Cotizaciones
  # Productos y servicios › Parámetros
  has_many :catalog_categories, dependent: :delete_all
  has_many :catalog_units, dependent: :delete_all
  has_many :tax_rates, dependent: :delete_all
  has_many :payment_terms, dependent: :delete_all # Catálogos › Condiciones de pago
  has_many :general_conditions, dependent: :delete_all # Catálogos › Condiciones generales
  has_many :quote_formats, dependent: :destroy # Cotizaciones › Formatos (con su logo)
  has_many :quotes, dependent: :destroy # Plan-Catalogo-Cotizaciones
  has_many :sales_budget_lines, dependent: :delete_all # Presupuesto de ventas
  has_many :customer_assets, dependent: :destroy # Plan-Trabajo-Campo R4
  has_many :maintenance_plans, dependent: :destroy # Plan-Trabajo-Campo R4
  has_many :contracts, dependent: :destroy # Plan-Contratos R1
  has_many :travel_expenses, dependent: :destroy_async # Control de viáticos
  has_many :travel_advances, dependent: :destroy_async
  has_many :sales_routes, dependent: :destroy_async # Venta en ruta y reparto
  has_many :route_visits, dependent: :destroy_async
  has_many :delivery_runs, dependent: :destroy_async
  has_many :organizations, dependent: :destroy # Plan-Organizaciones O1
  # Cobranza (agente listo «Cobranza»): la cartera por cortes (Receivables::Snapshot)
  has_many :receivable_imports, dependent: :destroy_async
  has_many :receivable_customers, dependent: :destroy_async
  has_many :receivables, dependent: :destroy_async
  has_many :payment_promises, dependent: :destroy_async
  has_many :payment_claims, dependent: :destroy_async
  has_many :events, dependent: :destroy # Plan-Eventos E1
  has_many :client_portal_links, dependent: :destroy # Portal del cliente (tareas con el cliente)
  has_many :contract_types, dependent: :destroy # Plan-Contratos R1
  has_many :external_db_connections, dependent: :destroy # @query_databases
  has_many :external_db_queries,     dependent: :destroy # @query_databases
  has_many :erp_collection_bots,     dependent: :destroy # @query_databases
  has_many :whatsapp_templates,      dependent: :destroy # @waba_templates
  has_many :ai_follow_up_presets,    dependent: :destroy # plantillas de seguimiento
  has_many :email_signatures,        dependent: :destroy # Catálogos › Firmas de correo
  has_many :ready_agents,            dependent: :destroy # agentes listos (puestos empaquetados)
  has_many :ready_agent_sessions,    dependent: :destroy
  has_many :ai_follow_ups,           dependent: :destroy # Seguimiento IA
  has_many :case_rules,         dependent: :destroy # @tickets_cases
  has_many :case_types,         dependent: :destroy # @tickets_cases
  has_many :case_services,      dependent: :destroy # @tickets_cases 2B
  has_many :case_categories,    dependent: :destroy # @tickets_cases 2B
  has_many :case_sla_policies,  dependent: :destroy # @tickets_cases 2I
  has_many :case_folio_counters, dependent: :destroy # @tickets_cases
  has_one  :case_folio_config,  dependent: :destroy # @tickets_cases
  has_many :case_portals,       dependent: :destroy # @tickets_cases — User Portal
  has_one  :case_setting,       dependent: :destroy # @tickets_cases — modo simple/ITIL
  has_one  :case_ai_config,     dependent: :destroy # @tickets_cases 3A
  has_many :case_outcome_reasons, dependent: :destroy # @tickets_cases — Plan-Clase-Comercial F3
  DEFAULT_QUERY_SETTING = {
    flag_query_mode: :bit_operator,
    check_for_column: false
  }.freeze

  validates :auto_resolve_duration, numericality: { greater_than_or_equal_to: 1, less_than_or_equal_to: 999, allow_nil: true }
  validates :domain, length: { maximum: 100 }

  has_many :account_users, dependent: :destroy_async
  has_many :agent_bot_inboxes, dependent: :destroy_async
  has_many :agent_bots, dependent: :destroy_async
  has_many :api_channels, dependent: :destroy_async, class_name: '::Channel::Api'
  has_many :articles, dependent: :destroy_async, class_name: '::Article'
  has_many :automation_rules, dependent: :destroy_async
  has_many :macros, dependent: :destroy_async
  has_many :campaigns, dependent: :destroy_async
  has_many :canned_responses, dependent: :destroy_async
  # proyecto@auditoria_predefinidas
  has_many :canned_response_audits, dependent: :delete_all
  has_many :canned_response_findings, dependent: :delete_all
  has_many :canned_response_fixes, dependent: :delete_all # proyecto@arreglar_predefinidas
  has_many :knowledge_sources, dependent: :destroy # @knowledge_sources
  has_many :knowledge_items, dependent: :destroy   # @knowledge_sources
  has_many :categories, dependent: :destroy_async, class_name: '::Category'
  has_many :contacts, dependent: :destroy_async
  has_many :conversations, dependent: :destroy_async
  has_many :calls, dependent: :destroy_async # diag/llamadas_whatsapp
  has_many :csat_survey_responses, dependent: :destroy_async
  has_many :custom_attribute_definitions, dependent: :destroy_async
  has_many :custom_filters, dependent: :destroy_async
  has_many :dashboard_apps, dependent: :destroy_async
  has_many :data_imports, dependent: :destroy_async
  has_many :email_channels, dependent: :destroy_async, class_name: '::Channel::Email'
  has_many :facebook_pages, dependent: :destroy_async, class_name: '::Channel::FacebookPage'
  has_many :hooks, dependent: :destroy_async, class_name: 'Integrations::Hook'
  has_many :inboxes, dependent: :destroy_async
  has_many :instagram_channels, dependent: :destroy_async, class_name: '::Channel::Instagram'
  has_many :labels, dependent: :destroy_async
  has_many :line_channels, dependent: :destroy_async, class_name: '::Channel::Line'
  has_many :mentions, dependent: :destroy_async
  has_many :messages, dependent: :destroy_async
  has_many :notes, dependent: :destroy_async
  has_many :notification_settings, dependent: :destroy_async
  has_many :notifications, dependent: :destroy_async
  has_many :portals, dependent: :destroy_async, class_name: '::Portal'
  has_many :sms_channels, dependent: :destroy_async, class_name: '::Channel::Sms'
  has_many :teams, dependent: :destroy_async
  has_many :telegram_bots, dependent: :destroy_async
  has_many :telegram_channels, dependent: :destroy_async, class_name: '::Channel::Telegram'
  has_many :twilio_sms, dependent: :destroy_async, class_name: '::Channel::TwilioSms'
  has_many :tiktok_channels, dependent: :destroy_async, class_name: '::Channel::Tiktok'
  has_many :twitter_profiles, dependent: :destroy_async, class_name: '::Channel::TwitterProfile'
  has_many :users, through: :account_users
  has_many :web_widgets, dependent: :destroy_async, class_name: '::Channel::WebWidget'
  has_many :webhooks, dependent: :destroy_async
  has_many :whatsapp_channels, dependent: :destroy_async, class_name: '::Channel::Whatsapp'
  has_many :working_hours, dependent: :destroy_async
  has_many :client_files, dependent: :delete_all # expediente del cliente (2026-12-10)
  has_one :drive_connection, dependent: :destroy # Google Drive de la empresa (2026-12-11)
  # Tablero de control (Plan-Informes-BI, 2026-12-11): tableros, lo que pidieron y no hay, fotos diarias y consumo de IA.
  has_many :bi_dashboards, dependent: :destroy
  has_many :bi_indicators, dependent: :delete_all
  has_many :bi_interventions, dependent: :delete_all
  has_many :bi_requests, dependent: :delete_all
  has_many :bi_snapshots, dependent: :delete_all
  has_many :ai_usage_dailies, class_name: 'AiUsageDaily', dependent: :delete_all

  has_one_attached :contacts_export
  has_one_attached :brand_logo # feat/apariencia B1: logo de la empresa en el menú

  enum locale: LANGUAGES_CONFIG.map { |key, val| [val[:iso_639_1_code], key] }.to_h
  enum status: { active: 0, suspended: 1 }

  before_validation :validate_limit_keys
  before_create :start_with_included
  after_create_commit :notify_creation
  after_destroy :remove_account_sequences

  def alternate? = Alternates.alternate?(self)

  def agents
    users.where(account_users: { role: :agent })
  end

  # Plan-Organizador-Sectores (2026-12-02) — una cuenta nueva arranca solo con lo incluido para todos y elige su
  # sector al configurarse (Ajustes › Tu empresa). Las de antes (sin nada guardado) siguen en General.
  def start_with_included
    attrs = custom_attributes.to_h
    return if attrs.key?(Kontrolya::Capabilities::KEY)

    # Módulos (Kontrolya::Modules): una cuenta nueva los trae todos prendidos (el Administrador apaga los que no usa).
    self.custom_attributes = attrs.merge(Kontrolya::Capabilities::KEY => { 'sector' => Kontrolya::Capabilities::STARTER_SECTOR,
                                                                           'modules' => {} })
  end

  def administrators
    users.where(account_users: { role: :administrator })
  end

  def all_conversation_tags
    # returns array of tags
    conversation_ids = conversations.pluck(:id)
    ActsAsTaggableOn::Tagging.includes(:tag)
                             .where(context: 'labels',
                                    taggable_type: 'Conversation',
                                    taggable_id: conversation_ids)
                             .map { |tagging| tagging.tag.name }
  end

  def webhook_data
    {
      id: id,
      name: name
    }
  end

  def inbound_email_domain
    domain.presence || GlobalConfig.get('MAILER_INBOUND_EMAIL_DOMAIN')['MAILER_INBOUND_EMAIL_DOMAIN'] || ENV.fetch('MAILER_INBOUND_EMAIL_DOMAIN',
                                                                                                                   false)
  end

  def support_email
    super.presence || ENV.fetch('MAILER_SENDER_EMAIL') { GlobalConfig.get('MAILER_SUPPORT_EMAIL')['MAILER_SUPPORT_EMAIL'] }
  end

  def usage_limits
    {
      agents: ChatwootApp.max_limit.to_i,
      inboxes: ChatwootApp.max_limit.to_i
    }
  end

  # feat/apariencia B1 — marca de la empresa (Ajustes › Tu empresa › Marca).
  def brand_tint
    custom_attributes['brand_tint'].presence || 'default'
  end

  # «Uso interno» (2026-12-01): ids de las organizaciones que son la propia empresa (para sacarlas de ventas,
  # cobranza, campañas, embudo y que los agentes no traten a sus empleados como clientes).
  def internal_org_ids
    @internal_org_ids ||= organizations.internal_use.pluck(:id)
  end

  def internal_contact?(contact)
    contact&.organization_id.present? && internal_org_ids.include?(contact.organization_id)
  end

  # Plan-Organizador-Sectores — ¿tiene prendida la capacidad? (Kontrolya::Capabilities; nunca preguntar el sector).
  def capability?(key)
    capabilities.on?(key)
  end

  def capabilities
    @capabilities ||= Kontrolya::Capabilities.new(self)
  end

  # El súper administrador: sector y capacidades prendidas (Fields::KontrolyaProfileField).
  def kontrolya_profile
    capabilities.summary
  end

  # El súper administrador: columna «IA de cortesía» (AiCourtesyField, 2026-12-16).
  def ai_courtesy
    Kontrolya::AiCourtesy.courtesy(self)
  end

  def reload(*)
    @capabilities = nil
    @internal_org_ids = nil
    super
  end

  def brand_logo_url
    return unless brand_logo.attached?

    Rails.application.routes.url_helpers.rails_blob_path(brand_logo, only_path: true)
  end

  private

  def notify_creation
    Rails.configuration.dispatcher.dispatch(ACCOUNT_CREATED, Time.zone.now, account: self)
  end

  trigger.after(:insert).for_each(:row) do
    "execute format('create sequence IF NOT EXISTS conv_dpid_seq_%s', NEW.id);"
  end

  trigger.name('camp_dpid_before_insert').after(:insert).for_each(:row) do
    "execute format('create sequence IF NOT EXISTS camp_dpid_seq_%s', NEW.id);"
  end

  def validate_limit_keys
    # method overridden in enterprise module
  end

  def remove_account_sequences
    ActiveRecord::Base.connection.exec_query("drop sequence IF EXISTS camp_dpid_seq_#{id}")
    ActiveRecord::Base.connection.exec_query("drop sequence IF EXISTS conv_dpid_seq_#{id}")
  end
end

Account.prepend_mod_with('Account')
Account.include_mod_with('Concerns::Account')
Account.include_mod_with('Audit::Account')
