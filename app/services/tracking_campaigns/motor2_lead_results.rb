# frozen_string_literal: true

# Resultados de una campaña Conseguir prospectos (2026-12-17): contactados → interesados → prospectos → con cita, y las
# oportunidades que creó. Lo incluye TrackingCampaigns::Motor2Results.
module TrackingCampaigns::Motor2LeadResults
  private

  def lead_campaign? = @campaign.brief.to_h['kind'] == TrackingCampaigns::LeadOptions::KIND

  # 2026-12-18: Ofrecer y Vender productos con «Crear la oportunidad» también cuentan sus oportunidades.
  def lead_opportunities? = lead_campaign? || @campaign.brief.to_h.dig('lead', 'opportunity') == true

  # Los tipos donde pasarlo a alguien o darle cita es lograrlo (Ofrecer, Vender productos, Conseguir prospectos y Reactivar).
  def handoff_counts? = TrackingCampaigns::CampaignKit::INTEREST_KINDS.include?(@campaign.brief.to_h['kind'].to_s)

  def lead_funnel
    return { leads: leads.count, opportunities: opportunities.count } if lead_campaign?

    lead_opportunities? ? { opportunities: opportunities.count } : {}
  end

  # Los que se entregaron (pasados a alguien o con cita) y sus oportunidades, con su monto por moneda.
  def lead_results
    return {} unless lead_opportunities?

    tickets = lead_tickets
    { leads: leads.count, opportunities: opportunities.count, opportunities_won: tickets.outcome_won.count,
      opportunities_value: money_of(tickets), opportunities_won_value: money_of(tickets.outcome_won) }
  end

  def lead_tickets
    CaseTicket.where(account_id: @campaign.account_id, id: opportunities.pluck(Arel.sql("motor2_state->>'opportunity_id'")))
  end

  def money_of(tickets)
    tickets.where.not(amount: nil).group(:currency).sum(:amount).map { |currency, amount| { currency: currency, amount: amount.to_f.round(2) } }
  end

  # Lo lograron: también los que se entregaron (pasados a alguien o con cita). 2026-12-18: antes solo en Conseguir
  # prospectos; en Ofrecer y Vender productos con meta «Lo paso a alguien» o «Cita» la cifra salía casi en cero.
  def with_leads(done) = handoff_counts? ? leads.or(done) : done

  def leads = @trackings.where(id: relayed.select(:id)).or(@trackings.where(id: appointment.select(:id)))

  def opportunities = @trackings.where("motor2_state ? 'opportunity_id'")
end
