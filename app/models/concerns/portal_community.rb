# frozen_string_literal: true

# Centro de ayuda · Comunidad (2026-12-18, docs/centro_ayuda_comunidad_plan.md F0): lo que cada portal prende.
# Todo viene apagado; se guarda en portals.config['community'].
#   comments     comentarios al final de cada artículo (opinión, sugerencia, solución, pregunta)
#   chat         chat con IA en el portal, con 👍/👎 en cada respuesta
#   dali_learns  Dali toma las soluciones aprobadas (solo el portal «Guías de Dali», D4/D5)
#   moderation   'before': se publica al aprobarlo (D3); 'after': se publica y se quita si hace falta
#   chat_retries con 👎, cuántas veces el chat vuelve a buscar otra respuesta antes de pedir «¿Qué faltó?» (0–3)
#   case         con el 👎 definitivo se levanta un caso en Tickets (docs/centro_ayuda_casos_plan.md):
#                enabled, case_type_id, mode (internal | customer), requester_id, assignee_id, team_id, priority y,
#                solo en Dali, fault_team_id: el equipo de las fallas nuestras (docs/soporte_niveles_ia_plan.md F0)
#   agent_name   con qué nombre contesta el chat (docs/soporte_eficiente_plan.md E1); vacío = «Dali Soporte»
#   deep_review  solo en Dali: si las revisiones no dan la causa, investiga a fondo y contesta en el chat
#                (PortalCommunity::DeepReviewSettings)
#   limits       topes del chat (docs/centro_ayuda_comunidad_plan.md, «Límites»): preguntas por persona y por portal al día, largo
#                de la pregunta, casos por persona al día y, por WhatsApp o Telegram, preguntas al día de quien no vinculó su
#                usuario (docs/dali_soporte_canales_plan.md). Fuera de rango se ajustan al más cercano.
# El chat de un portal de cliente contesta con la integración OpenAI de su cuenta (D6): sin ella no se prende.
module PortalCommunity # rubocop:disable Metrics/ModuleLength -- todo lo que el portal prende, en un solo lugar
  extend ActiveSupport::Concern

  COMMUNITY_FLAGS = %w[comments chat dali_learns].freeze
  MODERATIONS = %w[before after].freeze
  CHAT_RETRIES = (0..3)
  CASE_MODES = %w[internal customer].freeze
  CASE_PRIORITIES = %w[low medium high urgent].freeze
  CASE_DEFAULTS = { 'enabled' => false, 'case_type_id' => nil, 'mode' => 'internal', 'requester_id' => nil,
                    'assignee_id' => nil, 'team_id' => nil, 'fault_team_id' => nil, 'priority' => 'medium' }.freeze
  CASE_KEYS = CASE_DEFAULTS.keys.freeze
  # límite → [valor de siempre, rango permitido]
  LIMITS = {
    'questions_per_visitor' => [20, 1..500],
    'questions_per_portal' => [300, 1..20_000], # tope de gasto de OpenAI
    'max_question' => [500, 100..2000], # caracteres
    'cases_per_visitor' => [5, 1..50], 'questions_per_guest' => [10, 1..100]
  }.freeze
  LIMIT_DEFAULTS = LIMITS.transform_values(&:first).freeze
  COMMUNITY_DEFAULTS = { 'comments' => false, 'chat' => false, 'dali_learns' => false, 'moderation' => 'before', 'chat_retries' => 1,
                         'agent_name' => PortalCommunity::AgentName::DEFAULT, 'case' => CASE_DEFAULTS, 'limits' => LIMIT_DEFAULTS,
                         'deep_review' => PortalCommunity::DeepReviewSettings::DEFAULTS }.freeze

  included do
    before_validation :normalize_community
    validate :community_allowed
  end

  def community
    saved = config.to_h['community'].to_h
    COMMUNITY_DEFAULTS.merge(saved.slice(*COMMUNITY_DEFAULTS.keys))
                      .merge('case' => CASE_DEFAULTS.merge(saved['case'].to_h.slice(*CASE_KEYS)),
                             'deep_review' => PortalCommunity::DeepReviewSettings.saved(saved['deep_review']),
                             'limits' => LIMIT_DEFAULTS.merge(saved['limits'].to_h.slice(*LIMITS.keys)))
  end

  # Quién firma las respuestas del chat.
  def chat_agent_name = PortalCommunity::AgentName.clean(community['agent_name'])

  def chat_limit(name) = community['limits'][name.to_s]

  # Caso al acabarse los intentos del chat: solo con el chat prendido y Tickets en la cuenta.
  def chat_case = community['case']

  def chat_case_enabled?
    community_enabled?(:chat) && chat_case['enabled'] == true && tickets_available?
  end

  def deep_review = community['deep_review']
  def deep_review_enabled? = dali_portal? && community_enabled?(:chat) && deep_review['enabled'] == true

  def tickets_available? = account.feature_enabled?('case_management')

  def community_enabled?(flag) = community[flag.to_s] == true

  def dali_portal? = Article.dali_portal?(self)

  # El chat de un portal de cliente necesita la integración OpenAI de la cuenta; el de Dali usa la de Kontrolya.
  def community_chat_available?
    dali_portal? || account.hooks.exists?(app_id: 'openai', status: 'enabled')
  end

  private

  def normalize_community
    return if config.blank? || !config.key?('community')

    raw = config['community'].to_h.stringify_keys
    flags = COMMUNITY_FLAGS.index_with { |flag| ActiveModel::Type::Boolean.new.cast(raw[flag]) == true }
    config['community'] = flags.merge(community_options(raw))
  end

  def community_options(raw)
    { 'moderation' => raw['moderation'].to_s.presence || COMMUNITY_DEFAULTS['moderation'], 'chat_retries' => chat_retries_from(raw),
      'agent_name' => PortalCommunity::AgentName.clean(raw['agent_name']),
      'case' => case_from(raw['case']), 'limits' => limits_from(raw['limits']),
      'deep_review' => PortalCommunity::DeepReviewSettings.clean(raw['deep_review'], dali: dali_portal?) }
  end

  def limits_from(raw)
    raw = raw.respond_to?(:to_h) ? raw.to_h.stringify_keys : {}
    LIMITS.to_h do |name, (default, range)|
      [name, raw[name].blank? ? default : raw[name].to_i.clamp(range.min, range.max)]
    end
  end

  def case_from(raw)
    raw = raw.respond_to?(:to_h) ? raw.to_h.stringify_keys : {}
    ids = %w[case_type_id requester_id assignee_id team_id fault_team_id].index_with { |key| raw[key].presence&.to_i }
    mode = CASE_MODES.include?(raw['mode']) ? raw['mode'] : CASE_DEFAULTS['mode']
    dali_portal? ? mode = 'internal' : ids['fault_team_id'] = nil # D3: en Dali quien pregunta es usuario de otra cuenta, no contacto
    priority = CASE_PRIORITIES.include?(raw['priority']) ? raw['priority'] : CASE_DEFAULTS['priority']
    { 'enabled' => ActiveModel::Type::Boolean.new.cast(raw['enabled']) == true, 'mode' => mode,
      'priority' => priority }.merge(ids)
  end

  def chat_retries_from(raw)
    return COMMUNITY_DEFAULTS['chat_retries'] if raw['chat_retries'].blank?

    raw['chat_retries'].to_i.clamp(CHAT_RETRIES.min, CHAT_RETRIES.max)
  end

  def chat_was_on? = config_was.to_h.dig('community', 'chat') == true

  def community_allowed
    return unless config.to_h.key?('community')

    errors.add(:config, 'community.moderation no es válido') unless MODERATIONS.include?(community['moderation'])
    errors.add(:config, 'community.dali_learns solo aplica al portal de Guías de Dali') if community_enabled?(:dali_learns) && !dali_portal?
    errors.add(:config, 'community.chat necesita la integración de OpenAI de la cuenta') if chat_turned_on_without_openai?
    chat_case_allowed
  end

  # El tipo, el solicitante, el agente y el equipo tienen que ser de la cuenta del portal. Solo se revisa al cambiar
  # esta parte: si después se borra el agente o se apaga Tickets, no impide guardar lo demás (el caso no se levanta).
  def chat_case_allowed
    settings = chat_case
    return unless settings['enabled'] && settings != config_was.to_h.dig('community', 'case')
    return errors.add(:config, 'community.case necesita Tickets activado en la cuenta') unless tickets_available?

    chat_case_errors(settings).each { |message| errors.add(:config, "community.case: #{message}") }
  end

  def chat_case_errors(settings)
    [
      ('elige el tipo de caso' unless valid_case_type?(settings['case_type_id'])),
      ('elige el solicitante del caso interno' unless valid_requester?(settings)),
      ('el agente no es de la cuenta' unless optional_agent?(settings['assignee_id'])),
      ('el equipo no es de la cuenta' unless settings.values_at('team_id', 'fault_team_id').compact.all? { |id| account.teams.exists?(id) })
    ].compact
  end

  def valid_requester?(settings) = settings['mode'] != 'internal' || account_agent?(settings['requester_id'])

  def optional_agent?(id) = id.nil? || account_agent?(id)

  def valid_case_type?(id) = id.present? && account.case_types.active.exists?(id)

  def account_agent?(id) = id.present? && account.users.exists?(id)

  def chat_turned_on_without_openai?
    community_enabled?(:chat) && !chat_was_on? && !community_chat_available?
  end
end
