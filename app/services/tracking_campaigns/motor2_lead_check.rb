# frozen_string_literal: true

# «Pruébalo y lanza» de una campaña Conseguir prospectos (2026-12-17). Lo incluye TrackingCampaigns::Motor2Check.
module TrackingCampaigns::Motor2LeadCheck
  private

  # Conseguir prospectos: las preguntas y la oportunidad (TrackingCampaigns::LeadOptions).
  def lead
    data = @brief['lead'].to_h
    return nil if data.blank?

    [lead_questions(data), (lead_opportunity(data) if data['opportunity'])].compact
  end

  def lead_questions(data)
    return nil unless data['ask']

    count = Array(data['questions']).size
    return item(:lead_questions, 'warning', 'Marcaste «Hacerle unas preguntas», pero no hay ninguna: lo pasará sin preguntarle.') if count.zero?

    many = count == 1 ? '1 pregunta' : "#{count} preguntas"
    item(:lead_questions, 'ok', "Cuando le interese le hace #{many}; si deja de contestar, se pasa igual.")
  end

  def lead_opportunity(data)
    type = TrackingCampaigns::LeadOpportunity.case_type(@campaign.account, data['case_type_id'])
    return item(:lead_opportunity, 'ok', "Crea la oportunidad «#{type.name}» con lo que contestó.") if type

    item(:lead_opportunity, 'warning', 'No se creará la oportunidad: la cuenta no tiene un tipo de oportunidad de venta (Ajustes › Casos y etapas).')
  end
end
