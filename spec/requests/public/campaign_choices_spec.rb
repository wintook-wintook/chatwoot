# frozen_string_literal: true

require 'rails_helper'

# rubocop:disable RSpec/MultipleExpectations

# Campaña con IA — Generar citas por correo: los botones del correo (TrackingCampaigns::EmailChoices y
# Public::CampaignChoicesController). Abrir la liga solo cuenta el clic; lo que cambia algo es el POST de la página.
RSpec.describe 'Botones del correo de Generar citas' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Dueña') }
  let(:ana) { create(:user, account: account, name: 'Ana') }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:type) do
    AppointmentType.create!(account: account, name: 'Diagnóstico', minutes: 30, public: true)
                   .tap { |t| t.appointment_type_hosts.create!(user: ana) }
  end
  let(:seller) do
    Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: true,
                                           settings: { appointment_type_id: type.id } }, user: admin).save
  end
  let(:choices) { { 'book' => true, 'doubts' => true, 'no' => true } }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Citas diciembre', engine: '2', status: 'running', tracking_template: seller, inbox: inbox,
                                       user: admin, scheduled_for: 1.day.ago, touches: { 'attempts' => 3 },
                                       brief: { 'kind' => 'appointments', 'offer_goal' => 'appointment', 'offer_what' => 'Diagnóstico',
                                                'email_choices' => choices })
  end
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez', email: 'mario@ejemplo.com') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:tracking) do
    ContactTracking.create!(account: account, contact: contact, inbox: inbox, tracking_template: seller, tracking_campaign: campaign,
                            conversation: conversation, scheduled_for: 1.day.from_now, status: 'scheduled', max_attempts: 3,
                            attempt_count: 1, objective: 'Agendar cita')
  end
  let(:token) { TrackingCampaigns::EmailChoices.token(tracking) }

  before do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('FRONTEND_URL', anything).and_return('https://app.test')
  end

  describe 'el correo' do
    it 'lleva los tres botones al final (el de agendar solo con página de reservas)' do
      text = TrackingCampaigns::EmailChoices.append(campaign, tracking, 'Hola Mario')
      expect(text).to include("[Agendar mi cita](https://app.test/respuesta/agendar/#{token})",
                              "[Tengo dudas](https://app.test/respuesta/dudas/#{token})",
                              "[No me interesa](https://app.test/respuesta/no/#{token})")

      type.update!(public: false)
      expect(TrackingCampaigns::EmailChoices.append(campaign, tracking, 'Hola')).not_to include('/respuesta/agendar/')
    end

    it 'la campaña guarda los botones solo en Generar citas' do
      raw = { 'kind' => 'appointments', 'email_choices' => { 'book' => 'true', 'doubts' => false, 'no' => true,
                                                             'texts' => { 'book' => ' Quiero mi cita ' }, 'user_id' => '7' } }
      expect(TrackingCampaigns::Motor2Brief.brief(raw)['email_choices'])
        .to eq('book' => true, 'doubts' => false, 'no' => true, 'texts' => { 'book' => 'Quiero mi cita' }, 'user_id' => 7)
      expect(TrackingCampaigns::Motor2Brief.brief(raw.merge('kind' => 'offer'))).not_to have_key('email_choices')
    end

    it 'campañas de antes (sin botones) y otros tipos quedan igual' do
      campaign.update!(brief: campaign.brief.except('email_choices'))
      expect(TrackingCampaigns::EmailChoices.append(campaign, tracking, 'Hola')).to eq('Hola')
      campaign.update!(brief: campaign.brief.merge('kind' => 'offer', 'email_choices' => choices))
      expect(TrackingCampaigns::EmailChoices.append(campaign, tracking, 'Hola')).to eq('Hola')
    end

    it '«Tengo dudas» sale con borde y «No me interesa» discreto' do
      html = '<p><a href="https://app.test/respuesta/agendar/x">Agendar</a></p><p><a href="https://app.test/respuesta/dudas/x">Dudas</a></p>' \
             '<p><a href="https://app.test/respuesta/no/x">No</a></p>'
      out = TrackingCampaigns::EmailButtons.render(html)
      expect(out).to include('background-color: #369eff', 'border: 1px solid #369eff', 'color: #64748b')
    end

    it 'la revisión avisa si no hay página de reservas' do
      type.update!(public: false)
      item = TrackingCampaigns::Motor2Check.new(campaign).call.find { |i| i[:key] == :email_choices }
      expect(item).to include(level: 'warning')
      type.update!(public: true)
      item = TrackingCampaigns::Motor2Check.new(campaign.reload).call.find { |i| i[:key] == :email_choices }
      expect(item).to include(level: 'ok')
    end
  end

  describe 'Agendar mi cita' do
    before { travel_to(zone.parse('2026-12-14 08:00')) }

    it 'cuenta el clic, lleva a reservas con sus datos y al reservar queda la cita de la campaña' do
      get "/respuesta/agendar/#{token}"
      expect(response).to redirect_to("https://app.test#{type.public_path}?r=#{token}")
      expect(tracking.reload.motor2_state['email_choice']).to eq('book')
      expect(campaign.clicks.count).to eq(1)

      get type.public_path, params: { r: token }
      expect(response.body).to include('value="Mario Pérez"', 'value="mario@ejemplo.com"', %(name="r" value="#{token}"))

      post type.public_path, params: { r: token, starts_at: zone.parse('2026-12-14 11:00').iso8601, name: 'Otro', phone: '5512345678' }
      meeting = CaseMeeting.last
      expect(meeting.contact).to eq(contact)
      expect(contact.reload.phone_number).to eq('+525512345678')
      expect(tracking.reload).to have_attributes(status: 'objective_met')
      expect(tracking.outcome).to start_with('Cita ')
      expect(tracking.motor2_state['email_choice']).to eq('booked')
      expect(TrackingCampaigns::Motor2Results.new(campaign).call[:kind][:choice_book]).to eq(1)
      # 2026-12-18: si después escribe, la IA le contesta sabiendo que ya agendó (Motor2::AfterGoal)
      expect(tracking.motor2_state).to include('after_goal' => true)
      expect(tracking.motor2_state['after_goal_note']).to start_with('Ya agendó su cita:')
    end
  end

  describe 'Tengo dudas' do
    it 'abrir solo enseña la página; al mandar pasa a una persona y la campaña se detiene' do
      campaign.update!(brief: campaign.brief.merge('email_choices' => choices.merge('user_id' => ana.id)))
      get "/respuesta/dudas/#{token}"
      expect(response.body).to include('Quiero que me contacten')
      expect(tracking.reload.motor2_state['email_choice']).to be_nil
      expect(conversation.reload.assignee).to be_nil

      post "/respuesta/dudas/#{token}", params: { phone: '55 1234 5678', question: '¿Cuánto cuesta?' }
      expect(response.body).to include('alguien te contactará')
      expect(conversation.reload.assignee).to eq(ana)
      expect(conversation.additional_attributes['handoff_at']).to be_present
      expect(tracking.reload).to have_attributes(status: 'paused', outcome: 'handed_off')
      expect(contact.reload.phone_number).to eq('+525512345678')
      expect(conversation.messages.where(private: true).last.content).to include('¿Cuánto cuesta?', '+525512345678')
      # 2026-12-18: mientras lo contactan, la IA le contesta si escribe (Motor2::AfterGoal)
      expect(tracking.reload.motor2_state).to include('after_goal' => true, 'after_goal_note' => TrackingCampaigns::EmailChoiceAnswers::DOUBTS_NOTE)
    end
  end

  describe 'No me interesa' do
    it '«Por ahora no» solo deja esta campaña' do
      post "/respuesta/no/#{token}", params: { answer: 'not_now' }
      expect(tracking.reload).to have_attributes(status: 'cancelled', outcome: 'future_yes')
      expect(tracking.motor2_state['email_choice']).to eq('not_now')
      expect(contact.reload.opted_out_at).to be_nil
    end

    it '«No quiero recibir más correos» es la baja de todo' do
      post "/respuesta/no/#{token}", params: { answer: 'unsubscribe' }
      expect(contact.reload.opted_out_at).to be_present
      expect(tracking.reload.motor2_state['email_choice']).to eq('unsubscribe')
    end
  end

  describe '«Enviar prueba»' do
    it 'el correo de prueba lleva los botones de la pantalla y sus páginas no guardan nada' do
      text = TrackingCampaigns::EmailChoicesDemo.append(account, 'Hola', choices, type.id)
      demo = TrackingCampaigns::EmailChoicesDemo.token(account)
      expect(text).to include("[Agendar mi cita](https://app.test#{type.public_path})", "/respuesta/dudas/#{demo}", "/respuesta/no/#{demo}")

      get "/respuesta/dudas/#{demo}"
      expect(response.body).to include('Es una prueba', 'Quiero que me contacten')
      post "/respuesta/no/#{demo}", params: { answer: 'unsubscribe' }
      expect(response.body).to include('ya no te enviará más correos')
      expect(contact.reload.opted_out_at).to be_nil
      expect(TrackingCampaignClick.count).to eq(0)

      get "/respuesta/dudas/p#{account.id.to_s(36)}-000000000000"
      expect(response).to have_http_status(:not_found)
    end

    it 'TestEmail suma los botones solo si la pantalla los manda' do
      Current.account = account
      mail = TrackingCampaigns::TestEmail.new(admin, { to: 'yo@ejemplo.com', body: 'Hola', email_choices: choices, appointment_type_id: type.id })
      expect(mail.send(:body)).to include('Tengo dudas', type.public_path)
      expect(TrackingCampaigns::TestEmail.new(admin, { to: 'yo@ejemplo.com', body: 'Hola' }).send(:body)).to eq('Hola')
    ensure
      Current.reset
    end
  end

  it 'un token alterado no abre nada' do
    get "/respuesta/dudas/#{tracking.id.to_s(36)}-000000000000"
    expect(response).to have_http_status(:not_found)
  end
end
# rubocop:enable RSpec/MultipleExpectations
