# frozen_string_literal: true

# Plan-Encuestas — quien contesta por la liga general / QR o llega por un referido: se busca por teléfono o correo en
# la cuenta y, si no está, se da de alta (los referidos como prospecto, con el responsable de quien recomendó).
#
#   Surveys::PublicContact.new(account).find_or_create(name: 'Ana', reach: '55 1234 5678', lead: true, owner_id: 3)
class Surveys::PublicContact
  def initialize(account)
    @account = account
  end

  def find_or_create(name:, reach:, lead: false, owner_id: nil, note: nil)
    email, phone = split(reach)
    return nil if name.to_s.strip.blank? && email.nil? && phone.nil?

    contact = find(email, phone) || create(name, email, phone, lead, owner_id)
    contact.update!(additional_attributes: contact.additional_attributes.to_h.merge('referral_note' => note)) if note.present?
    contact
  end

  private

  def split(reach)
    text = reach.to_s.strip
    return [text.downcase, nil] if text.match?(Devise.email_regexp)

    [nil, phone(text)]
  end

  # 10 dígitos = México (+52); con lada de país se respeta.
  def phone(text)
    digits = text.gsub(/\D/, '')
    return if digits.length < 10

    number = digits.length == 10 && !text.start_with?('+') ? "+52#{digits}" : "+#{digits}"
    number if number.match?(/\A\+[1-9]\d{9,14}\z/)
  end

  def find(email, phone)
    scope = @account.contacts
    (phone && scope.find_by(phone_number: phone)) || (email && scope.where('LOWER(email) = ?', email).first)
  end

  def create(name, email, phone, lead, owner_id)
    attrs = { name: name.to_s.strip.first(120).presence || phone || email, email: email, phone_number: phone }
    attrs[:contact_type] = :lead if lead
    attrs[:owner_id] = owner_id if owner_id && @account.users.exists?(id: owner_id)
    Alternates::Limits.inbound { @account.contacts.create!(attrs) } # cuenta alterna: quien llega por la página entra
  end
end
