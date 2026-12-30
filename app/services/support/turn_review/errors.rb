# Soporte · G1, paso 2: ¿tronó algo en ese turno? (SupportInternalError, G0). La línea no se le enseña al cliente.
# Es causa comprobada si fue una falla y el agente se quedó callado, o si falló al buscar y contestó sin el dato (A0,
# docs/dali_terceros_y_correo_plan.md §7: antes se decía que el dato faltaba en la fuente). Si no, es sospecha.
class Support::TurnReview::Errors
  KEY = /OpenAI HTTP 40[134]\b/
  GOOGLE_ACCESS = /\A(Signet::|Google::Apis::AuthorizationError)/
  PROVIDER = /OpenAI\ HTTP\ (?:408|429|5\d\d)\b|\A(?:El\ modelo\ no\ respondió|Net::|Faraday::|Errno::|SocketError|OpenSSL::|EOFError|
              Google::Apis::(?:ServerError|RateLimitError|TransmissionError))/x

  # Al buscar en las fuentes: por dónde pasó el error. Revisar lo encontrado, redactar o mandar la respuesta no es buscar.
  SEARCH = %r{app/services/(?:knowledge_base_response_service|knowledge_base/|sheet_query_service|google_(?:docs|sheets)_service|external_db/|
              contact_trackings/sheet_|ai_follow_ups/knowledge_search|motor2/(?:search|forum_search|skills/knowledge)\.rb)}x
  NOT_SEARCH = %r{app/services/motor2/(?:answer_check|result_check)|[ .#](?:send_reply|save_history|follow_named_topic|staged_offers|
                  topic_subjects|call_openai_simple|business_text)\b}x
  NO_DATA = 'Falló al buscar en sus fuentes y contestó sin el dato: no quiere decir que falte ahí.'.freeze

  # De quién es un error guardado. Sin una línea nuestra no hay prueba de que sea nuestra (:unknown).
  def self.origin(row)
    text = "#{row.error_class} #{row.message}"
    return :key if text.match?(KEY)
    return :google if row.error_class.match?(GOOGLE_ACCESS)
    return :provider if text.match?(PROVIDER)

    row.frames.blank? ? :unknown : :ours
  end

  def initialize(turn)
    @turn = turn
  end

  # Lo comprobado primero: con el mismo código, no se queda la sospecha.
  def call = rows.map { |row| finding(row) }.partition { |item| item.status == 'fail' }.flatten(1).uniq(&:code)

  # Los errores del turno, el más grave primero (también los usa el investigador).
  def rows
    scope = SupportInternalError.where(account_id: @turn.account.id, conversation_id: @turn.conversation.id)
    own = scope.where(message_id: @turn.incoming.id)
    loose = scope.where(message_id: nil).where(first_at: ..@turn.ends_at, last_at: @turn.starts_at..)
    own.or(loose).order(:level, :first_at).to_a # «error» va antes que «warning»
  end

  private

  def finding(row)
    status = blamed?(row) ? 'fail' : 'warn'
    origin = self.class.origin(row)
    origin == :unknown ? unknown : send(origin, status)
  end

  def blamed?(row) = @turn.reply.nil? ? row.level == 'error' : lost_search?(row)

  def lost_search?(row)
    frames = Array(row.frames)
    @turn.without_data? && frames.any? { |line| line.match?(SEARCH) } && frames.none? { |line| line.match?(NOT_SEARCH) }
  end

  def why(status, text) = status == 'fail' && @turn.reply ? "#{NO_DATA} #{text}" : text

  def build(...) = Support::TurnReview.finding(...)

  def key(status)
    return ours_key(status) unless Kontrolya::AiCourtesy.courtesy(@turn.account)[:state] == 'own'

    build('setup.openai_key', status, 'OpenAI rechazó tu llave al contestar ese mensaje', detail: why(status, 'Puede estar borrada o sin permiso.'),
                                                                                          action: 'Pon una llave vigente de OpenAI.',
                                                                                          where: Support::AiAccountStatus::AI_WHERE)
  end

  def ours_key(status)
    build('ours.ai_key', status, 'Falló la IA que te presta Kontrolya al contestar ese mensaje',
          detail: why(status, 'No es algo que tú hayas hecho.'), action: 'Levanta un caso a soporte.')
  end

  def google(status)
    build('setup.google_access', status, 'Google ya no dio permiso para usar el calendario o los archivos',
          detail: why(status, 'La conexión venció o se quitó.'), action: 'Vuelve a conectar la cuenta de Google.', where: 'Agenda › Calendario')
  end

  def provider(status)
    build('provider.unavailable', status, 'Un servicio externo no respondió al contestar ese mensaje',
          detail: why(status, 'Suele ser pasajero (OpenAI, Google o la red).'),
          action: 'Vuelve a intentarlo; si se repite, levanta un caso a soporte.')
  end

  def unknown = build('none.error', 'warn', 'Hubo un error al atender ese mensaje, pero no se sabe dónde')

  # Con dos errores nuestros distintos no se sabe cuál lo calló: sin firma, no se da por conocida.
  def signature
    found = rows.select { |row| blamed?(row) && self.class.origin(row) == :ours }.map { |row| Support::FaultSignature.of(row) }.uniq
    found.first if found.one?
  end

  def ours(status)
    build('ours.internal_error', status, 'El sistema tuvo una falla al atender ese mensaje',
          signature: (signature if status == 'fail'), detail: why(status, 'No es algo que tú hayas hecho. Quedó guardada para revisarla.'),
          action: 'Levanta un caso a soporte: lo revisamos nosotros.')
  end
end
