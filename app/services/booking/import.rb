# frozen_string_literal: true

# Plan-Agenda-Citas — «Traer las citas de mis agentes»: por cada agente del Motor 2.0 que agenda (con personas en su
# agenda) y todavía no tiene tipo de cita, crea «Citas de <agente>» con lo que tenía (quién atiende, minutos, modalidad,
# lugar, servicios) y se lo asigna. Agenda igual que antes; desde ahí se cambia en un solo lugar.
#
#   Booking::Import.new(account).call → ['Citas de Ana – Facebook', …]
class Booking::Import
  MODALITIES = { 'oficina' => 'in_person', 'llamada' => 'call', 'videollamada' => 'video', 'visita' => 'on_site' }.freeze

  def initialize(account)
    @account = account
  end

  def call
    agents.filter_map { |template| import(template) }
  end

  private

  def agents = @account.tracking_templates.where(engine: Motor2::ENGINE).order(:id)

  def import(template)
    return if template.motor2.to_h.dig('booking', 'appointment_type_id').present?

    settings = Motor2::Config.new(template).skill('appointments')
    users = Array(settings['user_ids']).map(&:to_i) & @account.users.ids
    return if users.empty?

    type = create_type(template, settings, users)
    template.update!(motor2: template.motor2.to_h.merge('booking' => { 'appointment_type_id' => type.id }))
    type.name
  rescue StandardError => e
    Rails.logger.warn("[Booking::Import] agente #{template.id}: #{e.message}")
    nil
  end

  def create_type(template, settings, users)
    type = AppointmentType.create!(
      account: @account, name: "Citas de #{template.name}".first(120), minutes: minutes(template, settings),
      modality: MODALITIES.fetch(settings['kind'].to_s, 'call'), location: settings['location'].presence,
      duration_mode: settings['services'] == true ? 'services' : 'fixed', customer_chooses: settings['services'] == true
    )
    users.each { |id| type.appointment_type_hosts.create!(user_id: id) }
    type
  end

  def minutes(template, settings) = (settings['minutes'].presence || template.calendar_event_duration || 30).to_i.clamp(15, 240)
end
