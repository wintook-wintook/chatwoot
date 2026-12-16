require 'administrate/field/base'

# Súper Administrador › Cuentas: columna «IA de cortesía» (Kontrolya::AiCourtesy.courtesy, 2026-12-16).
# Activa (hasta, días, usos de hoy) · Usada · Disponible · Llave propia, y de dónde vino.
class AiCourtesyField < Administrate::Field::Base
  SOURCES = { 'registro' => 'registro', 'cliente' => 'cliente', 'super_admin' => 'súper admin' }.freeze

  def state = data.to_h[:state]

  def label
    c = data.to_h
    case c[:state]
    when 'active' then "🟢 Activa · hasta #{c[:until].strftime('%d/%m/%Y')} (#{c[:days_left]} días) · #{c[:used_today]}/#{c[:limit]} hoy"
    when 'used' then "⚪ Usada#{c[:until] ? " · terminó #{c[:until].strftime('%d/%m/%Y')}" : ''}"
    when 'own' then 'Llave propia'
    else '🔵 Disponible'
    end
  end

  def source = SOURCES[data.to_h[:source]]

  def to_s = [label, source].compact.join(' · ')
end
