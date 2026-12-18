# frozen_string_literal: true

require 'rails_helper'

# Campaña con IA — la ficha, las ligas, el objetivo, las respuestas fijas y las etiquetas del contacto
# (TrackingCampaigns::CampaignKit), lo que sabe la IA (Motor2::Functions::CampaignSeller), quién ya no entra
# (Enroll), los datos de cada contacto (ContactFacts), la encuesta por correo (SurveyLink) y los «Casos».
RSpec.describe TrackingCampaigns::CampaignKit do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:seller) { Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: true, settings: {} }, user: admin).save }
  let(:contact) { create(:contact, account: account, name: 'Mario López', email: 'mario@ejemplo.com') }
  let(:invite) do
    { 'kind' => 'invite', 'offer_goal' => 'external', 'goal_keyword' => ' REGISTRADO ', 'offer_what' => 'Lanzamiento',
      'facts' => { 'when' => 'Viernes 13, 9:15', 'not_for' => 'Clientes finales', 'price' => 'no es de invitar' },
      'links' => [{ 'name' => 'Registro', 'url' => 'https://zoom.us/r', 'use' => 'package' },
                  { 'name' => 'Directo', 'url' => 'https://zoom.us/j', 'use' => 'problem' }, { 'name' => 'Mala', 'url' => 'javascript:alert(1)' }],
      'labels' => { 'achieved' => 'Ya Registrado!', 'future_yes' => 'volver-a-invitar', 'opt_out' => 'no-invitar' },
      'content' => 'Regístrate: https://zoom.us/r' }
  end

  def brief(raw) = TrackingCampaigns::Motor2Brief.brief(raw)

  def campaign(raw, attrs = {})
    account.tracking_campaigns.create!({ name: 'Campaña', engine: '2', status: 'running', tracking_template: seller, inbox: inbox, user: admin,
                                         scheduled_for: 1.day.ago, brief: brief(raw), touches: { 'attempts' => 1 } }.merge(attrs))
  end

  def function_for(camp) = Motor2::Config.new(seller.reload, answers: TrackingCampaigns::Motor2Brief.seller_answers(camp)).function

  it 'guarda los campos de la ficha de su tipo, las ligas válidas con su uso y etiquetas como las de la cuenta' do
    data = brief(invite)
    expect(data).to include('offer_goal' => 'external', 'goal_keyword' => 'REGISTRADO')
    expect(data['facts']).to eq('when' => 'Viernes 13, 9:15', 'not_for' => 'Clientes finales') # «price» no es de Invitar
    expect(data['links'].pluck('name', 'use')).to eq([%w[Registro package], %w[Directo problem]])
    expect(data['labels']).to eq('achieved' => 'ya-registrado', 'future_yes' => 'volver-a-invitar', 'opt_out' => 'no-invitar')
    expect(brief(invite.merge('offer_goal' => 'appointment'))['offer_goal']).to eq('confirm') # no es de Invitar: el primero
  end

  it 'sin etiquetas guardadas usa las de fábrica; vacía es «sin etiqueta»; la respuesta vacía es la de fábrica' do
    expect(described_class.label({ 'kind' => 'offer', 'offer_goal' => 'external' }, 'achieved')).to eq('compro')
    expect(described_class.label({ 'kind' => 'offer', 'labels' => { 'opt_out' => '' } }, 'opt_out')).to eq('')
    expect(described_class.reply({ 'kind' => 'invite' }, 'not_now')).to include('próximo evento')
    expect(described_class.reply({ 'kind' => 'invite', 'replies' => { 'not_now' => 'Va' } }, 'not_now')).to eq('Va')
    expect(described_class.options['renew'][:asks_future]).to be(false)
  end

  it 'la IA recibe el objetivo, la ficha, las ligas con su uso y las preguntas autorizadas' do
    camp = campaign(invite.merge('objections' => [{ 'objection' => '¿Puedo ir solo a la demo?', 'answer' => 'Sí' }]))
    prompt = function_for(camp).prompt
    expect(prompt).to include('«REGISTRADO»', 'LA FICHA', 'Cuándo: Viernes 13', 'no se lo preguntes', 'https://zoom.us/j — SOLO si tiene un problema',
                              'PREGUNTAS Y OBJECIONES AUTORIZADAS', '¿Puedo ir solo a la demo?')
  end

  describe 'Comunicar' do
    let(:message) do
      { 'kind' => 'communicate', 'offer_goal' => 'relay', 'offer_what' => 'Felicitación de Navidad',
        'facts' => { 'notice' => 'Les deseamos una feliz Navidad', 'price' => 'no es de comunicar' } }
    end

    def tool_names(camp)
      config = Motor2::Config.new(seller.reload, answers: TrackingCampaigns::Motor2Brief.seller_answers(camp))
      turn = instance_double(Motor2::Runner, config: config, state: Motor2::State.new)
      Motor2::Skills::Campaign.new(turn).tools.map { |t| t.dig(:function, :name) }
    end

    it 'no persigue nada: no vende, no pasa interesados ni pregunta por la próxima' do
      data = brief(message)
      expect(data).to include('kind' => 'communicate', 'offer_goal' => 'none')
      expect(data['facts']).to eq('notice' => 'Les deseamos una feliz Navidad')
      expect(described_class.options['communicate']).to include(goals: %w[none], asks_future: false)
      expect(described_class.label(data, 'opt_out')).to eq('no-avisos')
    end

    it 'la IA no vende y solo tiene a la mano la baja' do
      camp = campaign(message)
      function = function_for(camp)
      expect(function.prompt).to include('COMUNICAR', 'NO vendas', 'nada: solo que le llegue', 'La información: Les deseamos')
      expect(function.skills.slice('recommend', 'quote').values.pluck('on')).to eq([false, false])
      expect(Motor2::CampaignPersuasion.note(1, 1, kind: 'communicate')).to include('no hace falta terminar con pregunta')
      expect(tool_names(camp)).to include('no_contactar')
      expect(tool_names(camp)).not_to include('le_interesa', 'ya_lo_hizo', 'mas_adelante', 'no_le_interesa', 'no_esta_vez')
    end

    it 'sabe solo la información y las predefinidas, aunque el agente tenga más fuentes o un borrador viejo traiga ligas' do
      camp = campaign(message.merge('links' => [{ 'name' => 'Mapa', 'url' => 'https://maps.ejemplo.com', 'use' => 'request' }],
                                    'objections' => [{ 'objection' => '¿Por qué?', 'answer' => 'Porque sí' }], 'content' => 'Todo'))
      expect(camp.brief.slice('links', 'objections', 'content').compact_blank).to be_empty
      seller.update!(motor2: seller.motor2.merge('sources' => %w[canned_response article catalog]))
      answers = TrackingCampaigns::Motor2Brief.seller_answers(camp)
      expect(Motor2::Config.new(seller.reload, answers: answers).sources).to eq(['canned_response'])
      other = TrackingCampaigns::Motor2Brief.seller_answers(campaign({ 'kind' => 'offer', 'offer_what' => 'Promo' }, name: 'Otra'))
      expect(Motor2::Config.new(seller, answers: other).sources).to include('article') # los demás tipos, igual
    end

    it 'si no sabe algo: de entrada lo pasa a una persona; o solo lo dice' do
      function = function_for(campaign(message))
      expect(function.prompt).to include('INDICACIONES DENTRO DE LA FICHA', 'SI NO SABES', 'pásalo YA con pasar_a_humano', 'CONTESTA Y TERMINA AHÍ')
      expect(function.skills.dig('handoff', 'when')).to include('pregunta algo que no sabes')

      silent = function_for(campaign(message.merge('not_found' => 'silent'), name: 'Otra'))
      expect(silent.prompt).to include('No prometas que alguien se lo confirma')
      expect(silent.skills.dig('handoff', 'when')).not_to include('no sabes')
      expect(silent).to be_silent_not_found
    end

    it 'los Casos no preguntan por interés ni por la próxima' do
      answers = TrackingCampaigns::Motor2Brief.seller_answers(campaign(message))
      keys = TrackingCampaigns::Motor2Cases.new(seller.reload, answers).list.pluck(:key)
      expect(keys).to include('thanks', 'question', 'unknown', 'opt_out', 'unsubscribe')
      expect(keys).not_to include('interest', 'not_now', 'later')
    end

    it 'la revisión pide el nombre (es lo que llena {{oferta}}) y avisa si nadie atiende al que pide una persona' do
      items = TrackingCampaigns::Motor2Check.new(campaign(message.merge('offer_what' => '', 'relay' => 'person'))).call.index_by { |i| i[:key] }
      expect(items[:offer]).to include(level: 'error', text: 'Ponle nombre a la campaña: así se nombra en los mensajes.')
      expect(items[:relay][:level]).to eq('warning')
    end
  end

  it 'la revisión pide la palabra clave; no avisa de la liga fuera del texto (se agrega sola)' do
    wa = create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox
    camp = campaign(invite.merge('goal_keyword' => '', 'content' => 'Sin liga'), inbox: wa)
    items = TrackingCampaigns::Motor2Check.new(camp).call.index_by { |i| i[:key] }
    expect(items[:keyword][:level]).to eq('error')
    expect(items).not_to have_key(:link_Registro)
    expect(items[:facts][:level]).to eq('ok')
  end

  it 'el que tiene la etiqueta «no…» del tipo ya no entra a la siguiente campaña de ese tipo (sí a otras)' do
    contact.update!(label_list: ['no-invitar'])
    result = TrackingCampaigns::Enroll.new(campaign(invite), contact, source: 'batch').call
    expect(account.tracking_campaigns.last.entries.find_by(contact: contact)).to have_attributes(status: 'skipped', reason: 'excluded_label')
    expect(result).to be_present
    other = campaign({ 'kind' => 'offer', 'offer_what' => 'Promo' }, name: 'Otra')
    TrackingCampaigns::Enroll.new(other, contact, source: 'batch').call
    expect(other.entries.find_by(contact: contact)&.reason).not_to eq('excluded_label')
  end

  it 'con la campaña, «no me inviten» lo decide su agente; «darme de baja» sí es la baja general' do
    expect(ContactTrackings::OptOut.hard_requested_in?('no me inviten más')).to be(false)
    expect(ContactTrackings::OptOut.hard_requested_in?('quiero darme de baja')).to be(true)
    expect(ContactTrackings::OptOut.hard_requested_in?('STOP')).to be(true)
  end

  describe 'las etiquetas del contacto' do
    it 'gana la última voluntad: «no-invitar» quita «volver-a-invitar» y se crea la etiqueta en la cuenta' do
      contact.update!(label_list: %w[volver-a-invitar vip])
      TrackingCampaigns::ContactLabels.apply(contact, add: 'no-invitar', remove: ['volver-a-invitar'], kind: 'opt_out')
      expect(contact.reload.label_list).to contain_exactly('no-invitar', 'vip')
      expect(account.labels.find_by(title: 'no-invitar')).to be_present
    end
  end

  describe 'datos de cada contacto (Reactivar y Recordar)' do
    it 'lo que le vence sale de su contrato activo; si no tiene, de su saldo en Cobranza' do
      type = account.contract_types.create!(name: 'Pólizas')
      account.contracts.create!(contact: contact, contract_type: type, title: 'Póliza anual', price: 1800, starts_on: 1.year.ago.to_date,
                                next_charge_on: Date.new(2026, 12, 15))
      values = TrackingCampaigns::ContactFacts.new(contact).values
      expect(values).to include('due_what' => 'Póliza anual', 'due_amount' => '$1,800.00 MXN', 'last_purchase' => 'Póliza anual')
      expect(values['due_date']).to include('diciembre')
      expect(Motor2::CampaignTouch.fill('Te vence {{vence}} por {{monto}}', contact)).to include('diciembre', '$1,800.00 MXN')
    end
  end

  describe 'Encuesta por correo' do
    let(:survey) { campaign({ 'kind' => 'survey', 'survey_questions' => ['Del 0 al 10, ¿nos recomiendas?', '¿Qué mejoramos?'] }) }
    let(:tracking) do
      ContactTracking.create!(account: account, contact: contact, inbox: inbox, tracking_template: seller, tracking_campaign: survey,
                              scheduled_for: 1.minute.from_now, status: 'active', max_attempts: 1, attempt_count: 1, objective: 'Encuesta')
    end

    before { allow(TrackingCampaigns::SurveyLink).to receive(:host).and_return('https://app.ejemplo.com') }

    it 'el correo lleva la primera pregunta con botones del 0 al 10' do
      text = TrackingCampaigns::SurveyLink.append(survey, tracking, 'Hola Mario')
      expect(text).to include('**Del 0 al 10, ¿nos recomiendas?**', '[0](https://app.ejemplo.com/encuesta/', '[10](')
      expect(TrackingCampaigns::SurveyLink.read(text[%r{/encuesta/([^)]+)\)}, 1])).to eq([tracking.id, 0])
    end
  end

  it 'una variable de la plantilla sin dato nunca se llena con texto interno' do
    camp = campaign({ 'kind' => 'communicate', 'offer_what' => 'cierre por vacaciones' }, name: 'Aviso')
    camp.touches = { 'attempts' => 1, 'templates' => ['aviso'], 'template_vars' => { 'aviso' => { '2' => { 'source' => 'text', 'text' => '' } } } }
    template = { 'name' => 'aviso', 'components' => [{ 'type' => 'BODY', 'text' => 'Hola {{1}}, sobre {{2}}' }] }
    texts = ->(person) { TrackingCampaigns::TemplateVars.parameters(camp, person, template)[:parameters].pluck(:text) }
    expect(texts.call(contact)).to eq(['Mario', 'cierre por vacaciones'])
    expect(texts.call(Contact.new(name: ''))).to eq(['cliente', 'cierre por vacaciones'])
    expect(TrackingCampaigns::TemplateVars.missing?({ 'source' => 'text', 'text' => ' ' })).to be(true)
  end

  describe 'Casos' do
    it 'se arman con lo que tiene la campaña' do
      camp = campaign(invite)
      keys = TrackingCampaigns::Motor2Cases.new(seller.reload, TrackingCampaigns::Motor2Brief.seller_answers(camp)).list.pluck(:key)
      expect(keys).to include('interest', 'keyword', 'not_done', 'not_now', 'future_yes', 'opt_out', 'unsubscribe', 'thanks', 'problem_link',
                              'resend_link')
      expect(keys).not_to include('confirm', 'later')

      survey = campaign({ 'kind' => 'survey', 'survey_questions' => ['¿Qué tal?'] }, name: 'Encuesta')
      expect(TrackingCampaigns::Motor2Cases.new(seller.reload, TrackingCampaigns::Motor2Brief.seller_answers(survey)).list.pluck(:key))
        .to eq(%w[survey_yes survey_answer person opt_out unsubscribe])
    end

    it 'revisa lo que hizo la IA con sus herramientas y que traiga la liga exacta' do
      cases = TrackingCampaigns::Motor2Cases.new(seller.reload, TrackingCampaigns::Motor2Brief.seller_answers(campaign(invite)))
      result = { reply: 'Aquí tienes la liga: https://zoom.us/j', trace: { 'tools' => [{ 'name' => 'mandar_liga', 'ok' => true }] } }
      allow(Motor2::Probe).to receive(:new).and_return(instance_double(Motor2::Probe, call: result))
      expect(cases.run('problem_link')).to include(ok: true, tools: ['mandar_liga'])
      expect(cases.run('keyword')).to include(ok: false)
    end

    it 'lo que decide el código cuenta, y la baja de todo no es lo mismo que la de este tipo' do
      brief = { 'kind' => 'communicate', 'offer_what' => 'Aviso', 'facts' => { 'notice' => 'Cerramos' } }
      cases = TrackingCampaigns::Motor2Cases.new(seller.reload, TrackingCampaigns::Motor2Brief.seller_answers(campaign(brief, name: 'Aviso')))
      answer = lambda do |decision, tool = nil|
        tools = [tool && { 'name' => tool, 'ok' => true }].compact
        allow(Motor2::Probe).to receive(:new)
          .and_return(instance_double(Motor2::Probe, call: { reply: 'ok', decision: decision, trace: { 'tools' => tools } }))
      end
      answer.call(%w[handoff x])
      expect(cases.run('unknown')).to include(ok: true, tools: ['pasar_a_humano'])
      expect(cases.run('joke')).to include(ok: false)
      answer.call(%w[unsubscribe x], 'no_contactar')
      expect(cases.run('opt_out')).to include(ok: false, reason: a_string_including('de todo'))
      expect(cases.run('unsubscribe')).to include(ok: true)
    end
  end
end
