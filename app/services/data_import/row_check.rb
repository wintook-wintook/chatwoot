# M0 (docs/dali_terceros_y_correo_plan.md §5): por qué una fila no entra, en palabras de quien subió el archivo.
#   before(valores)  → lo que se ve en la fila, sin tocar todavía ningún contacto
#   after(contacto)  → lo que dijo el sistema al validarlo
# Dali agrupa los motivos separándolos por «, »: un motivo no puede traer esa coma.
module DataImport::RowCheck
  # 5.25512E+11: Excel cambió el número y ya no se sabe cuál era.
  DAMAGED = /\A\+?\d+(?:[.,]\d+)?e\+?\d+\z/i
  PHONE = /\A\+[1-9]\d{1,14}\z/

  module_function

  def before(values)
    phone = values[:phone_number]
    return text(:no_identity) if values.values_at(*DataImport::Reader::IDENTITY).all?(&:blank?)
    return if phone.blank?
    return text(:phone_damaged) if phone.match?(DAMAGED)

    text(:phone_invalid) unless DataImport::ContactManager.phone(phone).match?(PHONE)
  end

  def after(contact)
    contact.errors.map { |error| reason(error) }.uniq.join(', ')
  end

  def reason(error)
    kind = error.type == :taken ? 'taken' : 'invalid'
    I18n.t("data_import.rejected.#{error.attribute}_#{kind}", default: error.full_message.tr(',', ';'))
  end

  def text(key) = I18n.t("data_import.rejected.#{key}")
end
