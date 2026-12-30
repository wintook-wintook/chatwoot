class DataImport::ContactManager
  def initialize(account)
    @account = account
  end

  def build_contact(params)
    contact = find_or_initialize_contact(params)
    update_contact_attributes(params, contact)
    contact
  end

  def find_or_initialize_contact(params)
    contact = find_existing_contact(params)
    contact_params = params.slice(:email, :identifier, :phone_number)
    contact_params[:phone_number] = format_phone_number(contact_params[:phone_number]) if contact_params[:phone_number].present?
    contact ||= @account.contacts.new(contact_params)
    contact
  end

  def find_existing_contact(params)
    contact = find_contact_by_identifier(params)
    contact ||= find_contact_by_email(params)
    contact ||= find_contact_by_phone_number(params)

    update_contact_with_merged_attributes(params, contact) if contact.present? && contact.valid?
    contact
  end

  def find_contact_by_identifier(params)
    return unless params[:identifier]

    @account.contacts.find_by(identifier: params[:identifier])
  end

  def find_contact_by_email(params)
    return unless params[:email]

    @account.contacts.from_email(params[:email])
  end

  def find_contact_by_phone_number(params)
    return unless params[:phone_number]

    @account.contacts.find_by(phone_number: format_phone_number(params[:phone_number]))
  end

  # «+52 (55) 1234-5678», «'5255…» o «5255….0» (Excel) → +525512345678
  def self.phone(value)
    digits = clean_phone(value)
    digits.start_with?('+') ? digits : "+#{digits}"
  end

  def self.clean_phone(value) = value.to_s.strip.delete_prefix("'").delete_suffix('.0').gsub(/[[:space:]\-().]/, '')

  def format_phone_number(phone_number) = self.class.phone(phone_number)

  def update_contact_with_merged_attributes(params, contact)
    contact.identifier = params[:identifier] if params[:identifier].present?
    contact.email = params[:email] if params[:email].present?
    contact.phone_number = format_phone_number(params[:phone_number]) if params[:phone_number].present?
    update_contact_attributes(params, contact)
    contact.save
  end

  private

  # Plan-Organizaciones O4 — columna «organizacion» (o «organization»): RFC o nombre; si no
  # existe, se crea como prospecto. No va a los atributos personalizados.
  ORGANIZATION_COLUMNS = %w[organizacion organización organization].freeze

  def update_contact_attributes(params, contact)
    contact.name = params[:name] if params[:name].present?
    contact.additional_attributes ||= {}
    contact.additional_attributes[:company] = params[:company] if params[:company].present?
    contact.additional_attributes[:city] = params[:city] if params[:city].present?
    assign_organization(params, contact)
    contact.assign_attributes(custom_attributes: contact.custom_attributes.merge(
      params.except(:identifier, :email, :name, :phone_number, *ORGANIZATION_COLUMNS)
    ))
  end

  def assign_organization(params, contact)
    value = params.values_at(*ORGANIZATION_COLUMNS).find(&:present?).to_s.strip
    # Solo a quien no tiene: cambiar de una a otra es «Cambiar de organización».
    return if value.blank? || contact.organization_id.present?

    contact.organization = Organizations::CsvImport.find(@account, value) ||
                           @account.organizations.create!(name: value, stage: :prospect)
  end
end
