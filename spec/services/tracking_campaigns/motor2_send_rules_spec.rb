# frozen_string_literal: true

require 'rails_helper'

# Campaña con Vendedor IA — las reglas de cada toque y de la respuesta (revisión 2026-11-23): horario y topes en
# TODOS los toques, un mensaje de campañas al día por contacto, baja y persona que interviene; contestar detiene los
# toques; la clasificación no cierra (decide el vendedor); un seguimiento viejo de la bandeja no bloquea la campaña.
RSpec.describe 'Motor2 campaign send rules' do # rubocop:disable RSpec/DescribeClass -- reglas de varias piezas
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:seller) do
    Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: true,
                                           settings: { 'relay' => 'person', 'user_id' => admin.id } }, user: admin).save
  end
  let(:contact) { create(:contact, account: account, name: 'Mario', email: 'mario@ejemplo.com') }
  let(:zone) { 'America/Mexico_City' }

  def campaign(attrs = {})
    account.tracking_campaigns.create!({ name: 'Promo', engine: '2', status: 'running', tracking_template: seller, inbox: inbox, user: admin,
                                         scheduled_for: 1.day.ago, touches: { 'attempts' => 3, 'every_value' => 1, 'every_unit' => 'days' },
                                         brief: { 'kind' => 'offer', 'offer_what' => 'Mantenimiento' } }.merge(attrs))
  end

  def tracking(camp, attrs = {})
    ContactTracking.create!({ account: account, contact: contact, inbox: inbox, tracking_template: seller, tracking_campaign: camp,
                              scheduled_for: 1.minute.from_now, status: 'scheduled', max_attempts: 3, attempt_count: 1, objective: 'Vender la promo',
                              retry_interval_value: 1, retry_interval_unit: 'days' }.merge(attrs))
  end

  def gate(trk, now) = TrackingCampaigns::SendGate.new(trk.reload, now: now).call

  before { inbox.update!(timezone: zone) }

  describe 'SendGate' do
    let(:friday_night) { Time.find_zone(zone).local(2026, 11, 27, 22, 0) }

    it 'de noche o en fin de semana espera al siguiente día hábil a las 9 (sin horario en la bandeja)' do
      decision = gate(tracking(campaign), friday_night)
      expect(decision).to include(action: :wait, reason: 'hours')
      expect(decision[:at]).to eq(Time.find_zone(zone).local(2026, 11, 30, 9, 0))
    end

    it 'un mensaje de campañas al día por contacto' do
      other = campaign(name: 'Otra')
      tracking(other, status: 'completed', last_attempt_at: Time.find_zone(zone).local(2026, 11, 26, 10, 0))
      decision = gate(tracking(campaign), Time.find_zone(zone).local(2026, 11, 26, 15, 0))
      expect(decision).to include(action: :wait, reason: 'frequency')
      expect(decision[:at]).to eq(Time.find_zone(zone).local(2026, 11, 27, 10, 0))
    end

    it 'los que esperan por la regla de 24 h salen en pantalla y «Mandar ya» la salta una vez' do
      now = Time.find_zone(zone).local(2026, 11, 26, 15, 0)
      tracking(campaign(name: 'Otra'), status: 'completed', last_attempt_at: now - 5.hours)
      camp = campaign
      trk = tracking(camp)
      TrackingCampaigns::SendGate.hold!(trk, gate(trk, now))
      waits = TrackingCampaigns::SendWaits.new(camp, now: now)
      expect(waits.summary.sole).to include(reason: 'frequency', count: 1)
      expect(Time.zone.parse(waits.summary.sole[:until])).to eq(now + 19.hours)

      expect(waits.send_now!).to eq(1)
      expect(trk.reload.motor2_state).to include('skip_frequency' => true)
      expect(trk.motor2_state).not_to have_key('send_wait')
      expect(gate(trk, now)).to be_nil

      ContactTrackingJob.new.send(:record_touch, trk, true)
      expect(trk.reload.motor2_state.keys).not_to include('skip_frequency', 'send_wait', 'send_wait_until')
    end

    it 'el tope del día cuenta todos los toques' do
      camp = campaign(daily_cap: 1)
      now = Time.find_zone(zone).local(2026, 11, 26, 11, 0)
      other = create(:contact, account: account, email: 'otro@ejemplo.com')
      ContactTracking.create!(account: account, contact: other, inbox: inbox, tracking_template: seller, tracking_campaign: camp,
                              scheduled_for: 1.minute.from_now, status: 'scheduled', max_attempts: 3, attempt_count: 2,
                              last_attempt_at: now - 1.hour, retry_interval_value: 1, retry_interval_unit: 'days', objective: 'Vender la promo')
      expect(gate(tracking(camp), now)).to include(action: :wait, reason: 'daily_cap')
    end

    it 'baja, fin de la campaña y persona que ya lo atiende' do
      camp = campaign
      trk = tracking(camp)
      now = Time.find_zone(zone).local(2026, 11, 26, 11, 0)
      camp.update_columns(scheduled_for: now - 1.day) # rubocop:disable Rails/SkipsModelValidations -- que empezó antes de «now»
      expect(gate(trk, now)).to be_nil

      camp.update!(ends_at: now - 1.hour)
      expect(gate(trk, now)).to include(action: :cancel, reason: 'campaign_ended')
      camp.update!(ends_at: nil)

      contact.update!(opted_out_at: Time.current)
      expect(gate(trk, now)).to include(action: :cancel, reason: 'opted_out')
    end

    it 'en «Prueba real» no espera horario ni topes' do
      test_copy = campaign(test_of: campaign(name: 'Real'))
      expect(gate(tracking(test_copy), friday_night)).to be_nil
    end

    it 'hold! reprograma sin contar el intento' do
      trk = tracking(campaign)
      at = 1.day.from_now
      TrackingCampaigns::SendGate.hold!(trk, { action: :wait, at: at, reason: 'hours' }, previous_attempt_at: nil)
      expect(trk.reload).to have_attributes(status: 'scheduled', attempt_count: 1, last_attempt_at: nil)
      expect(trk.scheduled_for).to be_within(1.second).of(at)
      expect(trk.motor2_state['send_wait']).to eq('hours')
    end
  end

  describe 'al contestar' do
    it 'la clasificación anota la etapa pero no cierra el seguimiento de una campaña 2.0' do
      trk = tracking(campaign)
      message = Message.new(account: account, content: 'no gracias')
      classifier = TrackingCampaigns::ProspectClassifier.new(trk, message)
      classifier.send(:apply, 'not_interested')
      expect(trk.reload).to have_attributes(status: 'scheduled', prospect_exit: nil, prospect_stage: 'replied')
    end
  end

  describe '«más adelante»' do
    it 'un solo toque más en esos días, a hora hábil, con la plantilla del último toque si ese no tiene' do
      camp = campaign
      trk = tracking(camp, status: 'active', attempt_count: 1, max_attempts: 1, whatsapp_templates: ['promo_1'])
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
      trk.update!(conversation: conversation)
      function = Motor2::Config.for(trk).function
      Motor2::Functions::CampaignSellerOutcomes.new(trk, conversation, function).apply('later', '10|De vacaciones')
      trk.reload
      expect(trk).to have_attributes(status: 'scheduled', max_attempts: 2, outcome: 'later', whatsapp_templates: %w[promo_1 promo_1])
      expect(trk.scheduled_for).to be > 9.days.from_now
    end
  end

  describe 'WhatsApp: apertura y «Mensaje 2»' do
    let(:wa) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }

    def wa_campaign(brief = {}, touches = {})
      base = { 'kind' => 'offer', 'offer_what' => 'Mantenimiento gratis', 'content' => 'Hola {{contacto}}: todo sobre {{oferta}}' }
      campaign(inbox: wa, brief: base.merge(brief),
               touches: { 'attempts' => 1, 'templates' => ['sample_shipping_confirmation'] }.merge(touches))
    end

    it 'las variables de la plantilla salen de lo que eligió la campaña' do
      camp = wa_campaign({}, 'template_vars' => { 'sample_shipping_confirmation' => { '1' => { 'source' => 'offer_what' } } })
      trk = ContactTracking.new(account: account, contact: contact, inbox: wa, tracking_template: seller, tracking_campaign: camp)
      result = Whatsapp::TemplateParamsProcessor.new(trk, 'sample_shipping_confirmation').process
      expect(result[:parameters].pluck(:text)).to eq(['Mantenimiento gratis'])
    end

    it 'la apertura sale SIEMPRE con su plantilla, aunque el contacto haya escrito en las últimas 24 h' do
      camp = wa_campaign('opener' => 'Texto viejo que ya no se usa')
      conversation = create(:conversation, account: account, inbox: wa, contact: contact)
      create(:message, account: account, inbox: wa, conversation: conversation, message_type: :incoming, content: 'Hola')
      trk = ContactTracking.create!(account: account, contact: contact, inbox: wa, tracking_template: seller, tracking_campaign: camp,
                                    conversation: conversation, scheduled_for: 1.minute.from_now, status: 'scheduled',
                                    max_attempts: 2, attempt_count: 0, objective: 'Vender la promo',
                                    whatsapp_templates: %w[sample_shipping_confirmation sample_shipping_confirmation])
      job = ContactTrackingJob.new
      expect(Motor2::CampaignTouch.text(trk)).to be_nil
      expect(job.send(:whatsapp_window_open?, trk)).to be(false) # la apertura: plantilla

      trk.update_columns(attempt_count: 1) # rubocop:disable Rails/SkipsModelValidations
      expect(job.send(:whatsapp_window_open?, trk.reload)).to be(true) # el toque sí aprovecha la ventana
    end

    it 'con la ventana abierta, cada toque sale con su texto escrito; vacío lo escribe la IA' do
      camp = wa_campaign('touch_texts' => ['', '{{contacto}}, ¿pudiste ver lo de {{oferta}}?'])
      expect(camp.brief['touch_texts']).to eq(['', '{{contacto}}, ¿pudiste ver lo de {{oferta}}?'])
      trk = ContactTracking.new(account: account, contact: contact, inbox: wa, tracking_template: seller, tracking_campaign: camp,
                                attempt_count: 1)
      expect(Motor2::CampaignTouch.text(trk)).to be_nil # toque 1 vacío
      trk.attempt_count = 2
      expect(Motor2::CampaignTouch.text(trk)).to eq('Mario, ¿pudiste ver lo de Mantenimiento gratis?')
    end

    it 'enviar_informacion manda la información tal cual después del turno; le_interesa sale hasta que ya la tiene' do # -- un recorrido
      camp = wa_campaign
      trk = tracking(camp)
      conversation = create(:conversation, account: account, inbox: wa, contact: contact)
      config = Motor2::Config.for(trk)
      after = []
      turn = instance_double(Motor2::Runner, config: config, state: Motor2::State.new, trace: Motor2::Trace.new, test?: false,
                                             tracking: trk, conversation: conversation, silence!: true, last_customer: 'Sí, cuéntame',
                                             attempt?: false, decision: nil)
      allow(turn).to receive(:after_send) { |&block| after << block }
      allow(turn).to receive(:attach)
      skill = Motor2::Skills::Campaign.new(turn)
      names = skill.tools.map { |t| t.dig(:function, :name) }
      expect(names).to include('enviar_informacion')
      expect(names).not_to include('le_interesa')

      skill.call('enviar_informacion', {})
      expect(turn.state['content_sent']).to be(true)
      expect(Motor2::Delivery).to receive(:send_reply).with(trk, conversation, 'Hola Mario: todo sobre Mantenimiento gratis')
      after.each(&:call)
      expect(skill.tools.map { |t| t.dig(:function, :name) }).not_to include('enviar_informacion', 'le_interesa') # ni en el mismo turno
      later = described_class_skill_next_turn(turn, config).tools
      expect(later.find { |t| t.dig(:function, :name) == 'le_interesa' }.dig(:function, :description)).to include('YA lo quiere')
      expect(later.map { |t| t.dig(:function, :name) }).to include('reenviar_informacion')
    end

    it 'Invitar: la liga de registro sale al final de la información aunque no esté en el texto' do
      links = [{ 'name' => 'Registro', 'url' => 'https://ejemplo.com/registro', 'use' => 'package' },
               { 'name' => 'Temario', 'url' => 'https://ejemplo.com/temario', 'use' => 'request' }]
      trk = tracking(wa_campaign('kind' => 'invite', 'offer_goal' => 'external', 'goal_keyword' => 'REGISTRADO', 'links' => links))
      conversation = create(:conversation, account: account, inbox: wa, contact: contact)
      after = []
      turn = instance_double(Motor2::Runner, config: Motor2::Config.for(trk), state: Motor2::State.new, trace: Motor2::Trace.new, test?: false,
                                             tracking: trk, conversation: conversation, silence!: true, last_customer: 'Sí',
                                             attempt?: false, decision: nil)
      allow(turn).to receive(:after_send) { |&block| after << block }
      allow(turn).to receive(:attach)
      Motor2::Skills::Campaign.new(turn).call('enviar_informacion', {})
      expect(Motor2::Delivery).to receive(:send_reply)
        .with(trk, conversation, "Hola Mario: todo sobre Mantenimiento gratis\n\nRegistro: https://ejemplo.com/registro")
      after.each(&:call)
    end

    it 'Ofrecer: la liga de compra también sale sola al final, y no se repite si ya está en el texto' do
      links = [{ 'name' => 'Comprar', 'url' => 'https://ejemplo.com/compra', 'use' => 'package' }]
      skill = Motor2::Skills::Campaign.new(instance_double(Motor2::Runner, config: Motor2::Config.for(tracking(wa_campaign('links' => links))),
                                                                           state: Motor2::State.new))
      expect(skill.send(:with_package_links, 'Todo sobre la promo')).to eq("Todo sobre la promo\n\nComprar: https://ejemplo.com/compra")
      expect(skill.send(:with_package_links, 'Compra aquí https://ejemplo.com/compra')).to eq('Compra aquí https://ejemplo.com/compra')
    end

    it 'la revisión avisa si un toque repite la plantilla de la apertura' do
      wa.channel.update_columns(message_templates: [{ 'name' => 'promo', 'status' => 'APPROVED', 'components' => [] }]) # rubocop:disable Rails/SkipsModelValidations
      camp = wa_campaign({}, 'attempts' => 2, 'templates' => %w[promo promo])
      items = TrackingCampaigns::Motor2Check.new(camp).call.index_by { |i| i[:key] }
      expect(items[:touch_1]).to include(level: 'ok', text: 'Primer mensaje: plantilla «promo».')
      expect(items[:touch_2]).to include(level: 'warning', text: 'Recordatorio 1: usa la misma plantilla que «Primer mensaje»; le llegaría lo mismo.')
    end

    it 'cada toque que escribe la IA es persuasivo según su número' do
      expect(Motor2::CampaignPersuasion.note(2, 4)).to include('UN beneficio concreto')
      expect(Motor2::CampaignPersuasion.note(3, 4)).to include('Otro ángulo')
      expect(Motor2::CampaignPersuasion.note(4, 4)).to include('ÚLTIMO', 'nunca inventes urgencia')
      expect(Motor2::CampaignPersuasion.note(3, 4, clicked: true)).to include('Ya dio clic')
      # según el tipo: Recordar habla de lo que le vence; Encuesta, de que es un minuto; Reactivar, de lo que compró
      expect(Motor2::CampaignPersuasion.note(2, 3, kind: 'renew')).to include('qué le vence y la fecha')
      expect(Motor2::CampaignPersuasion.note(3, 3, kind: 'survey')).to include('agradécele')
      expect(Motor2::CampaignPersuasion.first('reactivate')).to include('cliente de antes')
    end

    it 'la revisión avisa variables sin origen y un «Mensaje 2» vacío' do
      camp = wa_campaign('content' => '')
      items = TrackingCampaigns::Motor2Check.new(camp).call
      expect(items.find { |i| i[:key] == :vars_1 }[:level]).to eq('warning')
      expect(items.find { |i| i[:key] == :content }[:level]).to eq('warning')
    end
  end

  # El turno siguiente (la información ya se mandó).
  def described_class_skill_next_turn(turn, config)
    following = instance_double(Motor2::Runner, config: config, state: turn.state, trace: Motor2::Trace.new, test?: false,
                                                tracking: turn.tracking, conversation: turn.conversation, last_customer: '¿y cómo le hago?',
                                                attempt?: false)
    Motor2::Skills::Campaign.new(following)
  end

  describe 'inscribir' do
    it 'un seguimiento «solo contesta» viejo de la bandeja ya no deja fuera al contacto' do
      old = ContactTracking.create!(account: account, contact: contact, inbox: inbox, tracking_template: seller, status: 'active',
                                    scheduled_for: 10.years.from_now, max_attempts: 1, attempt_count: 0, objective: 'Atender la bandeja')
      old.update_columns(updated_at: 10.days.ago) # rubocop:disable Rails/SkipsModelValidations
      entry = TrackingCampaigns::Enroll.new(campaign(scheduled_for: Time.current), contact, source: 'batch', agent: admin).call
      expect(entry.status).to eq('enrolled')
      expect(old.reload.status).to eq('completed')
    end
  end

  describe 'la revisión antes de lanzar' do
    it 'sin OpenAI, cita sin calendarios y relevo sin nadie son rojos' do
      camp = campaign(status: 'saved', brief: { 'kind' => 'offer', 'offer_what' => 'X', 'offer_goal' => 'appointment', 'relay' => 'person' })
      errors = TrackingCampaigns::Motor2Check.new(camp).call.select { |i| i[:level] == 'error' }.pluck(:key)
      expect(errors).to include(:ai, :appointment, :relay)
    end
  end

  describe 'resultados' do
    it 'no contestó solo cuando ya no le quedan toques; por toque' do
      camp = campaign
      tracking(camp, status: 'scheduled', last_attempt_at: 1.hour.ago, motor2_state: { 'touches_sent' => 1 })
      other = create(:contact, account: account, email: 'b@ejemplo.com')
      ContactTracking.create!(account: account, contact: other, inbox: inbox, tracking_template: seller, tracking_campaign: camp,
                              scheduled_for: 1.minute.from_now, status: 'completed', max_attempts: 3, attempt_count: 3,
                              last_attempt_at: 1.hour.ago, motor2_state: { 'touches_sent' => 3 }, objective: 'Vender la promo')
      data = TrackingCampaigns::Motor2Results.new(camp).call
      expect(data[:exits]).to include(no_reply: 1, in_progress: 1)
      expect(data[:touches].pluck(:sent)).to eq([2, 1, 1])
    end

    it 'Ofrecer: le interesó, relevo y lo hizo, cada uno con su lista' do
      camp = campaign
      tracking(camp, status: 'completed', outcome: 'relayed: a Ana', interested_at: 1.hour.ago)
      data = TrackingCampaigns::Motor2Results.new(camp).call
      # 2026-12-18: pasado a alguien cuenta como logrado (antes solo en Conseguir prospectos).
      expect(data[:kind]).to include(what: 'Mantenimiento', interested: 1, relayed: 1, achieved: 1)
    end

    it 'Recordar: pagaron, sin pagar y lo que falta por cobrar' do
      camp = campaign(brief: { 'kind' => 'renew' })
      type = account.contract_types.create!(name: 'Pólizas')
      contract = account.contracts.create!(contact: contact, contract_type: type, title: 'Póliza', quantity: 2, price: 500,
                                           starts_on: 1.year.ago.to_date)
      tracking(camp, status: 'scheduled', contract: contract)
      other = create(:contact, account: account, email: 'c@ejemplo.com')
      ContactTracking.create!(account: account, contact: other, inbox: inbox, tracking_template: seller, tracking_campaign: camp,
                              scheduled_for: 1.minute.from_now, status: 'completed', outcome: 'Logrado: pagó', objective: 'Cobrar')
      results = TrackingCampaigns::Motor2Results.new(camp)
      expect(results.call[:kind]).to include(paid: 1, unpaid: 1, to_collect: 1000.0)
      expect(TrackingCampaigns::GroupContacts.new(camp, 'unpaid').page[:contacts].pluck(:contact_id)).to eq([contact.id])
    end
  end
end
