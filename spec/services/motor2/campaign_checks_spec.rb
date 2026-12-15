# frozen_string_literal: true

require 'rails_helper'

# «Cómo platica» de las campañas: pidió una persona, no sabe algo, otro tema y el mensaje final. Las frases son de pruebas
# con IA real (2026-12-14).
RSpec.describe Motor2::CampaignChecks do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:brief) { { 'kind' => 'offer', 'offer_what' => 'Minisplit', 'not_found' => 'advisor', 'off_topic' => 'redirect', 'relay' => 'person' } }
  let(:check) { instance_double(Motor2::AnswerCheck, about_business?: true) }

  before { allow(Motor2::AnswerCheck).to receive(:new).and_return(check) }

  def config(data = brief)
    campaign = account.tracking_campaigns.new(engine: '2', name: 'P', brief: TrackingCampaigns::Motor2Brief.brief(data))
    seller = TrackingCampaigns::CampaignAgent.new(campaign, admin).draft({ 'settings' => { 'tone' => 'empresa' } })
    Motor2::Config.new(seller, answers: TrackingCampaigns::Motor2Brief.seller_answers(campaign))
  end

  def runner(said, data = brief)
    Motor2::Runner.new(config(data), state: Motor2::State.new({}), history: [{ role: 'user', content: said }]).tap do |r|
      r.instance_variable_set(:@last_customer, said)
    end
  end

  it 'guarda lo de cada tipo; una campaña de antes sigue sin la regla' do
    expect(TrackingCampaigns::Motor2Brief.brief(brief)).to include('not_found' => 'advisor', 'off_topic' => 'redirect')
    expect(TrackingCampaigns::Motor2Brief.brief(brief.merge('not_found' => 'handoff'))).not_to have_key('not_found')
    expect(TrackingCampaigns::Motor2Brief.brief(brief.merge('kind' => 'communicate'))['not_found']).to eq('handoff')
    expect(config(brief.except('not_found', 'off_topic')).function.prompt).not_to include('SI NO SABES')
    expect(config.function.prompt).to include('una persona del equipo', 'NO TIENE QUE VER')
  end

  it 'pide una persona: se pasa ya; preguntar por un acompañante no lo es' do
    asked = runner('Quiero hablar con una persona')
    expect(asked.send(:ensure_person, [], '¿Qué tema quieres tratar?')).to include('te atiende una persona')
    expect(asked.decision.first).to eq('handoff')

    guest = runner('¿Puedo ir con una persona?')
    expect(guest.send(:ensure_person, [], 'Sí, claro.')).to eq('Sí, claro.')
    expect(guest.decision).to be_nil
  end

  it 'no sabe: no pregunta si lo pasa, promete que se lo confirman y deja la nota una sola vez' do
    run = runner('¿Cuántos años de garantía da?')
    text = run.send(:ensure_unknown, [], 'No tengo ese dato exacto, pero si quieres te paso con alguien que te lo confirme. ¿Quieres?')
    expect(text).to eq('No tengo ese dato exacto. Una persona del equipo te lo confirma.')
    expect(run.send(:ensure_unknown, [], text)).to eq(text)
    expect(run.instance_variable_get(:@after).size).to eq(1)
    expect(run.decision).to be_nil
  end

  it 'la nota es privada y menciona a quien se pasan los de la campaña' do
    conversation = create(:conversation, account: account)
    tracking = create(:contact_tracking, account: account, contact: conversation.contact, conversation: conversation,
                                         inbox: conversation.inbox)
    run = Motor2::Runner.new(config(brief.merge('relay_user_id' => admin.id)), state: Motor2::State.new({}), conversation: conversation,
                                                                               tracking: tracking)
    run.send(:leave_note, '¿Cuántos años de garantía da?')
    note = conversation.messages.order(:id).last
    expect(note).to have_attributes(private: true, message_type: 'outgoing')
    expect(note.content).to include("mention://user/#{admin.id}/", '¿Cuántos años de garantía da?')
  end

  it 'con «solo lo dice» no promete ni deja nota' do
    run = runner('¿Cuántos años de garantía da?', brief.merge('not_found' => 'silent'))
    expect(run.send(:ensure_unknown, [], 'No tengo ese dato. ¿Quieres que te pase con alguien del equipo?')).to eq('No tengo ese dato.')
    expect(run.instance_variable_get(:@after)).to be_empty
  end

  it 'otro tema no deja nota ni, en Comunicar, se pasa' do
    allow(check).to receive(:about_business?).and_return(false)
    run = runner('¿Quién va a ganar el mundial?')
    run.send(:ensure_unknown, [], 'No tengo datos sobre el mundial.')
    expect(run.instance_variable_get(:@after)).to be_empty

    notice = runner('¿Quién va a ganar el mundial?', brief.merge('kind' => 'communicate'))
    expect(notice.send(:ensure_communicate, [], 'No tengo ese dato.')).to eq('No tengo ese dato.')
    expect(notice.decision).to be_nil
  end

  it 'la baja: con un «de qué» es solo de ese tipo, diga lo que diga el modelo' do
    all = ->(text, model = true) { ContactTrackings::OptOut.everything?(text, model) }
    ['Ya no me manden avisos, por favor', 'No me inviten a eventos', 'ya no quiero estos mensajes'].each { |t| expect(all.call(t)).to be(false) }
    ['No me manden nada, por favor', 'BAJA', 'ya no me escriban'].each { |t| expect(all.call(t, false)).to be(true) }
    expect(all.call('dejen de buscarme')).to be(true)
    expect(all.call('dejen de buscarme', false)).to be(false)
  end

  it 'el mensaje final sale al pasarlo a una persona, no cuando sigue otro agente' do
    function = config(brief.merge('handoff_message' => 'Te escribe {{asesor}}.')).function
    closing = Motor2::Functions::ProspectClosing
    talk = Motor2::Functions::CampaignTalk
    expect(closing.kind_for(function, %w[handoff x], booked: false, sent: false)).to eq('handoff')
    expect(talk.closing_decision(function, %w[relay x], nil)).to eq(%w[handoff x])

    to_agent = config(brief.merge('relay' => 'agent', 'handoff_message' => 'Hola')).function
    expect(talk.closing_decision(to_agent, %w[relay x], nil)).to eq(%w[relay x])
    expect(closing.kind_for(config.function, %w[handoff x], booked: false, sent: false)).to be_nil
  end

  it 'solo guarda del contacto lo que él escribió; no pisa su nombre con el del saludo' do
    data = lambda do |said, args|
      run = runner(said)
      skill = Motor2::Skills::Data.new(run)
      skill.prepare([{ role: 'assistant', content: 'Hola Mario' }, { role: 'user', content: said }])
      skill.send(:contact_data, args)
    end
    expect(data.call('¿cuándo regresan?', 'nombre' => 'Mario')).to eq({})
    expect(data.call('soy José Pérez', 'nombre' => 'Jose Perez')).to eq('nombre' => 'Jose Perez')
  end

  describe 'Comunicar: lo que sí sabe' do
    let(:brief) { { 'kind' => 'communicate', 'offer_what' => 'Aviso', 'facts' => { 'notice' => 'Guardia: 33 1234' }, 'not_found' => 'handoff' } }

    it 'si dice que no sabe y sí está, lo contesta en vez de pasarlo' do
      allow(check).to receive(:known?).and_return(true)
      run = runner('¿A quién le marco?')
      allow(run).to receive_messages(look_up: false, run: 'Marca al 33 1234.')
      expect(run.send(:ensure_communicate, [], 'No tengo ese dato.')).to eq('Marca al 33 1234.')
      expect(run.decision).to be_nil
    end

    it 'lo que no está confirmado no se afirma' do
      allow(check).to receive(:known?).and_return(false)
      allow(Motor2::EvidenceCheck).to receive(:new).and_return(instance_double(Motor2::EvidenceCheck, call: { 'veredicto' => 'NO_CONFIRMADA' }))
      run = runner('¿Abren el sábado?')
      allow(run).to receive(:look_up).and_return(false)
      expect(run.send(:ensure_known, [], 'Sí, abrimos el sábado.')).to eq('No tengo ese dato.')
    end

    it 'busca «¿dónde están?» como «dirección»' do
      expect(runner('¿Dónde están?').send(:search_words)).to include('dirección')
    end

    it 'una pregunta no es una baja; «dejen de molestar» y «no me interesa» sí' do
      expect(runner('¿Cuándo me entregan mi pedido?').refused?).to be(false)
      angry = runner('Ya dejen de molestar, son unos rateros')
      angry.send(:ensure_opt_out, [], 'Lamento que te sientas así')
      expect(angry.decision.first).to eq('unsubscribe')
      bored = runner('No me interesa esta información')
      bored.send(:ensure_opt_out, [], 'Entiendo,')
      expect(bored.decision.first).to eq('opt_out')
    end

    it 'no deja la frase cortada ni le dice «campaña»' do
      run = runner('ok')
      expect(run.send(:communicate_ending, 'Entiendo, ¿hay algo más en lo que te ayude?')).to eq('Entiendo.')
      expect(run.send(:communicate_ending,
                      'Solo puedo ayudarte con lo de la empresa y la campaña.')).to eq('Solo puedo ayudarte con lo de la empresa.')
    end

    it 'un «gracias» a la pregunta de la plantilla no es el dato que pidió la IA' do
      answering = lambda do |*said, customer|
        runner(customer).tap { |run| run.instance_variable_set(:@said_before, said) }.answering_us?
      end
      expect(answering.call('¿Pudiste ver lo que te mandamos?', 'Gracias 👍')).to be(false)
      expect(answering.call('¿Pudiste ver lo que te mandamos?', '¿Me das tu número de pedido?', 'Es el 4471')).to be(true)
      expect(answering.call('Hola', '¿Me das tu número de pedido?', 'gracias')).to be(false)
    end
  end
end
