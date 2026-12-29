# frozen_string_literal: true

# Campaña Conseguir prospectos (2026-12-17) — al pasar al interesado o al agendar: lo que contestó queda en su contacto y, si
# se eligió, en su oportunidad (TrackingCampaigns::LeadOpportunity). Lo incluye Motor2::Functions::CampaignSellerOutcomes.
module Motor2::Functions::CampaignLeadOutcomes
  # Conseguir prospectos: dijo que le interesa y dejó de contestar las preguntas (TrackingCampaigns::QuietLeads): a una
  # persona, con lo que alcanzó a decir.
  def quiet_lead(summary)
    @tracking.update_columns(motor2_state: state.merge('lead' => 'done'), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    text = [summary, TrackingCampaigns::LeadOpportunity.answers_text(state['answers'])].compact_blank.join("\n")
    Motor2::Relay.new(@tracking, @conversation, @function).person!(text)
    keep_lead(text)
  end

  private

  def relayed(text)
    agent = Motor2::Relay.target_for(@tracking, @function)&.dig(:agent)
    Motor2::Relay.new(@tracking, @conversation, @function).call(text)
    keep_lead(text, agent: agent)
  end

  # Conseguir prospectos: lo que contestó queda en el contacto y, si se eligió, su oportunidad en el embudo. Si lo recibe
  # un agente de IA que ya crea la oportunidad, la crea él (no dos). Un error aquí no detiene la entrega ni la cita.
  def keep_lead(summary, agent: nil)
    return if @conversation.nil? || @function.try(:lead).blank?

    Motor2::ProspectRecord.save(@conversation.contact, @template, { 'answers' => lead_answers })
    return if creates_opportunity?(agent)

    opportunity = TrackingCampaigns::LeadOpportunity.new(@tracking, @conversation, @function)
    ticket = opportunity.call(summary)
    note("Oportunidad #{ticket.folio}#{' (ya la tenía abierta: se usa esa)' if opportunity.reused}.") if ticket
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_2')
    Rails.logger.error("[CampaignSellerOutcomes] prospecto #{@tracking.id}: #{e.class}: #{e.message}")
  end

  def lead_answers = state['answers'].to_h.reject { |_, answer| answer == Motor2::Skills::Lead::NO_ANSWER }

  def creates_opportunity?(agent) = agent.present? && Motor2::Config.new(agent).function.try(:opportunity?) == true
end
