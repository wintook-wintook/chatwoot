# frozen_string_literal: true

# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F0).
# Vive en portals.config['forum'] y por ahora solo lo usa el portal «Guías de Dali» (D1):
#   url           dirección del foro (Discourse), solo https
#   api_username  usuario de la llave (Discourse la pide junto con la llave); por defecto «system»
#   api_key       cifrada; opcional, solo para categorías privadas (D10). Nunca sale en el JSON.
#   categories    [{ 'forum_id' => 9, 'name' => 'Soporte', 'category_id' => 12 | nil }]  nil = crearla al traer
#   status        'published' | 'draft' (D5)
#   author_id     agente que firma los artículos nuevos (D9)
#   nightly       revisar el foro cada noche (D3)
#   last_run      resumen de la última vez (lo escribe el importador, F3/F4); no se toca al guardar
module PortalForum
  extend ActiveSupport::Concern

  FORUM_STATUSES = %w[published draft].freeze
  FORUM_DEFAULTS = { 'url' => nil, 'api_username' => 'system', 'categories' => [], 'status' => 'published',
                     'author_id' => nil, 'nightly' => false }.freeze
  FORUM_URL = %r{\Ahttps://[a-z0-9.-]+(:\d+)?(/[\w./-]*)?\z}i

  included do
    validate :forum_allowed
  end

  def forum
    FORUM_DEFAULTS.merge(config.to_h['forum'].to_h.slice(*FORUM_DEFAULTS.keys))
  end

  def forum_last_run = config.to_h.dig('forum', 'last_run')

  def forum_api_key
    encrypted = config.to_h.dig('forum', 'api_key')
    encrypted.present? ? self.class.forum_encryptor.decrypt_and_verify(encrypted) : nil
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  def forum_api_key? = forum_api_key.present?

  def forum_configured? = forum['url'].present? && forum['categories'].any?

  # Guarda lo que manda la pantalla. La llave: vacía = se queda la que había; clear_api_key = se borra.
  def update_forum!(attrs)
    attrs = attrs.to_h.stringify_keys
    previous = config.to_h['forum'].to_h
    settings = forum_settings_from(attrs)
    settings['api_key'] = forum_api_key_from(attrs, previous)
    settings['last_run'] = previous['last_run']
    self.config = config.to_h.merge('forum' => settings.compact)
    save!
  end

  class_methods do
    def forum_encryptor
      key = Rails.application.key_generator.generate_key('portal_forum_api_key', ActiveSupport::MessageEncryptor.key_len)
      ActiveSupport::MessageEncryptor.new(key)
    end
  end

  private

  def forum_settings_from(attrs)
    {
      'url' => attrs['url'].to_s.strip.chomp('/').presence,
      'api_username' => attrs['api_username'].to_s.strip.presence || FORUM_DEFAULTS['api_username'],
      'categories' => forum_categories_from(attrs['categories']),
      'status' => FORUM_STATUSES.include?(attrs['status']) ? attrs['status'] : FORUM_DEFAULTS['status'],
      'author_id' => attrs['author_id'].presence&.to_i,
      'nightly' => ActiveModel::Type::Boolean.new.cast(attrs['nightly']) == true
    }
  end

  def forum_categories_from(raw)
    entries = Array(raw).filter_map { |entry| forum_category_from(entry.to_h.stringify_keys) }
    entries.uniq { |entry| entry['forum_id'] }
  end

  def forum_category_from(entry)
    forum_id = entry['forum_id'].presence&.to_i
    return unless forum_id&.positive?

    { 'forum_id' => forum_id, 'name' => entry['name'].to_s.strip.truncate(100),
      'category_id' => entry['category_id'].presence&.to_i }
  end

  def forum_api_key_from(attrs, previous)
    return nil if ActiveModel::Type::Boolean.new.cast(attrs['clear_api_key'])
    return previous['api_key'] if attrs['api_key'].blank?

    self.class.forum_encryptor.encrypt_and_sign(attrs['api_key'].to_s.strip)
  end

  def forum_allowed
    return unless config.to_h.key?('forum')

    forum_errors.each { |message| errors.add(:config, "forum: #{message}") }
  end

  def forum_errors
    return ['solo aplica al portal de Guías de Dali'] unless dali_portal?

    settings = forum
    [*forum_source_errors(settings), *forum_target_errors(settings)]
  end

  # De dónde se trae: la dirección.
  def forum_source_errors(settings)
    url = settings['url']
    return ['falta la dirección del foro'] if url.blank? && settings['categories'].any?
    return ['la dirección del foro debe empezar con https://'] if url.present? && !url.match?(FORUM_URL)

    []
  end

  # A dónde llega: autor y categorías del portal.
  def forum_target_errors(settings)
    author_id = settings['author_id']
    [
      ('elige quién firma los artículos' if author_id.nil? && settings['categories'].any?),
      ('el autor no es de la cuenta' unless author_id.nil? || account.users.exists?(author_id)),
      ('una categoría del portal no es de este portal' unless forum_categories_belong?(settings['categories']))
    ].compact
  end

  def forum_categories_belong?(entries)
    ids = entries.filter_map { |entry| entry['category_id'] }
    ids.empty? || categories.where(id: ids).count == ids.uniq.size
  end
end
