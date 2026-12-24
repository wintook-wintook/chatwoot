# Investigador de soporte · F6: tapa datos personales y secretos ANTES de que salgan hacia el modelo, también en los errores.
#   Redactor.data(valor)  datos de la empresa: correos, teléfonos, RFC, secretos; de una liga solo queda el dominio
#   Redactor.code(texto)  código del sistema: solo secretos (un número largo ahí no es un teléfono)
module Support::Investigator::Redactor
  HIDDEN = '[oculto]'.freeze
  SECRET_KEY = /token\z|secret|passw|api_?key|authorization|credential|signature|cookie|private_?key|\Ahmac/i
  PERSON_KEY = /\A(full_?|first_?|last_?|contact_?|customer_?|sender_?)name\z|\A(work_|street_|home_)?address|\Arfc\z|\Acurp\z/i
  SECRETS = [
    /\bsk-[\w-]{16,}/, /\bEAA[A-Za-z0-9]{20,}/, /\bgh[a-z]_[A-Za-z0-9]{20,}/, /\bgithub_pat_\w{20,}/, /\bAIza[\w-]{30,}/, /\bya29\.[\w.-]+/,
    /\bxox[a-z]-[\w-]{10,}/, /\bAKIA[A-Z0-9]{16}\b/, /\beyJ[\w-]{10,}\.[\w-]+(?:\.[\w-]+)?/, /\b\d{8,10}:[A-Za-z0-9_-]{30,}/,
    %r{(?<=Bearer )[\w.~+/-]+=*}i, /-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(?:-----END [A-Z ]*PRIVATE KEY-----|\z)/m
  ].freeze
  ASSIGNED = /((?:token|secret|passw(?:or)?d|api_?key)\w*["']?\s*(?:=>|[:=])\s*)(["'])[^"'\s]{8,}\2/i
  URL = %r{\b([a-z][a-z0-9+.-]*)://(?:[^\s/@"'<>]*@)?([^\s/?#"'<>]+)[^\s"'<>]*}i
  RFC = /\b[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}\b/i
  LONG = /\b(?=[\w-]*\d)[A-Za-z0-9_-]{40,}\b/
  DATE = /\A\d{4}-\d{2}-\d{2}/

  module_function

  def data(value)
    case value
    when Hash then value.to_h { |key, item| [text(key.to_s), field(key, item)] }
    when Array then value.map { |item| data(item) }
    when String then json(value) || text(value)
    else value
    end
  end

  def field(key, item) = hidden_key?(key, item) ? HIDDEN : data(item)

  def code(value) = secrets(value.to_s).gsub(ASSIGNED) { "#{Regexp.last_match(1)}#{Regexp.last_match(2)}#{HIDDEN}#{Regexp.last_match(2)}" }

  def hidden_key?(key, item) = item.present? && (key.to_s.match?(SECRET_KEY) || key.to_s.match?(PERSON_KEY))

  # Las columnas JSON llegan como texto: se abren para tapar por llave.
  def json(value)
    return unless value.start_with?('{', '[')

    parsed = JSON.parse(value)
    data(parsed) if parsed.is_a?(Hash) || parsed.is_a?(Array)
  rescue JSON::ParserError
    nil
  end

  def text(value)
    out = code(value).gsub(URL) { "#{Regexp.last_match(1)}://#{Regexp.last_match(2)}/…" }
    out = out.gsub(Support::ConversationLog::EMAIL, '[correo]').gsub(RFC, '[rfc]').gsub(LONG, HIDDEN)
    out.gsub(Support::ConversationLog::PHONE) { |found| found.match?(DATE) ? found : '[número]' }
  end

  def secrets(value) = SECRETS.reduce(value) { |out, pattern| out.gsub(pattern, HIDDEN) }
end
