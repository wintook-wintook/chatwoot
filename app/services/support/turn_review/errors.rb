# Soporte · G1, paso 2: ¿tronó algo en ese turno? (SupportInternalError, G0). La línea no se le enseña al cliente.
# Es causa comprobada solo si fue una falla y el agente se quedó callado; si contestó o hubo plan B, es sospecha.
class Support::TurnReview::Errors
  KEY = /OpenAI HTTP 40[134]\b/
  GOOGLE_ACCESS = /\A(Signet::|Google::Apis::AuthorizationError)/
  PROVIDER = /OpenAI\ HTTP\ (?:408|429|5\d\d)\b|\A(?:El\ modelo\ no\ respondió|Net::|Faraday::|Errno::|SocketError|OpenSSL::|EOFError|
              Google::Apis::(?:ServerError|RateLimitError|TransmissionError))/x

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

  def call = rows.map { |row| finding(row) }.uniq(&:code)

  # Los errores del turno, el más grave primero (también los usa el investigador).
  def rows
    scope = SupportInternalError.where(account_id: @turn.account.id, conversation_id: @turn.conversation.id)
    own = scope.where(message_id: @turn.incoming.id)
    loose = scope.where(message_id: nil).where(first_at: ..@turn.ends_at, last_at: @turn.starts_at..)
    own.or(loose).order(:level, :first_at).to_a # «error» va antes que «warning»
  end

  private

  def finding(row)
    status = row.level == 'error' && @turn.reply.nil? ? 'fail' : 'warn'
    origin = self.class.origin(row)
    origin == :unknown ? unknown : send(origin, status)
  end

  def build(...) = Support::TurnReview.finding(...)

  def key(status)
    return ours_key(status) unless Kontrolya::AiCourtesy.courtesy(@turn.account)[:state] == 'own'

    build('setup.openai_key', status, 'OpenAI rechazó tu llave al contestar ese mensaje', detail: 'Puede estar borrada o sin permiso.',
                                                                                          action: 'Pon una llave vigente de OpenAI.',
                                                                                          where: Support::AiAccountStatus::AI_WHERE)
  end

  def ours_key(status)
    build('ours.ai_key', status, 'Falló la IA que te presta Kontrolya al contestar ese mensaje', detail: 'No es algo que tú hayas hecho.',
                                                                                                 action: 'Levanta un caso a soporte.')
  end

  def google(status)
    build('setup.google_access', status, 'Google ya no dio permiso para usar el calendario o los archivos',
          detail: 'La conexión venció o se quitó.', action: 'Vuelve a conectar la cuenta de Google.', where: 'Agenda › Calendario')
  end

  def provider(status)
    build('provider.unavailable', status, 'Un servicio externo no respondió al contestar ese mensaje',
          detail: 'Suele ser pasajero (OpenAI, Google o la red).', action: 'Vuelve a intentarlo; si se repite, levanta un caso a soporte.')
  end

  def unknown = build('none.error', 'warn', 'Hubo un error al atender ese mensaje, pero no se sabe dónde')

  # Con dos errores nuestros distintos no se sabe cuál lo calló: sin firma, no se da por conocida.
  def signature
    found = rows.select { |row| row.level == 'error' && self.class.origin(row) == :ours }.map { |row| Support::FaultSignature.of(row) }.uniq
    found.first if found.one?
  end

  def ours(status)
    build('ours.internal_error', status, 'El sistema tuvo una falla al atender ese mensaje',
          signature: (signature if status == 'fail'), detail: 'No es algo que tú hayas hecho. Quedó guardada para revisarla.',
          action: 'Levanta un caso a soporte: lo revisamos nosotros.')
  end
end
