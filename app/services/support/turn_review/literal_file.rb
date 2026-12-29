# Soporte · primera respuesta de Dali (docs/dali_primera_respuesta_plan.md P2): al cliente le llegó «{{lista_precios}}» en vez del archivo.
# Si el nombre es el de un archivo que el agente ya tenía y su Entrenamiento lo pide, lo escrito está bien y la falla es nuestra.
class Support::TurnReview::LiteralFile
  MARK = /\{\{\s*([^{}:.]+?)\s*\}\}/

  def initialize(turn)
    @turn = turn
  end

  def call
    return [] if @turn.reply.nil? || @turn.reply.attachments.any?

    names.filter_map { |name| review(name) }
  end

  private

  def names = (@turn.about.scan(MARK) + @turn.reply.content.to_s.scan(MARK)).flatten.map(&:downcase).uniq
  def told?(name) = @turn.prompt.scan(MARK).flatten.any? { |each| each.casecmp?(name) }

  def file?(name)
    AiAgentAttachment.where(tracking_template_id: @turn.template.id, created_at: ..@turn.reply.created_at)
                     .exists?(['LOWER(name) = ?', name])
  end

  def review(name)
    return unless told?(name) && file?(name)

    Support::TurnReview.finding('ours.file_not_sent', 'fail', "El agente debía mandar el archivo «#{name}» y el sistema no lo adjuntó",
                                detail: 'El archivo está subido y el nombre está bien escrito: no es algo que tú hayas hecho.',
                                action: 'Levanta un caso a soporte: lo revisamos nosotros. Mientras, manda el archivo a mano.')
  end
end
