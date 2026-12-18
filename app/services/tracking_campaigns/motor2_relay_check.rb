# frozen_string_literal: true

# Campaña con IA · «Pruébalo y lanza» (TrackingCampaigns::Motor2Check) — a quién se pasa: al interesado (Si le interesa)
# o al que pide una persona; al agente de la bandeja o a la persona o equipo elegidos.
module TrackingCampaigns::Motor2RelayCheck
  private

  def relay
    return nil if @brief['kind'] == 'survey'

    merged = answers.merge(TrackingCampaigns::Motor2Brief.relay_answers(@brief))
    person = merged['user_id'].present? || merged['team_id'].present?
    return relay_to_agent(person, merged) unless only_person? || merged['relay'] == 'person'
    return item(:relay, 'ok', "#{relay_when}, lo pasa a la persona o equipo que elegiste.") if person
    return item(:relay, 'warning', 'Si alguien pide hablar con una persona, no hay a quién pasarlo: elige una persona o un equipo.') if only_person?

    item(:relay, 'error', "No hay a quién pasar a los interesados: elige persona o equipo en #{relay_step}.")
  end

  # Solo se pasa al que pide una persona: Invitar, Comunicar y cuando lo hace por su cuenta (compra, paga).
  def only_person? = %w[invite communicate].include?(@brief['kind']) || %w[external done].include?(@brief['offer_goal'])

  def relay_when = only_person? ? 'Si pide hablar con una persona' : 'Si le interesa'

  # Con «lo paso a alguien» se elige en la pestaña propia; si no (cita, compra en línea, ya pagó), en «Cómo platica».
  def relay_step
    return '«Cómo platica»' unless @brief['offer_goal'] == 'relay'

    @brief['kind'] == 'renew' ? '«Cómo se paga»' : '«Cuando le interesa»'
  end

  # Al agente de la bandeja: si la bandeja no tiene agente que atienda, cae a la persona del vendedor.
  # Con cita, el interesado queda con quien atiende la cita (TrackingCampaigns::AfterBooking): aquí solo cuenta quien pide
  # una persona, y sin nadie es un aviso, no un error que impida lanzar (2026-12-15). Con cita y la persona elegida ya está
  # bien: ese aviso confundía, porque no había nada que corregir (2026-12-18).
  def relay_to_agent(person, merged)
    agent = @campaign.inbox && Motor2::InboxRouter.principal(@campaign.account_id, @campaign.inbox_id)
    return item(:relay, 'ok', "#{relay_when}, lo pasa a «#{agent.name}», el agente de la bandeja.") if agent
    return item(:relay, 'ok', "Si pide hablar con una persona, lo pasa a #{person_name(merged)}.") if person && @brief['offer_goal'] == 'appointment'
    return item(:relay, 'warning', "La bandeja no tiene agente que atienda: #{who_waits} pasan a la persona o equipo.") if person
    return item(:relay, 'warning', NOBODY_FOR_PERSON) if @brief['offer_goal'] == 'appointment'

    item(:relay, 'error', 'La bandeja no tiene agente que atienda y no hay persona o equipo: los interesados quedarían sin nadie.')
  end

  NOBODY_FOR_PERSON = 'La bandeja no tiene agente que atienda y no hay persona o equipo: si alguien pide hablar con una persona, ' \
                      'no habría a quién pasarlo. Elígelo en «Cómo platica».'

  def person_name(merged)
    user = merged['user_id'].present? && @campaign.account.users.find_by(id: merged['user_id'])
    team = !user && merged['team_id'].present? && @campaign.account.teams.find_by(id: merged['team_id'])
    return "«#{user.name}»" if user
    return "el equipo «#{team.name}»" if team

    'la persona o equipo que elegiste'
  end

  def who_waits = @brief['offer_goal'] == 'appointment' || only_person? ? 'los que piden una persona' : 'los interesados'
end
