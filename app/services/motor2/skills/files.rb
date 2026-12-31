# frozen_string_literal: true

# «Archivos con regla» — los archivos del agente (ai_agent_attachments) con la misma regla por
# archivo que la ficha 1.0 (tracking_templates.resources['files']):
#   { 'brochure' => { 'about' => 'folleto con los 3 paquetes y sus precios', 'ask' => true, 'welcome' => false,
#                     'attempts' => [2], 'booking' => true, 'tickets' => ['*'], 'interest' => true, 'confirm' => true } }
# «Cuando lo pidan o le sirva» es la herramienta enviar_archivo; con la bienvenida, al agendar y al levantar
# un caso los manda el código; en el intento N, ContactTrackings::AttemptFiles (el del 1.0). Del Vendedor de
# campaña: 'interest' (al mostrar interés, en el relevo) y 'confirm' (al confirmar el evento).
# El modelo no ve la imagen: solo su descripción ('about'), así sabe cuándo sirve y no inventa lo que trae.
# Nunca se manda dos veces el mismo archivo salvo que el cliente lo vuelva a pedir; máximo MAX_PER_MESSAGE.
# 'topics' (Plan-Venta-Unidades U2, «cuando se hable de…»): «financiamiento, crédito, enganche»; si el último mensaje del
# cliente trae una de esas palabras, el código lo manda una vez por plática (la imagen de la caja de Seminuevos Valera).
class Motor2::Skills::Files < Motor2::Skills::Base
  MAX_PER_MESSAGE = 2

  def self.key = 'files'

  def on? = askable.any? || topic_rules.any?

  def tools
    return [] if offered.empty?

    [fn('enviar_archivo', "Manda un archivo al cliente cuando lo pida o le sirva: #{catalog_text}.",
        { nombre: { type: 'string', enum: offered }, reenviar: { type: 'boolean', description: 'Solo si pide que se lo mandes otra vez' } },
        %w[nombre])]
  end

  def instructions
    return '' if offered.empty?

    '- Archivos: mándalos con enviar_archivo (no escribas «te envío la foto» sin usarla). No ves lo que hay dentro: ' \
      'de un archivo di solo lo que dice su descripción. Máximo 2 por mensaje.'
  end

  def call(_name, args)
    name = args['nombre'].to_s
    return { error: "No hay un archivo «#{name}»." } unless offered.include?(name)
    return { error: 'Pidió la foto de una unidad: ese archivo no es de ella (usa ver_unidad; si no tiene fotos, díselo).' } if unit_photo?
    return { ya_enviado: true, nota: 'Ya se lo mandaste: dile que está arriba en la plática.' } if sent?(name) && !args['reenviar']
    return { error: "Ya van #{MAX_PER_MESSAGE} en este mensaje: manda los demás después si los pide." } if full?

    @turn.attach(name) ? { ok: true, nota: 'Se manda junto con tu mensaje.' } : { error: 'No se pudo adjuntar.' }
  end

  # Los nombres con la regla (p. ej. 'interest' o 'confirm') que sí están subidos. source: lo que tiene #file_rules
  # (la Config, que junta los de la campaña y los del vendedor, o el agente).
  def self.with_rule(source, rule, attachments)
    names_where(source) { |r| r[rule.to_s] } & attachments.pluck(:name)
  end

  # Los de una regla («interest», «confirm») que aún no se le mandan, al mensaje de este turno. En correo, los de
  # «interest» ya fueron adjuntos al primer correo (ContactTrackings::AttemptFiles): no se repiten.
  def self.attach_unsent(turn, config, state, rule)
    names = with_rule(config, rule, config.attachments) - already_mailed(turn.tracking, config.campaign, rule)
    ids = config.attachments.where(name: names).pluck(:name, :id).to_h
    names.reject { |name| state.files_sent.include?(ids[name]) }.first(MAX_PER_MESSAGE).each { |name| turn.attach(name) }
  end

  # Lo que ya le llegó con el primer correo: los que se le pusieron (TrackingCampaigns::EmailFiles) o, en las demás
  # campañas, todos los de «cuando muestre interés».
  def self.already_mailed(tracking, campaign, rule)
    return [] unless sent_by_email?(tracking) && campaign
    return campaign.offer_files.map(&:name) if rule.to_s == 'interest' && !TrackingCampaigns::EmailFiles.on?(campaign)

    TrackingCampaigns::EmailFiles.on?(campaign) ? mailed_names(campaign) : []
  end

  def self.mailed_names(campaign)
    (TrackingCampaigns::EmailFiles.attached(campaign, 1) + TrackingCampaigns::EmailFiles.inserted(campaign, 1)).map(&:name)
  end

  def self.sent_by_email?(tracking) = tracking&.inbox&.email? && tracking.attempt_count.to_i.positive?

  # Los archivos que van con la bienvenida (los manda Motor2::Reply).
  def self.welcome_names(template) = names_where(template) { |rule| rule['welcome'] }

  def self.names_where(template, &)
    template.file_rules.select { |_name, rule| yield(rule.to_h) }.keys
  end

  # «Cuando se hable de…»: los que traen una palabra de su tema en el último mensaje del cliente, una vez por plática.
  def prepare(history)
    return if @turn.attempt? || topic_rules.empty? # en un recordatorio no: el cliente no acaba de escribir

    text = " #{UnitSales::AgentSearch.plain(history.reverse.find { |m| m[:role].to_s == 'user' }&.dig(:content))} "
    topic_names(text).each { |name| @turn.attach(name) unless full? }
  end

  private

  # Los que su tema sale en el texto y aún no se le mandan.
  def topic_names(text)
    ids = config.attachments.where(name: topic_rules.keys).pluck(:name, :id).to_h
    topic_rules.select { |name, words| state.files_sent.exclude?(ids[name]) && words.any? { |w| text.include?(" #{w} ") } }.keys
  end

  # { nombre => ['financiamiento', 'credito'] } de los archivos subidos con tema.
  def topic_rules
    @topic_rules ||= config.file_rules.filter_map do |name, rule|
      words = rule.to_h['topics'].to_s.split(',').map { |w| UnitSales::AgentSearch.plain(w) }.compact_blank
      [name, words] if words.any?
    end.to_h.slice(*config.attachments.pluck(:name))
  end

  def askable
    @askable ||= self.class.with_rule(config, 'ask', config.attachments)
  end

  # Los que escoge el modelo: las imágenes de las ofertas por pasos las manda el código (Motor2::Skills::OfferSteps).
  def offered
    steps = @turn.find_skill('offer_steps')
    steps ? askable.reject { |name| steps.owns_file?(name) } : askable
  end

  # «folleto (los 3 paquetes y sus precios), mapa (cómo llegar al evento)»
  def catalog_text
    rules = config.file_rules
    offered.map { |name| [name, rules.dig(name, 'about').presence].compact.then { |n, a| a ? "#{n} (#{a})" : n } }.join(', ')
  end

  def full? = @turn.attachments.size >= MAX_PER_MESSAGE

  # Plática guiada: pidió la foto de una unidad (Motor2::Skills::Conversation).
  def unit_photo? = @turn.find_skill('conversation')&.photo_request?

  def sent?(name)
    attachment = config.attachments.find_by(name: name)
    attachment && state.files_sent.include?(attachment.id)
  end
end
