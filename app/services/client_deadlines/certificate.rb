# frozen_string_literal: true

# Vencimientos del cliente — lee un certificado del SAT (.cer, DER o PEM): hasta cuándo vale, de qué RFC, su número
# y si parece CSD (trae sucursal, OU) o e.firma. Solo la parte pública: el .key y la contraseña nunca se piden.
#   ClientDeadlines::Certificate.read(file) → { expires_on:, rfc:, serial:, kind: }
module ClientDeadlines::Certificate
  class Invalid < StandardError; end

  module_function

  def read(file)
    raw = file.respond_to?(:read) ? file.read : file.to_s
    file.rewind if file.respond_to?(:rewind)
    cert = OpenSSL::X509::Certificate.new(raw)
    subject = cert.subject.to_a.to_h { |name, value, _type| [name, value.to_s] }
    { expires_on: cert.not_after.in_time_zone.to_date, rfc: rfc(subject), serial: serial(cert), kind: subject['OU'].present? ? 'csd' : 'efirma' }
  rescue OpenSSL::X509::CertificateError, ArgumentError
    raise Invalid, I18n.t('client_deadlines.errors.certificate')
  end

  # «x500UniqueIdentifier = RFC / CURP»: el RFC es lo primero.
  def rfc(subject) = subject['x500UniqueIdentifier'].to_s.split('/').first.to_s.strip.upcase.presence

  # El SAT pone el número (20 dígitos) en ASCII dentro del serial: 3330… → «30…».
  def serial(cert)
    hex = cert.serial.to_s(16)
    text = [hex.length.odd? ? "0#{hex}" : hex].pack('H*')
    text.match?(/\A\d+\z/) ? text : cert.serial.to_s
  end
end
