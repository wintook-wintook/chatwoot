# Organizaciones › Importar CSV: el domicilio principal por partes (calle … país). Solo si el renglón trae alguna de
# esas columnas; lo vacío deja lo que tenía. La ciudad se busca en su estado (por nombre o abreviatura) del país
# (por nombre o clave; vacío = el predeterminado) y, si no existe, se da de alta como al capturarla en el formulario.
class Organizations::CsvAddress
  F = Organizations::CsvFields
  PLACE = %w[ciudad estado pais].freeze

  def initialize(account, organization, row)
    @account = account
    @organization = organization
    @row = row
  end

  def save!
    return unless address_columns?

    address = @organization.addresses.find(&:is_primary?) || @organization.addresses.new(account: @account, is_primary: true)
    F::ADDRESS.each { |column, field| address[field] = @row[column] if @row[column].present? }
    address.city = city if @row['ciudad'].present?
    address.save!
  end

  private

  def address_columns? = (F::ADDRESS.keys + PLACE).any? { |column| @row[column].present? }

  def city
    state = find_state
    name = @row['ciudad'].first(50)
    state.cities.find_by('LOWER(name) = ?', name.downcase) || state.cities.create!(account: @account, name: name)
  end

  def find_state
    value = @row['estado'].to_s.downcase
    raise ArgumentError, I18n.t('organizations.import.state_required') if value.blank?

    country.states.find_by('LOWER(name) = :v OR LOWER(abbreviation) = :v', v: value) ||
      raise(ArgumentError, I18n.t('organizations.import.missing', column: 'estado', value: @row['estado']))
  end

  def country
    countries = @account.crm_countries
    value = @row['pais'].to_s.downcase
    found = if value.present?
              countries.find_by('LOWER(name) = :v OR LOWER(iso_code) = :v OR LOWER(abbreviation) = :v', v: value)
            else
              countries.order(is_default: :desc, id: :asc).first
            end
    found || raise(ArgumentError, I18n.t('organizations.import.missing', column: 'pais', value: @row['pais']))
  end
end
