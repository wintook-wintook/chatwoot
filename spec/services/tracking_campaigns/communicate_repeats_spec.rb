# frozen_string_literal: true

require 'rails_helper'

# Comunicar — las repeticiones programadas: el mismo mensaje en las fechas que puso la empresa, cada una con su
# plantilla; de entrada solo a quien no lo ha visto (palomitas azules, contestó o dio clic) o, si se elige, a todos.
RSpec.describe TrackingCampaigns::CommunicateRepeats do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:seller) { Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: true, settings: {} }, user: admin).save }
  let(:contact) { create(:contact, account: account, name: 'Mario', email: 'mario@ejemplo.com') }
  let(:zone) { Time.find_zone('America/Mexico_City') }
  let(:day) { 3.days.from_now.in_time_zone(zone).to_date }

  def at(date, hour) = "#{date.iso8601}T#{format('%02d', hour)}:00"

  def utc(date, hour) = zone.parse(at(date, hour)).utc.iso8601

  def campaign(brief = {})
    account.tracking_campaigns.create!(
      name: 'Corte', engine: '2', status: 'running', tracking_template: seller, inbox: inbox, user: admin, scheduled_for: 1.minute.ago,
      touches: { 'attempts' => 3, 'templates' => %w[aviso aviso_2 aviso_3] },
      brief: TrackingCampaigns::Motor2Brief.brief({ 'kind' => 'communicate', 'offer_what' => 'Corte de servicio',
                                                    'facts' => { 'notice' => 'El sábado no hay servicio' } }.merge(brief))
    )
  end

  it 'guarda hasta 4 fechas válidas, en orden, y solo en Comunicar' do
    rows = [{ 'at' => at(day + 2, 9) }, { 'at' => 'mañana' }, { 'at' => at(day, 9) }, { 'at' => at(day, 9) }]
    expect(campaign('repeats' => rows).brief['repeats']).to eq([{ 'at' => utc(day, 9) }, { 'at' => utc(day + 2, 9) }])
    expect(described_class.sanitize([{ 'at' => '2026-12-14T15:00:00.000Z' }])).to eq([{ 'at' => '2026-12-14T15:00:00Z' }])
    expect(TrackingCampaigns::Motor2Brief.brief('kind' => 'offer', 'repeats' => rows)).not_to have_key('repeats')
    expect(campaign('facts' => { 'notice' => 'x' * 1400, 'when' => 'no es de Comunicar' }).brief['facts'].keys).to eq(['notice'])
  end

  it 'al inscribir, cada contacto lleva sus fechas y la plantilla de cada repetición; las que ya pasaron no salen' do
    camp = campaign('repeats' => [{ 'at' => at(day, 9) }, { 'at' => at(day + 1, 9) }])
    TrackingCampaigns::Enroll.new(camp, contact, source: 'batch').call
    trk = camp.contact_trackings.find_by(contact: contact)
    expect(trk.max_attempts).to eq(3)
    expect(trk.whatsapp_templates).to eq([]) # correo: sin plantillas
    expect(trk.motor2_state['schedule'].map { |t| Time.zone.parse(t) }).to eq([zone.parse(at(day, 9)), zone.parse(at(day + 1, 9))])

    attrs = described_class.tracking_attributes(camp, zone.parse(at(day, 12)), { whatsapp_templates: %w[aviso aviso_2 aviso_3] })
    expect(attrs).to include(max_attempts: 2, whatsapp_templates: %w[aviso aviso_3]) # la del día ya pasó: queda la del siguiente
  end

  it 'contestar no detiene las repeticiones ni arranca el seguimiento corto' do
    camp = campaign('repeats' => [{ 'at' => at(day, 9) }])
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    trk = ContactTracking.create!(account: account, contact: contact, inbox: inbox, tracking_template: seller, tracking_campaign: camp,
                                  conversation: conversation, scheduled_for: 2.days.from_now, status: 'scheduled', max_attempts: 2,
                                  attempt_count: 1, objective: 'Comunicar', last_attempt_at: 1.hour.ago)
    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'Gracias')
    reply = Motor2::Reply.new(trk, message)
    allow(reply).to receive(:turn)
    expect(ContactTrackings::ProspectReply).not_to receive(:call)
    reply.call
    expect(trk.reload).to have_attributes(status: 'scheduled', max_attempts: 2)
    expect(Motor2::Config.for(trk).function.follow_up).to be_nil
  end

  it 'en WhatsApp cada repetición sale con su plantilla, aunque la ventana esté abierta' do
    wa = create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox
    camp = campaign('repeats' => [{ 'at' => at(day, 9) }])
    camp.update!(inbox: wa)
    conversation = create(:conversation, account: account, inbox: wa, contact: contact)
    create(:message, account: account, inbox: wa, conversation: conversation, message_type: :incoming, content: 'Hola')
    trk = ContactTracking.create!(account: account, contact: contact, inbox: wa, tracking_template: seller, tracking_campaign: camp,
                                  conversation: conversation, scheduled_for: 1.minute.from_now, status: 'scheduled', max_attempts: 2,
                                  attempt_count: 1, objective: 'Comunicar', whatsapp_templates: %w[aviso aviso])
    expect(ContactTrackingJob.new.send(:whatsapp_window_open?, trk)).to be(false)
  end

  it 'la revisión dice cuándo sale cada repetición: antes del primer mensaje o fuera de horario, avisa' do
    monday = zone.local(2027, 1, 11, 10, 0)
    travel_to(monday) do
      check = ->(at, start = monday) { described_class.check(campaign('repeats' => [{ 'at' => at }]).tap { |c| c.update!(scheduled_for: start) }) }
      expect(check['2027-01-13T09:00']).to eq(['ok', 'Se repite 1 vez(ces), solo a quien no lo haya visto: miércoles 13/01 a las 9:00.'])
      expect(check['2027-01-13T09:00', monday + 3.days].first).to eq('warning')
      expect(check['2027-01-17T09:00']).to eq(['warning', 'Repeticiones fuera de horario: la del domingo 17/01 a las 9:00 sale el lunes 18/01 a ' \
                                                          'las 9:00. Para que salgan a esa hora, quita «Solo en horario de atención».'])
      # el primero, lanzado en sábado, sale hasta el lunes: la del domingo ya no tiene caso
      expect(check['2027-01-17T09:00', zone.local(2027, 1, 16, 10, 0)].last).to include('no van a salir')
    end
  end

  describe 'el turno completo (solo la IA simulada)' do
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

    def sent(camp, attrs = {})
      ContactTracking.create!({ account: account, contact: contact, inbox: inbox, tracking_template: seller, tracking_campaign: camp,
                                conversation: conversation, scheduled_for: 2.days.from_now, status: 'scheduled', max_attempts: 2,
                                attempt_count: 1, objective: 'Comunicar', last_attempt_at: 1.hour.ago }.merge(attrs))
    end

    def says(text) = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text)

    def answer_with(decision)
      result = Motor2::Runner::Result.new(**Motor2::Runner::Result.members.index_with { nil },
                                          reply: 'Con gusto', decision: decision, after: [], labels: [], attachments: [])
      allow(Motor2::Runner).to receive(:new).and_return(instance_double(Motor2::Runner, call: result))
    end

    it 'sin repeticiones: después del único mensaje sigue contestando' do
      trk = sent(campaign, max_attempts: 1, attempt_count: 0)
      ContactTrackingJob.new.send(:after_send, trk, true)
      expect(trk.reload.status).to eq('completed')

      message = says('¿A qué hora abren?')
      expect(Motor2.tracking_for(message)).to eq(trk)
      answer_with(nil)
      Motor2::Reply.new(Motor2.tracking_for(message), message).call
      expect(conversation.messages.outgoing.last.content).to include('Con gusto')
    end

    it 'con repeticiones: quien contestó ya no recibe las que faltan, y la IA lo sigue atendiendo' do
      trk = sent(campaign('repeats' => [{ 'at' => at(day, 9) }]))
      answer_with(nil)
      Motor2::Reply.new(trk, says('¿A qué hora abren?')).call
      expect(trk.reload.status).to eq('scheduled')

      trk.update_columns(scheduled_for: 1.minute.ago) # rubocop:disable Rails/SkipsModelValidations -- llegó su fecha
      job = ContactTrackingJob.new
      expect(job).not_to receive(:send_attempt_with_files)
      job.perform(trk.id)
      expect(trk.reload).to have_attributes(status: 'completed', attempt_count: 1)
      expect(Motor2.tracking_for(says('¿Y el lunes?'))).to eq(trk)
    end
  end

  describe 'a quién le llegan y las palomitas (WhatsApp)' do
    let(:wa) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
    let(:now) { zone.local(2026, 12, 16, 11, 0) } # miércoles en horario

    def wa_campaign(brief = {}) = campaign({ 'repeats' => [{ 'at' => at(day, 9) }] }.merge(brief)).tap { |c| c.update!(inbox: wa) }

    def sent_with(camp, statuses, attrs = {})
      person = create(:contact, account: account)
      trk = ContactTracking.create!({ account: account, contact: person, inbox: wa, tracking_template: seller, tracking_campaign: camp,
                                      conversation: create(:conversation, account: account, inbox: wa, contact: person),
                                      scheduled_for: 1.day.from_now, status: 'scheduled', max_attempts: 2, attempt_count: 1,
                                      objective: 'Comunicar', last_attempt_at: 2.days.ago }.merge(attrs))
      Array(statuses).each do |s|
        TrackingDelivery.create!(account: account, contact_tracking: trk, tracking_campaign: camp, status: s, kind: 'template',
                                 attempt_number: 1, sent_at: 2.days.ago)
      end
      trk
    end

    def gate(trk) = TrackingCampaigns::SendGate.new(trk, now: now).call

    it 'solo a quien no lo ha visto: con palomitas azules ya no; entregado sin leer, sí' do
      camp = wa_campaign
      expect(gate(sent_with(camp, 'read'))).to include(action: :done)
      expect(gate(sent_with(camp, 'delivered'))).to be_nil
      expect(gate(sent_with(camp, 'read', attempt_count: 0))).to be_nil # el primer mensaje siempre sale
    end

    it 'a todos: también a quien ya lo vio' do
      camp = wa_campaign('repeat_to' => 'all')
      expect(camp.brief['repeat_to']).to eq('all')
      expect(gate(sent_with(camp, 'read'))).to be_nil
    end

    it 'Resultados pone a cada contacto en un solo grupo' do
      camp = wa_campaign
      seen = sent_with(camp, %w[read delivered]) # leyó el primero aunque el segundo siga gris
      answered = sent_with(camp, 'delivered')
      create(:message, account: account, inbox: wa, conversation: answered.conversation, message_type: :incoming, content: 'Gracias')
      arrived = sent_with(camp, 'delivered')
      on_way = sent_with(camp, 'sent')
      failed = sent_with(camp, 'failed', status: 'failed', last_error: 'Meta 131026: Message undeliverable')

      results = TrackingCampaigns::Motor2Results.new(camp)
      expect(results.call[:kind]).to include(seen: 2, arrived: 1, on_way: 1, send_failed: 1)
      ids = ->(group) { TrackingCampaigns::GroupContacts.new(camp, group).page[:contacts].pluck(:contact_id) }
      expect(ids['seen']).to contain_exactly(seen.contact_id, answered.contact_id)
      expect([ids['arrived'], ids['on_way'], ids['send_failed']]).to eq([[arrived.contact_id], [on_way.contact_id], [failed.contact_id]])
      expect(TrackingCampaigns::GroupContacts.new(camp, 'send_failed').page[:contacts].first[:error]).to include('undeliverable')
      expect(ids['in_progress']).to contain_exactly(arrived.contact_id, on_way.contact_id) # a los que aún les toca
    end
  end

  it 'en «Prueba real» las repeticiones no esperan su fecha' do
    camp = campaign('repeats' => [{ 'at' => at(day, 9) }])
    copy = camp.dup.tap { |c| c.update!(test_of: camp, touches: camp.touches.merge('test_every_minutes' => 3)) }
    TrackingCampaigns::Enroll.new(copy, contact, source: 'batch').call
    expect(copy.contact_trackings.last).to have_attributes(retry_interval_value: 3, retry_interval_unit: 'minutes')
    expect(copy.contact_trackings.last.motor2_state.to_h['schedule']).to be_blank
  end

  it 'el simulador enseña cada repetición en su fecha y solo lo que pasa en Comunicar' do
    sim = TrackingCampaigns::Motor2Simulation.new(campaign('repeats' => [{ 'at' => at(day, 9) }]), contact).call
    expect(Time.zone.parse(sim[:touches][1][:wait][:at])).to eq(zone.parse(at(day, 9)))
    expect(sim[:outcomes].pluck(:kind)).to eq(%w[handoff opt_out unsubscribe])
  end

  it 'por correo, la repetición sin texto propio es el mismo mensaje' do
    camp = campaign('repeats' => [{ 'at' => at(day, 9) }])
    camp.update!(touches: camp.touches.merge('emails' => [{ 'body' => 'Feliz Navidad' }, { 'body' => '' }]))
    expect(TrackingCampaigns::Motor2Brief.email_body(camp, 2)).to eq('Feliz Navidad')
  end
end
