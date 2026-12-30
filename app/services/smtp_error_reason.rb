# C0 (docs/dali_terceros_y_correo_plan.md §3): por qué no se pudo entrar al servidor de salida, en palabras.
module SmtpErrorReason
  KINDS = {
    credentials: [Net::SMTPAuthenticationError],
    not_found: [SocketError],
    unreachable: [Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Errno::ENETUNREACH, Errno::ETIMEDOUT],
    encryption: [OpenSSL::SSL::SSLError, EOFError, Errno::ECONNRESET, Net::SMTPUnsupportedCommand]
  }.freeze

  # Corre la prueba de conexión; si falla, truena con el motivo en palabras y el original queda en el registro.
  def self.explain(channel_data)
    yield
  rescue StandardError => e
    Rails.logger.error "[SmtpErrorReason] #{e.class}: #{e.message}"
    raise StandardError, text(e, address: channel_data[:smtp_address], port: channel_data[:smtp_port])
  end

  def self.text(error, address:, port:)
    kind, = KINDS.find { |_kind, classes| classes.any? { |klass| error.is_a?(klass) } }
    kind ? I18n.t("errors.inboxes.smtp.#{kind}", address: address, port: port) : error.message
  end
end
