require 'rails_helper'

# docs/soporte_eficiente_plan.md F2: cambiar de empresa escribiéndolo o con una liga, y cada caso solo con lo de su empresa.
# OpenAI simulado: cada respuesta del modelo sale de `replies`.
RSpec.describe PortalCommunity::CompanyOffer do
  around { |example| I18n.with_locale(:es) { example.run } }

  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:requester) { create(:user, account: kontrolya, email: 'offer-ana@example.com') }
  let(:portal) do
    settings = { enabled: true, case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, mode: 'internal',
                 requester_id: requester.id, priority: 'medium' }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true, chat_retries: 0, case: settings } })
  end
  let(:acme) { create(:account, name: 'Acme') }
  let(:beta) { create(:account, name: 'Beta del Norte') }
  let(:user) { create(:user, account: acme, role: :administrator, name: 'Pedro', email: 'offer-pedro@example.com') }
  let(:chat) { portal.portal_chats.create!(visitor_key: "u#{user.id}", user_id: user.id, support_account_id: acme.id) }
  let(:replies) { [] }
  let(:sent) { [] }
  let(:yes) { 'Cambiar a Beta del Norte' }

  before do
    create(:account_user, account: beta, user: user)
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |_service, _key, body| # rubocop:disable RSpec/AnyInstance
      sent << body.deep_dup
      { 'choices' => [{ 'message' => replies.shift }] } if replies.any?
    end
  end

  def says(content) = replies.push('role' => 'assistant', 'content' => content)

  def calls(name, args = {})
    replies.push('role' => 'assistant', 'content' => nil,
                 'tool_calls' => [{ 'id' => 'c1', 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }])
  end

  # Lo mismo que hace ChatsController#dali_reply.
  def ask(text)
    chat.reload
    history = chat.current_history
    asked = chat.save_question!(text, author_name: user.name)
    result = PortalCommunity::DaliAnswer.new(portal: portal, chat: chat, user: user).answer(text, history: history)
    asked.update!(support_account_id: chat.support_account_id)
    chat.save_answer!(content: result.content, answered: result.answered, support: result.support, choices: result.choices.to_a,
                      case_ticket: result.ticket)
  end

  def prompt = sent.last[:messages].first[:content]

  def tools = sent.last[:tools].map { |tool| tool[:function][:name] }

  it 'la liga de otra de sus empresas ofrece el cambio sin gastar modelo; con «sí» cambia y revisa esa conversación' do
    offer = ask("¿por qué no contestó? /app/accounts/#{beta.id}/conversations/12")
    expect(offer).to have_attributes(choices: [yes, 'No, seguir en Acme'], support_account_id: acme.id)
    expect(sent).to be_empty

    says('No contestó porque…')
    expect(ask('sí')).to have_attributes(content: 'No contestó porque…', support_account_id: beta.id)
    expect(prompt).to include('conversación #12 de esta empresa', 'el sistema YA lo hizo')
    expect(sent.last[:messages].last[:content]).to include('/conversations/12')
    expect(tools).not_to include('cambiar_empresa')
  end

  it '«¿y en Beta?»: ofrece el cambio y contesta lo que preguntó antes, sin pasar lo contestado de la otra' do
    says('En Acme tienes «Ventas».')
    ask('¿cuáles son mis canales?')
    calls('cambiar_empresa', empresa: 'beta')
    expect(ask('¿y en beta?').choices.first).to eq(yes)
    expect(prompt).to include('SOLO de «Acme»', '«Beta del Norte»')

    says('En Beta tienes 1.')
    ask(yes)
    expect(prompt).to include('lo último que preguntó fue: «¿cuáles son mis canales?»')
    expect(sent.last[:messages].to_json).not_to include('Ventas')
    expect(chat.reload.support_account_id).to eq(beta.id)
  end

  it 'con «no» se queda; otra cosa sigue con el modelo en la misma empresa' do
    ask("/app/accounts/#{beta.id}/conversations/12")
    expect(ask('no gracias').content).to include('seguimos en Acme')
    ask("/app/accounts/#{beta.id}/conversations/12")
    says('Claro.')
    ask('mejor dime mis campañas')
    expect(chat.reload.support_account_id).to eq(acme.id)
    expect(sent.size).to eq(1)
  end

  it 'si ya no pertenece a esa empresa, el botón viejo no cambia nada' do
    ask("/app/accounts/#{beta.id}/conversations/12")
    user.account_users.find_by(account: beta).destroy!
    says('No te entendí.')
    ask(yes)
    expect(chat.reload.support_account_id).to eq(acme.id)
    expect(tools).not_to include('cambiar_empresa')
  end

  it 'busca por nombre: parte del nombre, dos iguales con su número, o ninguna' do
    twin = create(:account, name: 'ACME')
    create(:account_user, account: twin, user: user)
    offer = described_class.new(portal: portal, chat: chat, user: user, members: PortalCommunity::CompanySwitch.members(user))
    expect(offer.find('norte').map(&:account_id)).to eq([beta.id])
    expect(offer.find('acme').map(&:account_id)).to contain_exactly(acme.id, twin.id)
    expect(offer.find("ACME (##{twin.id})").map(&:account_id)).to eq([twin.id])
    expect(offer.find('otra')).to eq([])
    expect(offer.find('')).to eq([])
  end

  describe 'los casos llevan solo lo de su empresa' do
    before do
      says('En Acme la campaña secreta no salió.')
      ask('¿por qué no salió la campaña secreta?')
      ask("no le llegó el mensaje /app/accounts/#{beta.id}/conversations/12")
      says('En Beta el canal está desconectado.')
      ask(yes)
    end

    it 'al pasar a una persona; en la otra empresa es otro caso' do
      calls('hablar_con_persona')
      ask('quiero hablar con alguien')
      ticket = ask('sí').case_ticket
      expect(ticket.description).to include('no le llegó el mensaje', 'canal está desconectado', 'Beta del Norte')
      expect(ticket.description).not_to include('secreta')
      expect(ticket.description).to include("community?tab=chats&chat=#{chat.id}")

      PortalCommunity::CompanySwitch.new(portal: portal, user: user).switch!(chat, acme.id)
      calls('hablar_con_persona')
      ask('quiero hablar con alguien de esto')
      other = ask('sí').case_ticket
      expect(other.id).not_to eq(ticket.id)
      expect(other.description).to include('secreta').and(satisfy { |text| text.exclude?('desconectado') })
    end

    it 'al calificar con 👎; el título dice lo que preguntó, no el botón' do
      answer = chat.messages.reload.last
      answer.rate!('down', 'sigue igual')
      ticket = PortalCommunity::ChatCase.new(portal, answer).schedule_or_raise!
      expect(ticket.title).to include('no le llegó el mensaje')
      expect(ticket.description).to include('Beta del Norte', 'sigue igual')
      expect(ticket.description).not_to include('secreta')
    end
  end
end
