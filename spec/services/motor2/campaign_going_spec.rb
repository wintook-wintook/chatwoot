# frozen_string_literal: true

require 'rails_helper'

# Invitar: quién dijo que sí va, quién que esta vez no, y lo que pasa después de confirmar. Frases de pruebas con IA
# real (2026-12-14).
RSpec.describe Motor2::CampaignGoing do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:event) { account.events.create!(name: 'Expo', starts_at: Time.utc(2027, 1, 15, 16), location: 'Salón 3') }
  let(:brief) { { 'kind' => 'invite', 'offer_goal' => 'confirm', 'event_id' => event.id, 'not_found' => 'advisor' } }

  def runner(said, state: {}, before: [])
    campaign = account.tracking_campaigns.new(engine: '2', name: 'P', event: event, brief: TrackingCampaigns::Motor2Brief.brief(brief))
    seller = TrackingCampaigns::CampaignAgent.new(campaign, admin).draft({ 'settings' => { 'tone' => 'empresa' } })
    config = Motor2::Config.new(seller, answers: TrackingCampaigns::Motor2Brief.seller_answers(campaign))
    Motor2::Runner.new(config, state: Motor2::State.new(state), history: [{ role: 'user', content: said }]).tap do |r|
      r.instance_variable_set(:@last_customer, said)
      r.instance_variable_set(:@said_before, before)
    end
  end

  it 'distingue «sí voy» de «me interesa» y de una pregunta' do
    ['sí voy', 'va, ahí estaré', 'cuenta conmigo', 'iré con mi socio', 'sí voy, ¿dónde es?'].each { |t| expect(runner(t)).to be_going, t }
    ['Me interesa', 'creo que sí puedo', '¿puedo ir?', 'no voy', 'voy a checar'].each { |t| expect(runner(t)).not_to be_going, t }
    expect(runner('sí, claro', before: ['¿Confirmas tu lugar?'])).to be_going
    expect(runner('sí', before: ['¿Te cuento de qué se trata?'])).not_to be_going
  end

  it 'a «me interesa» siempre le pide que confirme; a quien ya confirmó, no' do
    expect(runner('Me interesa').send(:communicate_ending, 'Es en el Salón 3.')).to eq('Es en el Salón 3. ¿Confirmas tu lugar?')
    done = runner('¿hay estacionamiento?', state: { 'achieved' => true })
    expect(done.send(:communicate_ending, 'Sí, en el sótano. ¿Quieres que te mande la liga?')).to eq('Sí, en el sótano.')
  end

  it '«al final no voy a poder ir» es esta vez no, no una baja' do
    run = runner('al final no voy a poder ir', state: { 'achieved' => true })
    run.send(:ensure_not_now, [], 'Lo lamento.')
    expect(run.decision.first).to eq('not_now')
    expect(runner('¿puedo confirmar después?')).not_to be_soft_no
  end

  it 'dice la hora del negocio aunque la bandeja esté en UTC' do
    expect(runner('hola').instance_variable_get(:@config).zone.name).to eq('America/Mexico_City')
  end

  it 'apunta su lugar; en la Prueba real no, y a quien ya asistió no lo mueve' do
    contact = create(:contact, account: account)
    Motor2::EventSeat.call(event, contact, :confirmed, campaign: TrackingCampaign.new(test_of_id: 1))
    expect(event.attendees.count).to eq(0)

    Motor2::EventSeat.call(event, contact, :confirmed)
    expect(event.attendees.first).to be_confirmed
    event.attendees.first.update!(status: :attended)
    Motor2::EventSeat.call(event, contact, :cancelled)
    expect(event.attendees.first).to be_attended
  end
end
