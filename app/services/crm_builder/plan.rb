# frozen_string_literal: true

# Plan-Constructor-CRM K1 — el plano de la cuenta, limpio: solo las llaves que el constructor sabe aplicar, con topes.
# Lo que Dali manda (actualizar_plano) se junta con lo que ya había (merge) y pasa por aquí.
#
#   business         { what, sells, clients, how_arrive }       lo que contó la empresa (textos)
#   modules          { workshop: true, unit_sales: false … }    solo los de config/kontrolya/modules.yml
#   modules_off      ['workshop']                               los que el Administrador apagó a mano en el plano: lo
#                                                               único que «Construir» apaga (2026-12-07)
#   case_types       [{ name, case_class, stages: [] }]         commercial | support | work_order | project; sin las etapas
#                                                               fijas (cierre, en espera, resuelto…: van solas)
#   reasons          { won: [], lost: [] }
#   task_outcomes    ['Contestó', 'No contestó']
#   unit_types       ['car', 'lot']                             plantillas de UnitSales::Presets
#   equipment_types  ['vehicle']                                plantillas de Workshop::Presets
#   workshop_setup   true                                       activar el taller aunque su módulo ya esté prendido (al
#                                                               prender el módulo se activa solo, 2026-12-17)
#   surveys          ['service', 'nps']                         plantillas de Surveys::Presets (con su «cuándo se manda»)
#   appointment_types [{ name, minutes, modality, services, hosts, customer_chooses, public }]   CrmBuilder::Appointments
#   agents           [{ kind, name, objective, price_source, qualify_actions, qualify_handoff }]  prospects | customers
#                    (se crean apagados; qualify_*: al calificar, 2026-12-10)
#   working_hours    { days: [1..5], open: '09:00', close: '18:00' }   1 = lunes … 7 = domingo
#   escalation       { level1_minutes: 15, level2_minutes: 45 }  escalamiento en las bandejas que no lo tienen (2026-12-08;
#                                                               Conversations::Escalation); lo escalado va a quien construye
#   company_tone     'formal'                                    el tono de «Cómo habla tu empresa» (cercano | formal |
#                                                               directo; AgentBase::CompanyVoice): los agentes parten de él
#   format_notes     'separado y claro, sin caritas'            «Indicaciones del formato» de los mensajes de sus agentes
#                                                               (AgentBase::MessageFormat; los combos se quedan como estén)
#   requests         ['facturación electrónica']                lo que pidió y no existe
#   products, canned_responses, labels, contract_types, obligation_types, contact_fields, teams, file_categories,
#   email_signatures, campaigns, examples
#                    las piezas de catálogo y el ejemplo (2026-12-09): CrmBuilder::ExtraPieces y CrmBuilder::Extras
#   features         ['tareas_cliente']                         lo que ya existe en Kontrolya y va a usar (claves de las
#                                                               guías de Dali); no se construye: se usa en su pantalla
#   summary          cómo le explicó Dali el plan
module CrmBuilder::Plan
  CASE_CLASSES = %w[commercial support work_order project].freeze
  # Las etapas de espera y de resultado que agrega Cases::QuickSetup por clase (de la plantilla de cada clase; medido el
  # 2026-12-07). Solo para la vista de tablero de la pantalla.
  FIXED_LABELS = { 'commercial' => %w[Pospuesta Ganada Perdida Cancelada], 'support' => ['En espera', 'Resuelto', 'Cerrado'],
                   'work_order' => %w[Pausada Terminada Cerrada Cancelada], 'project' => %w[Pausado Entrega Cerrado Cancelado] }.freeze
  AGENT_KINDS = %w[prospects customers].freeze
  PRICE_SOURCES = %w[catalog canned none units].freeze
  BUSINESS = %w[what sells clients how_arrive].freeze
  TIME = /\A([01]?\d|2[0-3]):[0-5]\d\z/
  MAX_TYPES = Cases::QuickSetup::MAX_TYPES
  MAX_STAGES = Cases::QuickSetup::MAX_STAGES

  module_function

  def normalize(raw)
    raw = raw.to_h.deep_stringify_keys
    { 'business' => business(raw['business']), 'modules' => modules(raw['modules']), 'case_types' => case_types(raw['case_types']),
      'reasons' => reasons(raw['reasons']), 'task_outcomes' => labels(raw['task_outcomes'], 8),
      'modules_off' => Array(raw['modules_off']).map(&:to_s) & Kontrolya::Modules.keys, 'workshop_setup' => workshop_setup?(raw) }
      .merge(types_and_more(raw)).merge(account_wide(raw)).merge(CrmBuilder::Extras.normalize(raw))
  end

  def workshop_setup?(raw) = raw['workshop_setup'] == true && Array(raw['modules_off']).exclude?('workshop')

  def types_and_more(raw)
    { 'unit_types' => presets(raw['unit_types'], UnitSales::Presets.all), 'equipment_types' => presets(raw['equipment_types'], Workshop::Presets.all),
      'surveys' => presets(raw['surveys'], Surveys::Presets.all), 'appointment_types' => CrmBuilder::Appointments.normalize(raw['appointment_types']),
      CrmBuilder::SurveyForms::KEY => CrmBuilder::SurveyForms.normalize(raw[CrmBuilder::SurveyForms::KEY]), # preguntas propias (2026-12-18)
      'agents' => agents(raw['agents']), 'working_hours' => working_hours(raw['working_hours']),
      'requests' => labels(raw['requests'], 20, 200), 'features' => features(raw['features']),
      'summary' => raw['summary'].to_s.strip.first(2000) }
  end

  # Lo de toda la cuenta: escalamiento de las bandejas y el tono de «Cómo habla tu empresa».
  def account_wide(raw)
    { 'escalation' => escalation(raw['escalation']),
      'company_tone' => raw['company_tone'].to_s.presence_in(AgentBase::CompanyVoice::TONES.keys),
      'format_notes' => raw['format_notes'].to_s.strip.first(AgentBase::MessageFormat::MAX_NOTES).presence }
  end

  # Lo que manda Dali sobre el plano de antes: las llaves que trae reemplazan (las listas completas); requests y
  # features se suman.
  def merge(current, changes)
    changes = changes.to_h.deep_stringify_keys.slice(*normalize({}).keys)
    current = current.to_h.deep_stringify_keys
    merged = current.merge(changes.except('business', 'modules', 'requests', 'features'))
    %w[business modules].each { |key| merged[key] = current[key].to_h.merge(changes[key].to_h) }
    %w[requests features].each { |key| merged[key] = Array(current[key]) + Array(changes[key]) }
    normalize(merged)
  end

  # El plano de arranque: lo que la cuenta ya tiene (así el antes y el después salen de comparar).
  def from_snapshot(snapshot)
    normalize(snapshot.slice('modules', 'unit_types', 'equipment_types', 'surveys', 'appointment_types'))
  end

  def business(raw) = raw.to_h.slice(*BUSINESS).transform_values { |v| v.to_s.strip.first(500) }.compact_blank

  def modules(raw) = raw.to_h.slice(*Kontrolya::Modules.keys).transform_values { |v| ActiveModel::Type::Boolean.new.cast(v) || false }

  def case_types(raw)
    list = Array(raw).filter_map do |row|
      row = row.to_h
      name = row['name'].to_s.squish.first(60)
      next if name.blank?

      { 'name' => name, 'case_class' => row['case_class'].to_s.presence_in(CASE_CLASSES) || 'commercial',
        'stages' => labels(Array(row['stages']).grep_v(Cases::QuickSetup::FIXED_STAGE), MAX_STAGES) }
    end
    list.uniq { |row| row['name'].downcase }.first(MAX_TYPES)
  end

  def reasons(raw) = { 'won' => labels(raw.to_h['won'], 8), 'lost' => labels(raw.to_h['lost'], 8) }

  def labels(list, max, size = 60) = Array(list).map { |l| l.to_s.squish.first(size) }.compact_blank.uniq(&:downcase).first(max)

  def presets(list, all) = Array(list).map(&:to_s) & all.pluck('preset')

  # Solo claves de guías que existen (lo que Dali dice que ya hay en Kontrolya), sin repetir.
  def features(list) = (Array(list).map(&:to_s) & Assistant::Guides.all.map(&:key)).first(15)

  def prospects_fields(kind, row)
    return {} unless kind == 'prospects'

    { 'objective' => row['objective'].to_s.presence_in(Motor2::Functions::Prospects::OBJECTIVES.keys),
      'price_source' => row['price_source'].to_s.presence_in(PRICE_SOURCES) }.merge(qualify_fields(row))
  end

  # 2026-12-10 (Motor2::Functions::ProspectQualify): al calificar, lo que hace (oportunidad y/o cita) y, aparte, si lo
  # pasa a una persona. Sin estas llaves se lee `objective`, como antes.
  def qualify_fields(row)
    out = {}
    out['qualify_actions'] = Array(row['qualify_actions']).map(&:to_s) & Motor2::Functions::Prospects::ACTIONS if row.key?('qualify_actions')
    out['qualify_handoff'] = row['qualify_handoff'] == true if row.key?('qualify_handoff')
    out
  end

  # 2026-12-09: con qué tipo de cita agenda (por nombre) y cómo la ofrece (horarios, la liga o ambas).
  def agent_booking(row)
    type = row['appointment_type'].to_s.squish.first(80).presence
    { 'appointment_type' => type, 'appointment_offer' => (row['appointment_offer'].to_s.presence_in(Booking::AgentSettings::OFFERS) if type) }
  end

  def agents(raw)
    list = Array(raw).filter_map do |row|
      row = row.to_h
      kind = row['kind'].to_s.presence_in(AGENT_KINDS)
      next unless kind

      { 'kind' => kind, 'name' => row['name'].to_s.squish.first(60).presence || default_agent_name(kind) }
        .merge(prospects_fields(kind, row), agent_booking(row)).compact
    end
    list.uniq { |row| row['name'].downcase }.first(3)
  end

  def default_agent_name(kind) = kind == 'prospects' ? 'Atención a prospectos' : 'Atención a clientes'

  def escalation(raw)
    return nil if raw.blank?

    one, two = raw.to_h.values_at('level1_minutes', 'level2_minutes').map(&:to_i)
    one = 15 unless one.between?(1, Conversations::Escalation::Settings::MAX_MINUTES)
    two = [one * 3, 45].max unless two > one && two <= Conversations::Escalation::Settings::MAX_MINUTES
    { 'level1_minutes' => one, 'level2_minutes' => two }
  end

  def working_hours(raw)
    raw = raw.to_h
    days = Array(raw['days']).map(&:to_i).select { |d| d.between?(1, 7) }.uniq.sort
    return nil unless days.any? && raw['open'].to_s.match?(TIME) && raw['close'].to_s.match?(TIME)

    { 'days' => days, 'open' => raw['open'].to_s, 'close' => raw['close'].to_s }
  end
end
