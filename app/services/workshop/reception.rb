# Plan-Servicio-Taller-Equipos T2 — recibir un equipo en el taller (mostrador, celular o tableta):
#   1. el cliente (el elegido o uno nuevo con nombre y teléfono);
#   2. el equipo: el elegido, el que tiene ese identificador (si era de otro cliente, pasa a este: el historial sigue
#      al equipo) o uno nuevo con su tipo y campos. El tipo es obligatorio (2026-12-17): sin él no hay hoja de
#      recepción ni medidor; a uno registrado sin tipo se le pide al recibirlo;
#   3. la lectura del medidor (si su tipo tiene) — si es menor que la anterior se avisa, no se bloquea;
#   4. la orden en el tipo de caso de taller (Workshop::Setup.case_type_for), con la falla, la fecha promesa y, si el
#      equipo regresa en garantía, ligada a la orden anterior (Workshop::Warranty);
#   5. la hoja de recepción con respuestas, firma y fotos (EquipmentReception);
#   6. el aviso «Recibimos tu …» al cliente (Workshop::Notifier).
#
#   Workshop::Reception.new(account, user, params).call → { order:, reception:, warnings: [] }
class Workshop::Reception
  Error = Class.new(StandardError)

  def initialize(account, user, params)
    @account = account
    @user = user
    @params = params.to_h.with_indifferent_access
    @warnings = []
  end

  def call
    type = Workshop::Setup.case_type_for(@account)
    raise Error, I18n.t('workshop.errors.no_type') unless type
    raise Error, I18n.t('workshop.errors.no_templates') unless equipment_types.exists?

    order = reception = nil
    ActiveRecord::Base.transaction do
      contact = find_contact
      asset = find_asset(contact)
      check_required(asset)
      order = create_order(type, contact, asset)
      record_reading(asset, order)
      reception = create_reception(order, asset)
    end
    attach_photos(reception)
    Workshop::Notifier.new(order, actor: @user).notify(:received) unless @params[:notify] == false
    { order: order, reception: reception, warnings: @warnings }
  end

  private

  def find_contact
    return @account.contacts.find(@params[:contact_id]) if @params[:contact_id].present?

    data = @params[:contact].to_h
    raise Error, I18n.t('workshop.errors.no_contact') if data['name'].blank?

    phone = data['phone_number'].presence
    (phone && @account.contacts.find_by(phone_number: phone)) ||
      @account.contacts.create!(name: data['name'].to_s.squish, phone_number: phone, email: data['email'].presence)
  end

  def find_asset(contact)
    asset = @account.customer_assets.find_by(id: @params[:customer_asset_id]) if @params[:customer_asset_id].present?
    data = @params[:asset].to_h.with_indifferent_access
    asset ||= CustomerAsset.find_by_identifier(@account, data[:identifier])
    return new_asset(contact, data) unless asset

    update_asset(asset, contact, data)
  end

  def update_asset(asset, contact, data)
    asset.update!(equipment_type: chosen_type(data)) unless asset.equipment_type&.active?
    asset.update!(contact: contact, organization_id: contact.organization_id) if new_owner?(asset, contact)
    asset.update!(fields: asset.fields.to_h.merge(data[:fields].to_h)) if data[:fields].present?
    asset
  end

  def equipment_types = EquipmentType.where(account_id: @account.id, active: true)

  def chosen_type(data)
    equipment_types.find_by(id: data[:equipment_type_id]) || raise(Error, I18n.t('workshop.errors.no_equipment_type'))
  end

  # Cambió de dueño: lo trae otro contacto. Un equipo de la organización sin contacto que trae alguien de ella sigue
  # siendo de la organización (no se le pone contacto).
  def new_owner?(asset, contact)
    asset.contact_id ? asset.contact_id != contact.id : asset.organization_id != contact.organization_id
  end

  def new_asset(contact, data)
    raise Error, I18n.t('workshop.errors.no_equipment') if data[:identifier].blank? && data[:name].blank?

    type = chosen_type(data)
    @account.customer_assets.create!(contact: contact, organization_id: contact.organization_id, equipment_type: type,
                                     name: asset_name(type, data), identifier: data[:identifier], brand: data[:brand],
                                     model: data[:model], fields: data[:fields].to_h)
  end

  def asset_name(type, data)
    data[:name].presence || [type.name, data[:brand], data[:model]].compact_blank.join(' ').presence || data[:identifier]
  end

  def check_required(asset)
    items = asset.equipment_type&.intake_items || []
    answers = @params[:answers].to_h
    items.select { |i| i['required'] && i['kind'] != 'photo' }.each do |item|
      raise Error, I18n.t('workshop.errors.required_item', label: item['label']) if answers[item['key']].to_s.strip.blank?
    end
  end

  def create_order(type, contact, asset)
    warranty_of = Workshop::Warranty.claim_for(asset, @params[:meter_value])
    fault = @params[:reported_fault].to_s.strip
    order = Cases::OrchestratorService.new(account: @account, contact: contact).create_for_manual(
      case_type_id: type.id, title: title(asset, fault), description: fault.presence, assignee_id: @params[:assignee_id]
    )
    order.update!(customer_asset: asset, due_at: promised_at, on_site: false,
                  metadata: order.metadata.to_h.merge(warranty_of ? { 'warranty_of' => warranty_of.id } : {}))
    @warnings << { warranty_of: warranty_of.folio } if warranty_of
    order
  end

  def title(asset, fault)
    [asset.display_name, fault.truncate(60).presence].compact.join(' · ').truncate(255)
  end

  def promised_at
    Time.zone.parse(@params[:promised_at].to_s) if @params[:promised_at].present?
  rescue ArgumentError
    nil
  end

  def record_reading(asset, order)
    return if @params[:meter_value].blank? || !asset.equipment_type&.meter?

    reading = EquipmentReading.create!(account: @account, customer_asset: asset, case_ticket: order, user: @user,
                                       value: @params[:meter_value], read_at: Time.current, source: 'reception')
    return unless reading.lower_than_previous?

    @warnings << { lower_reading: I18n.t('workshop.errors.lower_reading', value: reading.value.to_s, previous: reading.previous.value.to_s) }
  end

  def create_reception(order, asset)
    EquipmentReception.create!(account: @account, case_ticket: order, customer_asset: asset, user: @user,
                               meter_value: @params[:meter_value].presence, answers: @params[:answers].to_h,
                               reported_fault: @params[:reported_fault].to_s.strip.presence, promised_at: order.due_at,
                               signature: signature, signed_by: @params[:signed_by].to_s.strip.first(120).presence)
  end

  # Solo una imagen PNG en data-URL (la firma del lienzo), con un tope de tamaño (como la de la cotización).
  def signature
    data = @params[:signature].to_s
    data if data.start_with?('data:image/png;base64,') && data.size < 400_000
  end

  def attach_photos(reception)
    Array(@params[:photos]).first(EquipmentReception::MAX_PHOTOS).each { |file| reception.photos.attach(file) }
  end
end
