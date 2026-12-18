# frozen_string_literal: true

# Plan-Constructor-CRM (2026-12-09) — las piezas de catálogo que el Constructor también arma: cada una sabe limpiar lo
# que manda Dali (clean), cómo se llama un renglón (name), qué ya tiene la cuenta (have), qué crear (create!) y qué
# deshacer (scope de lo creado). Las junta CrmBuilder::Extras.
#
#   products          [{ name, kind product|service, price, minutes }]   Productos y servicios (Catálogo)
#   canned_responses  [{ question, answer }]                             Respuestas predefinidas (las usan Dali y los agentes)
#   labels            ['cliente-vip']                                    Etiquetas de conversaciones y contactos
#   contract_types    [{ name, every, unit day|week|month|year, term_months }]   Tipos de contrato o póliza
#   obligation_types  ['isr_iva']                                        Obligaciones (módulo Despacho contable)
#   contact_fields    [{ name, type text|number|date|list|checkbox, values }]   Datos extra del contacto
#   teams             ['Ventas']                                         Equipos (para repartir conversaciones)
#   file_categories   ['Constancia']                                     Categorías del expediente del cliente (pestaña Archivos)
#   email_signatures  [{ name, person, role, company, phone, whatsapp, email, website }]   Firmas de correo (para las campañas)
#   campaigns         [{ name, kind offer|appointments|invite|renew|survey|communicate, what }]   Campañas en borrador
module CrmBuilder::ExtraPieces # rubocop:disable Metrics/ModuleLength -- la tabla de piezas
  FIELD_TYPES = %w[text number date list checkbox].freeze
  CONTRACT_UNITS = %w[day week month year].freeze
  CAMPAIGN_KINDS = TrackingCampaigns::CampaignKit::CHOOSABLE

  module_function

  def text(value, max = 120) = value.to_s.squish.first(max)

  def number(value, range)
    n = value.to_s.presence && value.to_f
    n && range.cover?(n) ? n : nil
  end

  def slug(value) = value.to_s.downcase.strip.gsub(/[^\p{L}\p{N}_-]+/, '-').squeeze('-').delete_prefix('-').delete_suffix('-').first(60)

  PIECES = {
    'products' => {
      word: 'Producto o servicio', max: 20,
      clean: lambda { |row|
        row = row.to_h
        name = text(row['name'], 200)
        kind = row['kind'].to_s.presence_in(%w[product service]) || 'service'
        price = number(row['price'], 0..99_999_999) || 0
        minutes = kind == 'service' ? number(row['minutes'], 5..720)&.to_i : nil
        name.present? ? { 'name' => name, 'kind' => kind, 'price' => price, 'minutes' => minutes }.compact : nil
      },
      name: ->(row) { row['name'] },
      have: ->(account) { account.catalog_items.pluck(:name) },
      label: lambda { |row|
        price = row['price'].to_f.positive? ? " a $#{format('%.2f', row['price'])}" : ' (sin precio todavía)'
        "#{row['kind'] == 'product' ? 'Producto' : 'Servicio'} «#{row['name']}»#{price}#{" de #{row['minutes']} min" if row['minutes']}"
      },
      create: lambda { |account, _user, row|
        account.catalog_items.create!(name: row['name'], kind: row['kind'], price: row['price'], duration_minutes: row['minutes'])
      },
      model: CatalogItem
    },
    'canned_responses' => {
      word: 'Respuesta predefinida', max: 15,
      clean: lambda { |row|
        row = row.to_h
        question = text(row['question'], 150)
        answer = row['answer'].to_s.strip.first(2000)
        question.present? && answer.present? ? { 'question' => question, 'answer' => answer } : nil
      },
      name: ->(row) { row['question'] },
      have: ->(account) { CannedResponse.where(account_id: account.id).pluck(:short_code) },
      label: ->(row) { "Respuesta predefinida «#{row['question']}»" },
      create: lambda { |account, _user, row|
        CannedResponse.create!(account_id: account.id, short_code: row['question'], content: row['answer'], kind: 'general')
      },
      model: CannedResponse
    },
    'labels' => {
      word: 'Etiqueta', max: 15,
      clean: ->(row) { slug(row.is_a?(Hash) ? row['name'] : row).presence },
      name: ->(row) { row },
      have: ->(account) { account.labels.pluck(:title) },
      label: ->(row) { "Etiqueta «#{row}»" },
      create: ->(account, _user, row) { account.labels.create!(title: row, color: '#1f93ff', show_on_sidebar: true) },
      model: Label
    },
    'contract_types' => {
      word: 'Tipo de contrato', max: 8,
      clean: lambda { |row|
        row = row.to_h
        name = text(row['name'], 100)
        next nil if name.blank?

        { 'name' => name, 'every' => number(row['every'], 1..365)&.to_i || 1,
          'unit' => row['unit'].to_s.presence_in(CONTRACT_UNITS) || 'month',
          'term_months' => number(row['term_months'], 1..240)&.to_i || 12 }
      },
      name: ->(row) { row['name'] },
      have: ->(account) { ContractType.where(account_id: account.id).pluck(:name) },
      label: lambda { |row|
        unit = { 'day' => 'día(s)', 'week' => 'semana(s)', 'month' => 'mes(es)', 'year' => 'año(s)' }[row['unit']]
        "Tipo de contrato «#{row['name']}»: cobra cada #{row['every']} #{unit}, por #{row['term_months']} meses"
      },
      create: lambda { |account, _user, row|
        position = ContractType.where(account_id: account.id).maximum(:position).to_i + 1
        ContractType.create!(account_id: account.id, name: row['name'], color: '#3b82f6', default_every: row['every'],
                             default_unit: row['unit'], default_term_months: row['term_months'], position: position)
      },
      model: ContractType
    },
    'obligation_types' => {
      word: 'Obligación', max: 9, module: 'accounting_office',
      clean: ->(row) { (row.is_a?(Hash) ? row['key'] : row).to_s.presence_in(Obligations::Presets::LIST.pluck(:key)) },
      name: ->(row) { Obligations::Presets::LIST.find { |p| p[:key] == row }[:name] },
      have: ->(account) { ObligationType.where(account_id: account.id).pluck(:name) },
      label: ->(row) { "Obligación «#{Obligations::Presets::LIST.find { |p| p[:key] == row }[:name]}»" },
      create: lambda { |account, _user, row|
        Obligations::Presets.add!(account, [row])
        ObligationType.find_by(account_id: account.id, preset: row)
      },
      model: ObligationType
    },
    'contact_fields' => {
      word: 'Dato del contacto', max: 10,
      clean: lambda { |row|
        row = row.to_h
        name = text(row['name'], 60)
        next nil if name.blank?

        type = row['type'].to_s.presence_in(FIELD_TYPES) || 'text'
        values = type == 'list' ? Array(row['values']).map { |v| text(v, 60) }.compact_blank.uniq.first(20) : []
        { 'name' => name, 'type' => type == 'list' && values.empty? ? 'text' : type, 'values' => values }
      },
      name: ->(row) { row['name'] },
      have: ->(account) { account.custom_attribute_definitions.contact_attribute.pluck(:attribute_display_name) },
      label: lambda { |row|
        kinds = { 'text' => 'texto', 'number' => 'número', 'date' => 'fecha', 'list' => 'lista', 'checkbox' => 'sí / no' }
        "Dato del contacto «#{row['name']}» (#{kinds[row['type']]}#{": #{row['values'].join(', ')}" if row['values'].any?})"
      },
      create: lambda { |account, _user, row|
        key = slug(row['name']).tr('-', '_').gsub(/[^a-z0-9_]/, '').presence || "dato_#{SecureRandom.hex(3)}"
        key = "#{key}_#{SecureRandom.hex(2)}" if account.custom_attribute_definitions.exists?(attribute_key: key)
        account.custom_attribute_definitions.create!(attribute_display_name: row['name'], attribute_key: key,
                                                     attribute_display_type: row['type'], attribute_model: :contact_attribute,
                                                     attribute_values: row['values'])
      },
      model: CustomAttributeDefinition
    },
    'teams' => {
      word: 'Equipo', max: 8,
      clean: ->(row) { text(row.is_a?(Hash) ? row['name'] : row, 60).presence },
      name: ->(row) { row },
      have: ->(account) { account.teams.pluck(:name) },
      label: ->(row) { "Equipo «#{row}» (después le agregas a sus integrantes en Ajustes › Equipos)" },
      create: ->(account, _user, row) { account.teams.create!(name: row) },
      model: Team
    },
    'file_categories' => {
      word: 'Categoría de archivos', max: 12,
      clean: ->(row) { text(row.is_a?(Hash) ? row['name'] : row, 60).presence },
      name: ->(row) { row },
      have: ->(account) { ClientFiles::Categories.for(account).pluck(:name) }, # con las de base
      label: ->(row) { "Categoría de archivos «#{row}» (para clasificar el expediente de cada cliente)" },
      create: lambda { |account, _user, row|
        account.crm_lookups.file_category.create!(name: row, position: account.crm_lookups.file_category.maximum(:position).to_i + 1)
      },
      model: CrmLookup
    },
    'email_signatures' => {
      word: 'Firma de correo', max: 5,
      clean: lambda { |row|
        row = row.to_h
        name = text(row['name'], 80)
        keys = %w[person role company phone whatsapp email website address]
        name.present? ? { 'name' => name }.merge(keys.index_with { |key| text(row[key], 120).presence }).compact : nil
      },
      name: ->(row) { row['name'] },
      have: ->(account) { account.email_signatures.pluck(:name) },
      label: ->(row) { "Firma de correo «#{row['name']}» (el logo o la foto los agregas en Catálogos › Firmas de correo)" },
      create: lambda { |account, user, row|
        account.email_signatures.create!(name: row['name'], created_by: user, data: row.except('name').merge('use_logo' => true))
      },
      model: EmailSignature
    },
    'campaigns' => {
      word: 'Campaña', max: 5,
      clean: lambda { |row|
        row = row.to_h
        name = text(row['name'], 120)
        kind = row['kind'].to_s.presence_in(CAMPAIGN_KINDS) || 'offer'
        next if name.length < 2

        asks = kind == 'appointments' ? { 'questions' => Array(row['questions']).first(4) }.compact_blank : {}
        { 'name' => name, 'kind' => kind, 'what' => text(row['what'], 500) }.merge(asks)
      },
      name: ->(row) { row['name'] },
      have: ->(account) { account.tracking_campaigns.where(test_of_id: nil).pluck(:name) },
      label: ->(row) { "Campaña «#{row['name']}» en borrador (eliges su canal y a quién y la lanzas tú)" },
      create: lambda { |account, user, row|
        # Avisar: solo el primer mensaje (es un aviso, no se insiste).
        touches = row['kind'] == 'communicate' ? { attempts: 1 } : nil
        brief = { kind: row['kind'], offer_what: row['what'] }
        # Conseguir prospectos: como una campaña nueva en pantalla, con sus preguntas, la oportunidad y los botones del correo.
        brief.merge!(TrackingCampaigns::LeadOptions.starter(account, row['questions'])) if row['kind'] == 'appointments'
        result = TrackingCampaigns::Motor2Form.new(account, user, { name: row['name'], touches: touches, brief: brief }).save
        raise ActiveRecord::RecordInvalid, TrackingCampaign.new if result[:error]

        result[:campaign]
      },
      model: TrackingCampaign
    }
  }.freeze
end
