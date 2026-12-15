# frozen_string_literal: true

# Motor 2.0 — el chat de prueba: el usuario es el cliente y el agente contesta con lo que hay en
# la pantalla. No guarda ni manda nada; la memoria del cliente (datos, escalón de oferta, cita)
# va y viene con la pantalla. Regresa también qué hizo el agente (la traza) para enseñarla bajo
# cada respuesta.
class Motor2::Probe
  # answers: encima de lo del agente (la oferta de una Campaña con Vendedor IA, sin guardar).
  # campaign: la campaña guardada, para que pruebe con SUS imágenes y archivos (los de «Cuando muestre interés», «Al
  # confirmar»…); lo de la pantalla (answers) gana sobre lo guardado.
  def initialize(template, messages:, state: {}, answers: nil, campaign: nil)
    @template = template
    @campaign = campaign
    @answers = answers
    @messages = messages
    @state = Motor2::State.new(state)
  end

  def call
    config = Motor2::Config.new(@template, campaign: @campaign, answers: @answers)
    booked_before = booked_count
    case_before = @state['case_folio']
    result = Motor2::Runner.new(config, state: @state, history: @messages, welcome: first_welcome(config)).call
    return { error: result.error, trace: result.trace } if result.error

    case_created = @state['case_folio'].present? && @state['case_folio'] != case_before
    reply = with_closing(config, result, booked_count > booked_before, case_created)
    { reply: reply, decision: result.decision, trace: result.trace, state: @state.to_h,
      files: result.attachments.pluck(:name), previews: previews(result.attachments), labels: Array(result.labels) }
  end

  private

  # El mensaje final de la empresa, como se lo mandaría (Motor2::Functions::ProspectClosing): sin conversación, con a
  # quién se pasaría y la cita de prueba; sin oportunidad real, la frase del folio no sale.
  def with_closing(config, result, booked, case_created)
    decision = Motor2::Functions::CampaignTalk.closing_decision(config.function, result.decision, nil)
    kind = Motor2::Functions::ProspectClosing.kind_for(config.function, decision, booked: booked, case_created: case_created,
                                                                                  sent: @state['closing_sent'].present?)
    return result.reply unless kind

    closing = Motor2::Functions::ProspectClosing.new(config.function, kind, conversation: nil, state: @state.to_h, booked: booked).text
    @state['closing_sent'] = true if kind == 'qualified' && closing
    Motor2::Functions::ProspectClosing.join(result.reply, closing, kind)
  end

  def booked_count = Array(@state['appointments']).count { |a| !a.to_h['cancelled'] } + (@state['appointment'].present? ? 1 : 0)

  # Para ver en «Probar» lo que mandaría: nombre, liga y si es imagen (miniatura).
  def previews(attachments)
    attachments.filter_map do |a|
      blob = ActiveStorage::Blob.find_signed(a[:signed_id])
      next unless blob

      { name: a[:name], url: Rails.application.routes.url_helpers.rails_blob_path(blob, only_path: true),
        image: blob.content_type.to_s.start_with?('image/') }
    end
  end

  # Como con un cliente: la bienvenida combinada va en la primera respuesta (agentes de una función).
  def first_welcome(config)
    return nil unless config.function && config.welcome.present?

    return nil if @messages.any? { |m| m.to_h.symbolize_keys[:role].to_s == 'assistant' }

    # Sin cliente de verdad: {{contacto}} se quita y {{agente}} lleva el nombre del agente.
    Motor2::Welcome.render(config.welcome, agent_name: config.display_name)
  end
end
