require 'rails_helper'

# docs/dali_soporte_canales_plan.md C2: del mensaje que entra a la respuesta que sale, con OpenAI simulado.
RSpec.describe DaliChannels::Turn do
  include ActiveJob::TestHelper

  let(:dali) { create(:account) }
  let!(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: dali,
                    config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true } })
  end
  let(:member) { create(:user, account: dali, name: 'Equipo') }
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, role: :administrator, name: 'Ana') }
  let(:inbox) { create(:inbox, account: dali, channel: create(:channel_telegram, account: dali)) }
  let(:contact_inbox) { person('111') }
  let(:conversation) { talk(contact_inbox) }
  let(:sent) { [] } # lo que se le mandó al modelo

  before do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot', message_id: 1 } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
    member
    SupportChannelInbox.create!(inbox: inbox, active: true)
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |_service, _key, body| # rubocop:disable RSpec/AnyInstance
      sent << body.deep_dup
      model_says(sent.size)
    end
    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return( # rubocop:disable RSpec/AnyInstance
      PortalCommunity::ChatAnswer::Result.new(content: 'Así: [Correo](/hc/ayuda-dali/articles/correo)', article_ids: [], answered: true)
    )
  end

  # Con letra: con cifras, Dali comprueba antes de contestar (PortalCommunity::DaliGrounding).
  def model_says(turn) = { 'choices' => [{ 'message' => { 'role' => 'assistant', 'content' => "Respuesta #{%w[A B C D E].fetch(turn - 1, 'Z')}" } }] }

  def person(source_id, name: 'Contacto')
    create(:contact_inbox, contact: create(:contact, account: dali, name: name), inbox: inbox, source_id: source_id)
  end

  def talk(who) = create(:conversation, account: dali, inbox: who.inbox, contact: who.contact, contact_inbox: who)

  def writes(text, where = conversation)
    create(:message, account: dali, inbox: where.inbox, conversation: where, message_type: :incoming, content: text, sender: where.contact)
  end

  def turn(message) = described_class.new(message).call
  def said(where = conversation) = where.messages.reload.outgoing.where(private: false).order(:id).pluck(:content)
  def link!(who = contact_inbox) = SupportChannelLink.create!(contact_inbox: who, user: user, source_id: who.source_id, last_used_at: Time.current)

  def teammate_writes
    create(:message, account: dali, inbox: inbox, conversation: conversation, message_type: :outgoing, content: 'Hola', sender: member)
  end

  def resolved!
    ReportingEvent.create!(name: 'conversation_resolved', account: dali, inbox: inbox, conversation: conversation, value: 1)
  end

  describe 'quién escribe' do
    it 'sin vincular solo contesta con las guías, dice cómo vincularse y no toca ninguna cuenta' do
      turn(writes('¿cuántas campañas tengo?'))
      expect(sent).to be_empty
      expect(said.first).to include('[Correo](http').and include('/hc/ayuda-dali/articles/correo').and include('#preguntale')
      expect(PortalChat.last).to have_attributes(user_id: nil, support_account_id: nil, conversation_id: conversation.id)
    end

    it 'vinculado contesta con su usuario y su empresa, y queda en su historial' do
      link!
      turn(writes('¿cuántas campañas tengo?'))
      expect(said).to eq(['Respuesta A'])
      expect(sent.last[:messages].first[:content]).to include('Hablas con Ana, de la empresa «Acme»').and include('hablan por Telegram')
      expect(PortalChat.last).to have_attributes(user_id: user.id, visitor_key: "u#{user.id}", support_account_id: acme.id)
      expect(PortalCommunity::ChatHistory.new(portal: portal, visitor_key: "u#{user.id}").current).to be_nil
    end

    it 'si lo quitan de la empresa a media plática, en el siguiente mensaje ya no la ve' do
      other = create(:account, name: 'Beta')
      create(:account_user, account: other, user: user)
      link!
      turn(writes('hola'))
      PortalChat.last.update!(support_account: acme)
      user.account_users.find_by(account: acme).destroy!
      turn(writes('¿y mis campañas?'))
      expect(sent.last[:messages].first[:content]).to include('de la empresa «Beta»')
      expect(sent.last[:messages].pluck(:content).join).not_to include('«Acme»') # el ejemplo «cambia a Acme» no cuenta
    end

    it 'el código vincula, no llega al modelo y lo de antes no se mezcla' do
      turn(writes('hola'))
      turn(writes(PortalCommunity::ChannelLinker.issue(user)))
      expect(said.last).to include('Ana')
      turn(writes('¿cuántas campañas tengo?'))
      expect(said.last).to eq('Respuesta A')
      expect(PortalChat.where(conversation: conversation).pluck(:visitor_key)).to contain_exactly("c#{contact_inbox.id}", "u#{user.id}")
      expect(sent.to_json).not_to include('DALI ')
    end
  end

  it 'sin vincular, si pregunta por su cuenta o le falla algo le ofrece revisarlo; en las demás no insiste' do
    ['hola', '¿cómo creo una campaña?', 'Que canales tengo en mi cuenta?', 'no recibe mensajes'].each { |text| turn(writes(text)) }
    expect(said.map { |text| text.include?('lo reviso directo en tu cuenta') }).to eq([false, false, true, true])
    expect(said.second).not_to include('#preguntale')
  end

  describe 'por el canal no hay arreglos ni prueba de canal' do
    it 'ni la herramienta ni la tarjeta' do
      link!
      turn(writes('no me funciona el correo'))
      names = sent.last[:tools].map { |tool| tool.dig(:function, :name) }
      expect(names).to include('support_check')
      expect(names).not_to include('probar_canal')
      tools = Assistant::Tools.new(account: acme, user: user, grant: Access::Grant.for(user.account_users.first), zone: Time.zone)
      tools.support_offer_fixes = false
      finding = instance_double(Support::Finding, fix: { 'key' => 'x' }, problem?: true)
      report = Support::Report.allocate.tap { |item| allow(item).to receive(:findings).and_return([finding]) }
      expect(tools.send(:support_fix_proposals, [report], nil)).to eq([])
    end
  end

  describe 'mensajes seguidos' do
    before { link! }

    it 'tres seguidos → una respuesta que toma en cuenta los tres' do
      messages = ['hola', 'tengo un problema', 'no salen mis campañas'].map { |text| writes(text) }
      messages.each { |message| turn(message) }
      expect(said).to eq(['Respuesta A'])
      expect(sent.last[:messages].last[:content]).to eq("hola\ntengo un problema\nno salen mis campañas")
    end

    it 'el que llega mientras contesta tiene su respuesta, sin repetir lo anterior' do
      late = nil
      allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |_service, _key, body| # rubocop:disable RSpec/AnyInstance
        sent << body.deep_dup
        late ||= writes('y otra cosa')
        model_says(sent.size)
      end
      turn(writes('primera'))
      turn(late)
      expect(said).to eq(['Respuesta A', 'Respuesta B'])
      expect(sent.last[:messages].last[:content]).to eq('y otra cosa')
    end

    it 'mandar el código después de la pregunta no la deja sin contestar' do
      asked = writes('no salen mis campañas')
      writes(PortalCommunity::ChannelLinker.issue(user))
      turn(asked)
      expect(sent.last[:messages].last[:content]).to eq('no salen mis campañas')
    end

    it 'una foto o un audio: pide que lo escriba' do
      turn(writes(nil))
      expect([said.size, sent.size]).to eq([1, 0])
      expect(said.first).to include('por escrito')
    end
  end

  describe 'cuándo se calla' do
    before { link! }

    it 'si alguien del equipo escribió, hasta que se resuelve la conversación' do
      teammate_writes
      turn(writes('¿sigues ahí?'))
      expect(sent).to be_empty
      travel_to(1.minute.from_now) { resolved! }
      travel_to(2.minutes.from_now) { turn(writes('otra duda')) }
      expect(said.last).to eq('Respuesta A')
    end

    it 'si una persona escribe mientras piensa, su respuesta ya no sale' do
      allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |*| # rubocop:disable RSpec/AnyInstance
        teammate_writes
        model_says(1)
      end
      turn(writes('hola'))
      expect(said).to eq(['Hola'])
    end

    it 'en cuanto se desactiva, también lo que esperaba turno' do
      message = writes('hola')
      SupportChannelInbox.last.update!(active: false)
      turn(message)
      expect(said).to be_empty
    end

    it 'cuando lo pasó a una persona, y deja una nota al equipo' do
      ticket = create_ticket
      allow_any_instance_of(PortalCommunity::ChannelAnswer).to receive(:answer).and_return( # rubocop:disable RSpec/AnyInstance
        PortalCommunity::DaliAnswer::Result.new(content: 'Ya se lo pasé', article_ids: [], answered: true, support: true, ticket: ticket)
      )
      turn(writes('sí'))
      expect(conversation.messages.where(private: true).last.content).to include(ticket.folio)
      travel_to(1.minute.from_now) { turn(writes('gracias')) }
      expect(said).to eq([I18n.t('portal_community.chat.channel.handed', email: user.email, locale: :es)])
    end

    it 'en un grupo de WhatsApp no contesta, aunque lo hayan vinculado a mano' do
      channel = create(:channel_whatsapp, account: dali, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
      SupportChannelInbox.create!(inbox: channel.inbox, active: true)
      group = create(:contact_inbox, contact: create(:contact, account: dali), inbox: channel.inbox, source_id: '12036304@g.us')
      link!(group)
      turn(writes('hola', where = talk(group)))
      expect(said(where)).to be_empty
    end
  end

  describe 'desde el teléfono' do
    def reply_with(*choices, content: 'Revisé tu canal')
      allow_any_instance_of(PortalCommunity::ChannelAnswer).to receive(:answer) do |_service, asked, **| # rubocop:disable RSpec/AnyInstance
        sent << asked
        PortalCommunity::DaliAnswer::Result.new(content: content, choices: choices, article_ids: [], answered: true, support: true)
      end
    end

    it 'los botones van en el mensaje y lo que se presiona llega como la opción completa' do
      link!
      reply_with('Ya quedó', 'Sigue igual', 'Hablar con una persona')
      turn(writes('no me llegan mensajes'))
      message = conversation.messages.outgoing.last
      expect(message).to have_attributes(content: 'Revisé tu canal', content_type: 'input_select')
      expect(message.items.pluck('title')).to eq(['Ya quedó', 'Sigue igual', 'Hablar con alguien'])
      ['Hablar con alguien', '2', 'sigue igual'].each { |text| turn(writes(text)) }
      expect(sent.last(3)).to eq(['Hablar con una persona', 'Sigue igual', 'Sigue igual'])
    end

    it 'sin vincular también puede pedir una persona: avisa al equipo y se calla' do
      turn(writes('quiero hablar con una persona'))
      expect(said.size).to eq(1)
      expect(conversation.messages.where(private: true).last.content).to include('Contacto pidió hablar')
      travel_to(1.minute.from_now) { turn(writes('¿hola?')) }
      expect(said.size).to eq(1)
    end

    it 'preguntar por los Agentes IA no es pedir una persona' do
      turn(writes('¿cómo le hago para hablar con un agente IA?'))
      expect(conversation.messages.where(private: true)).to be_empty
    end

    it 'si se tarda avisa que está revisando; si ya contestó, no' do
      link!
      notice = I18n.t('portal_community.chat.channel.wait', locale: :es)
      allow_any_instance_of(PortalCommunity::ChannelAnswer).to receive(:answer) do # rubocop:disable RSpec/AnyInstance
        DaliChannels::WaitNoticeJob.perform_now(Message.incoming.last.id)
        PortalCommunity::DaliAnswer::Result.new(content: 'Listo', choices: [], article_ids: [], answered: true, support: true)
      end
      turn(asked = writes('no salen mis campañas'))
      DaliChannels::WaitNoticeJob.perform_now(asked.id)
      expect(said).to eq([notice, 'Listo'])
    end

    it 'una respuesta larga sale en partes, en orden, y cuenta como una' do
      link!
      reply_with(content: Array.new(9) { |n| "Paso #{n} #{'x' * 900}" }.join("\n\n"))
      turn(writes('explícame'))
      perform_enqueued_jobs(only: DaliChannels::PartJob)
      expect(said.size).to eq(3)
      expect(said.join("\n\n").scan(/Paso \d/)).to eq(Array.new(9) { |n| "Paso #{n}" })
      expect(conversation.messages.outgoing.where("additional_attributes ? 'dali_until'").count).to eq(1)
    end
  end

  describe 'topes' do
    it 'a un desconocido le contesta hasta su tope del portal, le avisa una sola vez cómo seguir, y vinculado sigue' do
      portal.update!(config: portal.config.deep_merge('community' => { 'limits' => { 'questions_per_guest' => 3 } }))
      5.times { turn(writes('duda')) }
      expect(said.size).to eq(4)
      expect(said.last).to include('límite').and include('#preguntale')
      link!
      turn(writes('duda'))
      expect(said.last).to eq('Respuesta A')
    end

    it 'no más de 20 por hora en una conversación: dos bots no se quedan platicando' do
      link!
      portal.update!(config: portal.config.deep_merge('community' => { 'limits' => { 'questions_per_visitor' => 500 } }))
      22.times { turn(writes('ping')) }
      expect(said.size).to eq(20)
    end
  end

  it 'lo de un desconocido no cuenta como hueco de las guías ni levanta caso' do
    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return( # rubocop:disable RSpec/AnyInstance
      PortalCommunity::ChatAnswer::Result.new(content: 'No lo encontré', article_ids: [], answered: false)
    )
    allow(PortalCommunity::DaliGap).to receive(:unanswered)
    turn(writes('compra seguidores'))
    expect(PortalCommunity::DaliGap).not_to have_received(:unanswered)
  end

  def create_ticket
    type = CaseType.create!(account: dali, name: 'Soporte')
    Cases::OrchestratorService.new(account: dali).create_internal(requester: member, title: 'Caso', description: 'x', case_type_id: type.id,
                                                                  priority: 'medium', assignee: nil, team: nil)
  end
end
