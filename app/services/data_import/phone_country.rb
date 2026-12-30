# T-D27 (docs/dali_terceros_y_correo_plan.md §11): un teléfono de 10 dígitos no trae la lada del país. Antes solo se le ponía «+» y
# 5512345678 quedaba como un número de Brasil. Si la cuenta es de México se le agrega +52; si no se sabe, la fila se rechaza y se dice por qué.
#   complete('55 1234-5678') → '+525512345678' · nil si no se sabe el país · los demás teléfonos, tal como vienen
class DataImport::PhoneCountry
  NATIONAL = /\A\d{10}\z/
  SAMPLE = 200
  MIN_SAMPLE = 5
  MOSTLY = 0.8

  def initialize(account)
    @account = account
  end

  def complete(value)
    digits = DataImport::ContactManager.clean_phone(value)
    return value unless digits.match?(NATIONAL)
    return unless mexico?

    # Los celulares que llegaron por WhatsApp se guardan con +521: si ya está así, es la misma persona.
    mobile = "+521#{digits}"
    @account.contacts.exists?(phone_number: mobile) ? mobile : "+52#{digits}"
  end

  private

  def mexico?
    return @mexico if defined?(@mexico)

    @mexico = mexican_zones? || mexican_phones?
  end

  # La zona horaria de sus bandejas (UTC es la que traen de fábrica: no dice nada).
  def mexican_zones?
    zones = @account.inboxes.distinct.pluck(:timezone).compact_blank - %w[UTC Etc/UTC]
    zones.any? && (zones - TZInfo::Country.get('MX').zone_identifiers).empty?
  end

  # La mayoría de los contactos que ya tiene.
  def mexican_phones?
    phones = @account.contacts.where.not(phone_number: [nil, '']).order(id: :desc).limit(SAMPLE).pluck(:phone_number)
    phones.size >= MIN_SAMPLE && phones.count { |phone| phone.start_with?('+52') } >= phones.size * MOSTLY
  end
end
