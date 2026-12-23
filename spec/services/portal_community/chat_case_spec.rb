require 'rails_helper'

# docs/centro_ayuda_casos_plan.md — caso en Tickets cuando el chat del portal no sirvió y ya no quedan intentos.
RSpec.describe PortalCommunity::ChatCase do
  let(:account) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:requester) { create(:user, account: account, name: 'Ana Solicitante') }
  let(:assignee) { create(:user, account: account) }
  let(:case_type) { CaseType.ensure_defaults_for(account).first }
  let(:retries) { 0 }
  let(:case_settings) do
    { enabled: true, case_type_id: case_type.id, mode: 'internal', requester_id: requester.id,
      assignee_id: assignee.id, priority: 'high' }
  end
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                    config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true, chat_retries: retries, case: case_settings } })
  end
  let(:chat) do
    portal.portal_chats.create!(visitor_key: 'u77', user_id: nil, author_name: 'Lucía Pérez', author_email: 'lucia@example.com')
  end

  def answer!(question: '¿Cómo cambio el horario de la campaña?', **attrs)
    chat.messages.create!(role: 'user', content: question)
    chat.messages.create!({ role: 'assistant', content: 'Ve a Campañas › Horario.', answered: true }.merge(attrs))
  end

  def service(message) = described_class.new(portal, message)

  it 'con 👎 definitivo y el motivo levanta un caso interno con lo que faltó, una sola vez por pregunta' do
    message = answer!(rating: 'down', reason: 'No dice dónde está el botón')

    ticket = service(message).schedule_or_raise!

    expect(ticket).to have_attributes(origin: 'internal', requester_id: requester.id, assignee_id: assignee.id,
                                      priority: 'high', case_type_id: case_type.id, contact_id: nil)
    expect(ticket.title).to include('¿Cómo cambio el horario de la campaña?')
    expect(ticket.description).to include('No dice dónde está el botón', 'Lucía Pérez', 'Ve a Campañas › Horario.')
    expect(message.reload.case_ticket_id).to eq(ticket.id)
    expect(service(message.reload).raise!).to be_nil
    expect(CaseTicket.count).to eq(1)
  end

  it 'sin motivo no lo levanta al momento: el job lo levanta después con «No lo escribió»' do
    message = answer!(rating: 'down')

    expect { service(message).schedule_or_raise! }.to have_enqueued_job(PortalCommunity::ChatCaseJob).with(message.id)
    expect(CaseTicket.count).to eq(0)

    PortalCommunity::ChatCaseJob.perform_now(message.id)
    expect(CaseTicket.last.description).to include('No lo escribió.')
  end

  describe 'cuando todavía quedan intentos' do
    let(:retries) { 1 }

    it 'no levanta nada con el primer 👎' do
      message = answer!(rating: 'down', reason: 'nada')
      expect(service(message).due?).to be(false)
    end

    it 'con «no encontré otra respuesta» sí toca, y el motivo puesto en el 👎 anterior lo levanta' do
      first = answer!(rating: 'down')
      no_other = chat.messages.create!(role: 'assistant', content: 'No encontré otra.', answered: false,
                                       retry_of: first, attempt: 1)
      expect(service(no_other).due?).to be(true)

      first.update!(reason: 'Faltó el paso 3')
      ticket = service(first.reload).raise!
      expect(ticket.description).to include('Faltó el paso 3')
      expect(first.reload.case_ticket_id).to eq(ticket.id)
    end
  end

  it 'un «si» suelto lleva en el título la pregunta anterior, y lo que se dijo antes' do
    answer!(question: 'me marca error los mensajes de whatsapp')
    ticket = service(answer!(question: 'si', answered: false)).raise!
    expect(ticket.title).to end_with('«me marca error los mensajes de whatsapp → si»')
    expect(ticket.description).to include('Lo que se dijo antes', '🤖 Ve a Campañas › Horario.')
  end

  it 'si después pidió a una persona, ese caso basta' do
    message = answer!(answered: false)
    other = service(answer!(question: 'otra duda distinta de campañas', answered: false)).raise!
    chat.messages.create!(role: 'assistant', content: 'Listo', answered: true, support: true, case_ticket: other)
    expect(service(message).due?).to be(false)
  end

  it 'cuando el chat de plano no supo, también toca (D2)' do
    expect(service(answer!(answered: false)).due?).to be(true)
  end

  it 'no toca si dijo que sí le sirvió o si el portal no lo pidió' do
    expect(service(answer!(rating: 'up')).due?).to be(false)

    portal.update!(config: portal.config.deep_merge('community' => { 'case' => { 'enabled' => false } }))
    expect(service(answer!(rating: 'down')).due?).to be(false)
  end

  it 'no pasa del tope de casos por visitante al día (D4)' do
    portal.update!(config: portal.config.deep_merge('community' => { 'limits' => { 'cases_per_visitor' => 1 } }))
    expect(service(answer!(rating: 'down', reason: 'uno')).raise!).to be_present
    expect(service(answer!(question: 'Otra pregunta', rating: 'down', reason: 'dos')).raise!).to be_nil
  end

  it 'con 👍 después, el caso se queda y se le agrega una nota (D6)' do
    message = answer!(rating: 'down', reason: 'faltó')
    ticket = service(message).raise!
    message.update!(rating: 'up', reason: nil)

    described_class.rated_up(message.reload)
    expect(ticket.reload.status).not_to eq('cancelled')
    expect(ticket.case_events.where(event_type: :internal_note).last.payload.to_s).to include('sí le sirvió')
  end

  describe 'con un portal de cliente y caso «del cliente»' do
    let(:portal) do
      create(:integrations_hook, account: account, app_id: 'openai', settings: { 'api_key' => 'sk-prueba' })
      create(:portal, account: account,
                      config: { allowed_locales: %w[es], default_locale: 'es',
                                community: { chat: true, chat_retries: 0, case: case_settings.merge(mode: 'customer') } })
    end

    it 'liga el caso al contacto de su correo (sin duplicarlo) con la prioridad y el agente elegidos' do
      contact = create(:contact, account: account, email: 'Lucia@Example.com')

      ticket = service(answer!(rating: 'down', reason: 'faltó')).raise!

      expect(ticket).to have_attributes(origin: 'web', contact_id: contact.id, priority: 'high', assignee_id: assignee.id,
                                        case_type_id: case_type.id)
      expect(account.contacts.count).to eq(1)
    end
  end
end
