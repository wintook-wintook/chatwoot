# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-OBLIG — obligaciones comunes de México para agregarlas con un clic (Catálogos ›
# Obligaciones). Las fechas son las generales del SAT/IMSS/INFONAVIT; cada despacho las puede editar (p. ej. el
# impuesto sobre nómina cambia por estado y la DIOT vence el último día del mes siguiente).
module Obligations::Presets
  LIST = [
    { key: 'isr_iva', name: 'Declaración mensual ISR e IVA', frequency: 'monthly', due_day: 17 },
    { key: 'retenciones', name: 'Retenciones de ISR (sueldos y honorarios)', frequency: 'monthly', due_day: 17 },
    { key: 'diot', name: 'DIOT', frequency: 'monthly', due_day: 31 },
    { key: 'imss', name: 'Cuotas IMSS', frequency: 'monthly', due_day: 17 },
    { key: 'infonavit', name: 'Aportaciones INFONAVIT (bimestral)', frequency: 'bimonthly', due_day: 17, due_month: 1 },
    { key: 'isn', name: 'Impuesto sobre nómina (estatal)', frequency: 'monthly', due_day: 17 },
    { key: 'contabilidad', name: 'Contabilidad electrónica (balanza)', frequency: 'monthly', due_day: 3 },
    { key: 'anual_pm', name: 'Declaración anual personas morales', frequency: 'annual', due_day: 31, due_month: 3 },
    { key: 'anual_pf', name: 'Declaración anual personas físicas', frequency: 'annual', due_day: 30, due_month: 4 }
  ].freeze

  module_function

  def all(account)
    taken = ObligationType.where(account_id: account.id).pluck(:preset).compact
    LIST.map { |p| p.merge(added: taken.include?(p[:key])) }
  end

  # Agrega las que faltan (por clave); si ya hay una con el mismo nombre, no la duplica.
  def add!(account, keys)
    position = ObligationType.where(account_id: account.id).maximum(:position).to_i
    LIST.select { |p| keys.include?(p[:key]) }.filter_map do |preset|
      next if ObligationType.where(account_id: account.id).exists?(['preset = ? OR LOWER(name) = ?', preset[:key], preset[:name].downcase])

      position += 1
      ObligationType.create!(account: account, preset: preset[:key], position: position, **preset.except(:key))
    end
  end
end
