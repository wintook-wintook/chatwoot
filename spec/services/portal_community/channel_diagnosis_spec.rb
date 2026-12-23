require 'rails_helper'

# docs/mejoras_agente_soporte_plan.md F7: antes de revisar un canal, cuál y qué le pasa.
RSpec.describe PortalCommunity::ChannelDiagnosis do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:diagnosis) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }

  def add(factory, name, **) = create(factory, account: account, **).inbox.tap { |inbox| inbox.update!(name: name) }

  it 'sin bandejas, lo dice' do
    expect(diagnosis.step[:error]).to include('No tiene bandejas')
  end

  it 'una sola: no pregunta cuál, pero sí qué le pasa; con las dos cosas dice qué revisar' do
    inbox = add(:channel_api, 'Portal')
    expect(diagnosis.step).to include(ask: include('«Portal»'), choices: include('No me llegan mensajes', 'No sé, revísalo todo'))
    expect(diagnosis.step(sintoma: 'no_envia')).to include(inbox: inbox, checks: %w[channel message system])
  end

  it 'varias: pregunta cuál; por tipo, por nombre o por parte del nombre' do
    mail = add(:channel_email, 'Ventas correo')
    add(:channel_api, 'Portal')
    add(:channel_api, 'App')
    expect(diagnosis.step).to include(ask: start_with('¿Cuál'), choices: ['App', 'Portal', 'Ventas correo'])
    expect(diagnosis.step(canal: 'correo', sintoma: 'no_recibe')[:inbox]).to eq(mail)
    expect(diagnosis.step(canal: 'ventas', sintoma: 'no_recibe')[:inbox]).to eq(mail)
    expect(diagnosis.step(canal: 'Telegram')[:error]).to include('No hay ninguna', '«App»')
  end

  it 'muchas: primero el tipo de canal; las del mismo nombre se distinguen por su número' do
    twins = Array.new(2) { add(:channel_email, 'Correo') }
    8.times { |index| add(:channel_api, "App #{index}") }
    expect(diagnosis.step).to include(ask: start_with('¿Qué tipo'), choices: contain_exactly('API', 'Correo'))
    expect(diagnosis.step(canal: 'Correo')[:choices]).to match_array(twins.map { |inbox| inbox.id.to_s })
  end
end
