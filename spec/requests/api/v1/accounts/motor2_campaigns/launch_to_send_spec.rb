# frozen_string_literal: true

require 'rails_helper'

# De punta a punta: crear la campaña como la pantalla, lanzarla, inscribir, MANDAR (Meta simulado), palomitas, el
# siguiente mensaje y la respuesta. Los seis tipos, por WhatsApp y correo, lanzando dentro y fuera de horario.
RSpec.describe 'Motor2 campaigns › De lanzar a enviar' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Admin') }
  let(:api) { "/api/v1/accounts/#{account.id}/motor2_campaigns" }
  let(:wa_inbox) do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    templates = %w[aviso recordatorio ultimo].map do |name|
      { 'name' => name, 'status' => 'APPROVED', 'category' => 'MARKETING', 'language' => 'es_MX',
        'components' => [{ 'type' => 'BODY', 'text' => "#{name}: hola {{1}}" }] }
    end
    channel.update_columns(message_templates: templates) # rubocop:disable Rails/SkipsModelValidations
    channel.inbox
  end
  let(:email_inbox) { create(:channel_email, account: account).inbox }
  let(:mexico) { Time.find_zone('America/Mexico_City') }
  let(:wednesday) { mexico.local(2027, 1, 13, 11, 0) }
  let(:contacts) do
    Array.new(2) do |i|
      create(:contact, account: account, name: "Cliente #{i}", email: "c#{i}@ejemplo.com", phone_number: "+52155123456#{10 + i}")
        .tap { |c| c.update!(label_list: ['vip']) }
    end
  end
  let!(:meta) do
    number = 0
    stub_request(:post, %r{graph\.facebook\.com/.*/messages}).to_return do
      { status: 200, body: { messages: [{ id: "wamid.#{number += 1}" }] }.to_json, headers: { 'Content-Type' => 'application/json' } }
    end
  end

  before do
    stub_request(:get, %r{graph\.facebook\.com/.*/message_templates})
      .to_return(status: 200, body: { data: [{ language: 'es_MX' }] }.to_json, headers: { 'Content-Type' => 'application/json' })
    create(:label, account: account, title: 'vip')
    contacts
    account.hooks.create!(app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' })
    allow(TrackingCampaigns::EmailDomainCheck).to receive(:call)
      .and_return({ domain: 'example.com', free: false, spf: true, dmarc: true, dkim: true })
  end

  def briefs(kind)
    event = kind == 'invite' && account.events.create!(name: 'Expo', starts_at: 20.days.from_now)
    extra = { 'invite' => { event_id: event && event.id, facts: { when: 'Viernes' } },
              'survey' => { survey_questions: ['¿Cómo te atendimos?'], survey_items: [{ text: '¿Cómo te atendimos?', type: 'scale10', low: 7 }] },
              'communicate' => { facts: { notice: 'El sábado no hay servicio' } } }[kind].to_h
    { kind: kind, offer_what: 'Mantenimiento', relay: 'person', relay_user_id: admin.id, content: 'Todo el detalle', rest_days: 0 }.merge(extra)
  end

  def body(kind, inbox, extra = {})
    brief = briefs(kind).merge(extra.delete(:brief) || {})
    { name: "Prueba #{kind}", inbox_id: inbox.id, email_subject: 'Hola {{contacto}}', brief: brief,
      touches: { attempts: 2, every_value: 2, every_unit: 'days', templates: %w[aviso recordatorio],
                 emails: [{ body: 'Hola {{contacto}}, primer correo' }, { body: 'Segundo correo' }] },
      audience: { source: { type: 'label', label: 'vip' },
                  filter_payload: [{ attribute_key: 'labels', filter_operator: 'equal_to', values: ['vip'], query_operator: nil }] } }.merge(extra)
  end

  def launch(payload)
    headers = admin.create_new_auth_token
    post api, params: payload, headers: headers, as: :json
    expect(response).to have_http_status(:ok), response.body
    camp = TrackingCampaign.find(response.parsed_body['id'])
    perform_enqueued_jobs(only: [ContactTrackings::BulkAssignJob, TrackingCampaigns::Motor2EnrollJob]) do
      post "#{api}/#{camp.id}/launch", headers: headers
    end
    expect(response).to have_http_status(:ok), response.body
    camp.reload
  end

  # Lo que hace el cron con los seguimientos vencidos, solo con los de esta campaña.
  def send_due(camp) = camp.contact_trackings.due_for_execution.ids.each { |id| ContactTrackingJob.perform_now(id) }

  # La palomita como la manda Meta: el webhook de estado del mensaje.
  def tick(tracking, status)
    id = tracking.tracking_deliveries.last.source_id
    params = { statuses: [{ id: id, status: status, recipient_id: '1', timestamp: Time.current.to_i.to_s }] }
    value = { object: 'whatsapp_business_account', entry: [{ changes: [{ value: params }] }] }.with_indifferent_access
    Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: wa_inbox, params: value).perform
  end

  def results(camp)
    get "#{api}/#{camp.id}/results", headers: admin.create_new_auth_token
    response.parsed_body
  end

  %w[offer invite reactivate survey communicate].each do |kind|
    it "#{kind} por WhatsApp: lanzada en horario, sale a todos con su plantilla" do
      travel_to(wednesday) do
        camp = launch(body(kind, wa_inbox))
        expect(camp.status).to eq('running')
        expect(camp.entries.group(:status).count).to eq('enrolled' => 2)
        travel 1.minute
        send_due(camp)
        expect(camp.contact_trackings.pluck(:last_error).compact).to eq([])
        expect(meta).to have_been_requested.twice
        expect(results(camp)['funnel']).to include('enrolled' => 2, 'sent' => 2)
      end
    end

    it "#{kind} por correo: lanzada en horario, sale a todos" do
      travel_to(wednesday) do
        camp = launch(body(kind, email_inbox))
        travel 1.minute
        send_due(camp)
        texts = camp.contact_trackings.map { |t| t.conversation&.messages&.outgoing&.where(private: false)&.last&.content.to_s }
        expect(texts).to all(include('primer correo'))
      end
    end
  end

  # Las bandejas nacen en UTC (nadie lo eligió): cuentan como hora de México.
  it 'lanzada un miércoles a las 5 de la tarde sale luego luego (antes se iba a las 3 de la mañana)' do
    travel_to(mexico.local(2027, 1, 13, 17, 0)) do
      camp = launch(body('communicate', wa_inbox))
      travel 1.minute
      send_due(camp)
      expect(meta).to have_been_requested.twice
    end
  end

  { 'de noche' => [[2027, 1, 13, 20, 30], [2027, 1, 14, 9, 0], 'jueves 14/01 a las 9:00'],
    'en sábado' => [[2027, 1, 16, 10, 20], [2027, 1, 18, 10, 20], 'lunes 18/01 a las 10:20'] }.each do |label, (launched, sale, text)|
    it "lanzada #{label}: la revisión y Resultados dicen cuándo sale, y sale a esa hora" do
      travel_to(mexico.local(*launched)) do
        camp = launch(body('communicate', wa_inbox))
        get "#{api}/#{camp.id}/check", headers: admin.create_new_auth_token
        window = response.parsed_body['items'].find { |i| i['key'] == 'window' }
        expect(window).to include('level' => 'warning', 'text' => a_string_including(text))
        expect(response.parsed_body['sends']).to eq(text)
        travel 1.minute
        send_due(camp)
        expect(meta).not_to have_been_requested
        expect(results(camp)['waiting']).to contain_exactly(include('reason' => 'hours', 'count' => 2))
        expect(camp.contact_trackings.pluck(:scheduled_for)).to all(be_within(2.minutes).of(mexico.local(*sale)))
      end
      travel_to(mexico.local(*sale) + 2.minutes) do
        send_due(TrackingCampaign.last)
        expect(meta).to have_been_requested.twice
      end
    end
  end

  it 'sin «Solo en horario de atención» sale en sábado' do
    travel_to(mexico.local(2027, 1, 16, 10, 20)) do
      camp = launch(body('communicate', wa_inbox, respect_working_hours: false))
      travel 1.minute
      send_due(camp)
      expect(meta).to have_been_requested.twice
    end
  end

  it 'Comunicar completo: palomitas de Meta, la repetición solo a quien no lo ha visto y Resultados' do # -- un recorrido
    travel_to(wednesday) do
      camp = launch(body('communicate', wa_inbox, brief: { repeats: [{ at: (wednesday + 1.day).utc.iso8601 }] },
                                                  touches: { attempts: 2, templates: ['aviso', ''] }))
      travel 1.minute
      send_due(camp)
      seen, unseen = camp.contact_trackings.order(:id).to_a
      tick(seen, 'delivered')
      tick(seen, 'read')
      tick(unseen, 'delivered')
      expect(results(camp)['kind']).to include('seen' => 1, 'arrived' => 1, 'on_way' => 0, 'send_failed' => 0)

      travel_to(wednesday + 1.day + 2.minutes)
      send_due(camp)
      expect(meta).to have_been_requested.times(3) # 2 del primero + 1 repetición, a quien no lo había visto
      expect(seen.reload).to have_attributes(status: 'completed', attempt_count: 1)
      expect(unseen.reload).to have_attributes(status: 'completed', attempt_count: 2)
      expect(unseen.tracking_deliveries.last.message.content).to start_with('aviso:') # la del primero
    end
  end

  %w[offer invite reactivate survey communicate].each do |kind|
    it "#{kind}: si contesta después del último mensaje, la campaña lo atiende" do
      travel_to(wednesday) do
        camp = launch(body(kind, wa_inbox, touches: { attempts: 1, templates: ['aviso'] }))
        travel 1.minute
        send_due(camp)
        trk = camp.contact_trackings.first
        expect(trk.status).to eq('completed')
        travel 10.minutes # en segundos parecería la respuesta automática de su WhatsApp
        message = create(:message, account: account, inbox: wa_inbox, conversation: trk.conversation, message_type: :incoming,
                                   content: '¿Cuánto cuesta?')
        expect(Motor2.tracking_for(message)).to eq(trk)

        result = Motor2::Runner::Result.new(reply: 'Con gusto te digo', after: [], labels: [], attachments: [])
        allow(Motor2::Runner).to receive(:new).and_return(instance_double(Motor2::Runner, call: result))
        allow(TrackingCampaigns::ProspectClassifier).to receive(:call) # clasifica con IA
        Motor2::Reply.new(trk, message).call
        expect(trk.conversation.messages.outgoing.last.content).to include('Con gusto te digo')
        expect(trk.reload.status).to eq('active')
      end
    end
  end

  it 'Recordar: el contrato por vencer entra y le sale a las 10 de la mañana' do
    travel_to(mexico.local(2027, 1, 13, 9, 0)) do
      account.contracts.create!(contact: contacts.first, contract_type: account.contract_types.create!(name: 'Pólizas'), title: 'Póliza',
                                price: 1800, starts_on: 1.year.ago.to_date, next_charge_on: 5.days.from_now.to_date, assignee: admin)
      headers = admin.create_new_auth_token
      post api, params: body('renew', wa_inbox, mode: 'continuous', brief: { offer_goal: 'done', renew_source: { offsets: [5, 1] } }),
                headers: headers, as: :json
      camp = TrackingCampaign.find(response.parsed_body['id'])
      perform_enqueued_jobs(only: [TrackingCampaigns::RenewEnrollJob]) { post "#{api}/#{camp.id}/launch", headers: headers }
      expect(response).to have_http_status(:ok), response.body
      travel_to(mexico.local(2027, 1, 13, 10, 2)) # los recordatorios salen a las 10, hora del negocio
      send_due(camp)
      expect(camp.entries.enrolled.count).to eq(1)
      expect(meta).to have_been_requested.once
    end
  end
end
