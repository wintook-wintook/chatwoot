# GO0 (docs/dali_terceros_y_correo_plan.md §6): la sincronización de un Doc o una Hoja siempre termina en «lista» o en «falló», con su
# motivo (config['last_error']) y su tipo (config['last_error_kind'], ver GoogleErrorReason). Antes, sin conexión, sin liga o con el
# documento vacío se quedaba «sincronizando»; y si OpenAI fallaba decía que estaba al día.
module GoogleFileSync
  extend ActiveSupport::Concern
  include KnowledgeEmbeddable

  class Stopped < StandardError
    attr_reader :kind

    def initialize(kind)
      @kind = kind
      super(GoogleErrorReason.text(kind))
    end
  end

  private

  def stop!(kind) = raise(Stopped, kind)

  # Lo que se iba a vectorizar y no se pudo.
  def embed(account, text)
    generate_embedding(account, text).tap { |embedding| @not_embedded = true if embedding.nil? }
  end

  def sync_done(source, modified_time)
    source.update!(last_synced_at: Time.current, sync_status: 'idle',
                   config: source.config.merge('modified_time' => modified_time).except('last_error', 'last_error_kind'))
  end

  def sync_failed(source, error)
    return if source.nil?

    kind = error.is_a?(Stopped) ? error.kind : GoogleErrorReason.kind(error.message)
    source.update(sync_status: 'error', config: source.config.merge(
      'last_error' => GoogleErrorReason.text(kind) || error.message.to_s.truncate(180), 'last_error_kind' => kind&.to_s
    ).compact)
  end
end
