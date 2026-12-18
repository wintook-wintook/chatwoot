# frozen_string_literal: true

# «Vendedor de campaña» · Conseguir prospectos (kind appointments, antes «Generar citas», 2026-12-17): lo que busca cuando no
# se marca la cita, sus preguntas al interesado y si crea la oportunidad (TrackingCampaigns::LeadOptions).
module Motor2::Functions::CampaignProspects
  # Sin la casilla «Agendarle una cita»: lo que busca es el interesado, no la cita.
  PROSPECTS_TEXT = 'CONSEGUIR PROSPECTOS: presentar lo que hace la empresa (y su gancho, si lo hay) para que le interese y alguien ' \
                   'del equipo lo atienda. No vendes productos ni cotizas; si pregunta un precio, dilo solo si está en LA FICHA o ' \
                   'en tus fuentes.'

  def prospects? = purpose == TrackingCampaigns::LeadOptions::KIND && answer(:offer_goal) != 'appointment'

  def purpose_text = prospects? ? PROSPECTS_TEXT : self.class::PURPOSE_TEXT[voice]

  # Las preguntas y la oportunidad: Conseguir prospectos y, desde 2026-12-18, Ofrecer y Vender productos.
  def lead = TrackingCampaigns::LeadOptions.kind?(purpose) ? answer(:lead).to_h : {}

  def lead_questions
    return [] unless lead['ask']

    Array(lead['questions']).compact_blank.each_with_index.map { |ask, i| { number: i + 1, ask: ask } }
  end

  def lead_opportunity? = lead['opportunity'] == true
end
