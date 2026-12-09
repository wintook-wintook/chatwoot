# frozen_string_literal: true

# Motor 2.0 — lo que el código recuerda de cada cliente (contact_trackings.motor2_state).
# El modelo no lo escribe a mano: lo mueven las habilidades (guardar_dato, siguiente_oferta…).
# En el chat de prueba vive solo en memoria y regresa a la pantalla.
#
#   { 'data' => { 'carrera' => 'Derecho' }, 'offer_step' => 1, 'welcome_sent' => true,
#     'files_sent' => [3, 7], 'case_id' => 12, 'appointment' => { 'id' => 5, 'at' => '…' },
#     'contact' => { 'correo' => 'mario@acme.com', 'empresa' => 'Acme' } }   lo que dio con actualizar_contacto
class Motor2::State
  attr_reader :values

  def initialize(values = {})
    @values = values.to_h.deep_stringify_keys
  end

  def [](key) = @values[key.to_s]

  def dig(*keys) = @values.dig(*keys.map(&:to_s))

  def []=(key, value)
    @values[key.to_s] = value
  end

  def data = (@values['data'] ||= {})

  # Lo que el cliente dio con actualizar_contacto (2026-12-09): cuenta como «ya lo tengo» en los turnos que siguen,
  # aunque no se haya guardado en el contacto (chat de prueba, o el correo ya es de otro contacto).
  def contact = (@values['contact'] ||= {})

  def files_sent = (@values['files_sent'] ||= [])

  def to_h = @values
end
