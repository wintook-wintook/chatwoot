# Investigador de soporte · G3 (docs/soporte_configuracion_o_codigo_plan.md §3): le hace al agente la misma pregunta 3 veces, en seco.
# Separa «la IA no siguió la indicación» (a veces falla) de «siempre falla» (configuración o código).
#   1.0  ContactTrackings::Assistant::DryRunService con la copia del seguimiento: ruta, fuente y etiqueta. No redacta la respuesta.
#   2.0  Motor2::Probe con la ficha de hoy: la respuesta completa y lo que usó.
# No manda ni guarda nada: Toolbox impide escribir, y al agente no se le pasan la conversación, las citas ni los casos reales. Los errores de
# la prueba se atrapan: guardados parecerían una falla del cliente. Gasta la IA de la empresa. Va en serie: con las conexiones agotadas el
# clasificador contesta «ruta por defecto» y se leería como que la IA cambió de opinión.
class Support::Investigator::Repeat
  TIMES = 3
  CONTEXT = 4 # los mismos mensajes anteriores que ve el clasificador del 1.0
  KEEP = %w[data contact].freeze # de la memoria del 2.0, solo lo que dijo el cliente
  NOTICE = {
    '1' => 'El 1.0 en seco no redacta la respuesta ni consulta foro, CONTPAQi, hojas en modo Datos ni ERP: si aquí todo sale bien, la falla pudo ' \
           'ser al redactar.',
    '2' => 'No conoce las citas ni los casos reales de ese cliente, y usa la ficha de hoy. Di en fallas_al_repetir en cuántas se repite la queja.'
  }.freeze

  attr_reader :runs

  def initialize(turn)
    @turn = turn
    @runs = []
  end

  def message_id = @turn.incoming.id

  def call
    check!
    @runs = Array.new(TIMES) { once }
    { motor: @turn.engine, original: original, repeticiones: @runs, completas: complete?, misma_ruta: (same_route if one?),
      agente_cambio_despues: changed_since?, aviso: NOTICE[@turn.engine] }.compact
  end

  # Las 3 terminaron y ninguna se quedó a medias: solo así se puede concluir algo.
  def complete? = @runs.size == TIMES && @runs.none? { |run| run[:no_vale] }

  # Falló unas sí y otras no. En el 1.0 lo mide el código (la ruta); en el 2.0 lo cuenta quien leyó las respuestas.
  def inconsistent?(failures)
    return false unless complete?

    one? ? routes.uniq.size > 1 : failures.to_i.between?(1, TIMES - 1)
  end

  # 1.0: las 3 cayeron en la misma ruta que la original, así que lo que falló fue la redacción (probable: no se ve).
  def steady? = one? && complete? && original[:ruta].present? && same_route == TIMES && @runs.none? { |run| run[:motivo] == 'no_match' }

  # En cuántas se repitió la ruta original; si no quedó guardada, la más frecuente.
  def same_route = original[:ruta] ? routes.count(original[:ruta]) : routes.tally.values.max.to_i

  def one? = @turn.engine == '1'

  private

  def routes = @runs.pluck(:ruta)

  def check!
    deny!('Ese mensaje no tiene agente.') if @turn.template.nil? || @turn.incoming.nil?
    deny!('El agente 1.0 no tiene varias rutas: en seco siempre saldría igual. Repetir no aporta nada.') if single_route?
    deny!('El mensaje no tiene texto: no se puede repetir.') if question.blank?
    deny!('La IA de esa empresa no está disponible.') unless ai?
  end

  def single_route? = one? && @turn.routes.size < 2

  def deny!(text) = raise(Support::Investigator::Denied, text)

  # El 1.0 solo usa la llave de la empresa; el 2.0 también la incluida.
  def ai?
    account = @turn.account
    (one? ? Kontrolya::AiTrial.own_key(account).present? : Kontrolya::AiTrial.available?(account)) && !Kontrolya::AiHealth.blocked?(account)
  end

  def once
    result = nil
    errors = Support::InternalErrors.capture { result = one? ? run_one : run_two }
    wrote = errors.any? { |error| error[:error_class] == 'ActiveRecord::ReadOnlyError' }
    result[:no_vale] ||= 'El agente quiso guardar algo y en la prueba no se puede.' if wrote
    result.merge(errores: errors.map { |error| error.slice(:error_class, :message, :frames) }.presence).compact
  rescue StandardError => e
    Rails.logger.warn("[investigador] repetir: #{e.class}")
    { no_vale: "Tronó al repetir (#{e.class}).", errores: [{ error_class: e.class.name, frames: Support::InternalErrors.frames_of(e.backtrace) }] }
  end

  # ---- 1.0 ----
  def run_one
    result = nil
    traced = {}
    ContactTrackings::EngineTrace.run(Message.new) do
      result = dry_run
      traced = ContactTrackings::EngineTrace.data
    end
    return { no_vale: 'No tiene Entrenamiento que repetir.' } unless result.success?

    source = result.payload[:source]
    { ruta: result.payload.dig(:routes, :chosen) || 'ninguna', como: traced.dig('ruta', 'como'), etiqueta: result.payload[:tag],
      fuente: source[:directive]&.truncate(200), motivo: source[:reason]&.to_s, encontro: source[:items]&.pluck(:title),
      no_vale: unanswered(traced) }.compact
  end

  # Si OpenAI falló, el clasificador se va a la ruta por defecto sin avisar: se nota en que no hubo consumo.
  def unanswered(traced)
    'OpenAI no contestó al elegir la ruta.' if traced.dig('ruta', 'como').in?(%w[por_defecto sin_ruta]) && traced['uso'].nil?
  end

  def dry_run
    ContactTrackings::Assistant::DryRunService.new(@turn.account, draft: @turn.prompt, question: question, inbox: @turn.conversation.inbox,
                                                                  recent_context: context).call
  end

  def question = @question ||= ContactTrackings::AttachmentText.message_text(@turn.incoming).strip

  # Como ContactTrackingResponseAnalyzerJob#get_recent_context.
  def context
    before = messages.where('messages.id < ?', @turn.incoming.id).order(id: :desc).limit(CONTEXT).to_a.reverse
    before.select { |message| ContactTrackings::ContextLine.recent?(message, @turn.incoming) }.map do |message|
      "#{message.incoming? ? 'Cliente' : 'Bot'}: #{ContactTrackings::ContextLine.brief(ContactTrackings::AttachmentText.message_text(message))}"
    end.join("\n")
  end

  # ---- 2.0 ----
  def run_two
    result = Motor2::Probe.new(@turn.template, messages: history.map(&:dup), state: memory, campaign: @turn.tracking&.tracking_campaign).call
    used = result[:trace].to_h
    { respuesta: result[:reply], decision: result[:decision]&.first, **used_by(used), no_vale: ("No contestó: #{result[:error]}" if result[:error]) }
      .compact
  end

  def used_by(trace)
    { herramientas: Array(trace['tools']).map { |tool| tool.slice('name', 'args', 'error') },
      encontro: Array(trace['sources']).select { |source| Array(source['found']).any? }.pluck('name').uniq }
  end

  def history = @history ||= Motor2::Prompt.history(@turn.conversation, upto: last_customer)

  # Hasta el último que escribió antes de la respuesta: una sola contesta a los seguidos.
  def last_customer
    return @turn.incoming unless @turn.reply

    messages.where(message_type: :incoming).where('messages.id < ?', @turn.reply.id).order(id: :desc).first
  end

  def memory = @turn.tracking&.motor2_state.to_h.slice(*KEEP).deep_dup

  # ---- los dos ----
  def messages = @turn.conversation.messages.reorder(nil).where(private: false, message_type: %i[incoming outgoing])

  def original
    @original ||= if one?
                    { ruta: @turn.trace.dig('ruta', 'nombre'), como: @turn.trace.dig('ruta', 'como') }.compact
                  else
                    { respuesta: @turn.reply&.content, **used_by(@turn.trace) }.compact
                  end
  end

  # El 1.0 repite con su copia; el 2.0 con la ficha de hoy, que pudo cambiar.
  def changed_since? = !one? && @turn.template.updated_at > @turn.starts_at
end
