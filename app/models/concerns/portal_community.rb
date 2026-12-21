# frozen_string_literal: true

# Centro de ayuda · Comunidad (2026-12-18, docs/centro_ayuda_comunidad_plan.md F0): lo que cada portal prende.
# Todo viene apagado; se guarda en portals.config['community'].
#   comments     comentarios al final de cada artículo (opinión, sugerencia, solución, pregunta)
#   chat         chat con IA en el portal, con 👍/👎 en cada respuesta
#   dali_learns  Dali toma las soluciones aprobadas (solo el portal «Guías de Dali», D4/D5)
#   moderation   'before': se publica al aprobarlo (D3); 'after': se publica y se quita si hace falta
#   chat_retries con 👎, cuántas veces el chat vuelve a buscar otra respuesta antes de pedir «¿Qué faltó?» (0–3)
# El chat de un portal de cliente contesta con la integración OpenAI de su cuenta (D6): sin ella no se prende.
module PortalCommunity
  extend ActiveSupport::Concern

  COMMUNITY_FLAGS = %w[comments chat dali_learns].freeze
  MODERATIONS = %w[before after].freeze
  CHAT_RETRIES = (0..3)
  COMMUNITY_DEFAULTS = { 'comments' => false, 'chat' => false, 'dali_learns' => false, 'moderation' => 'before',
                         'chat_retries' => 1 }.freeze

  included do
    before_validation :normalize_community
    validate :community_allowed
  end

  def community
    COMMUNITY_DEFAULTS.merge(config.to_h['community'].to_h.slice(*COMMUNITY_DEFAULTS.keys))
  end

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
    moderation = raw['moderation'].to_s.presence || COMMUNITY_DEFAULTS['moderation']
    config['community'] = flags.merge('moderation' => moderation, 'chat_retries' => chat_retries_from(raw))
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
  end

  def chat_turned_on_without_openai?
    community_enabled?(:chat) && !chat_was_on? && !community_chat_available?
  end
end
