require 'rails_helper'

# docs/agente_soporte_plan.md F1 (capa ③, D9): lo que le sale en pantalla a cada usuario queda guardado.
RSpec.describe 'Agente de soporte · errores de pantalla' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contacts_url) { "/api/v1/accounts/#{account.id}/contacts" }
  let(:screen) { { 'Referer' => "http://www.example.com/app/accounts/#{account.id}/contacts?page=2" } }

  before { create(:contact, account: account, email: 'juan@cliente.com', name: 'Juan Pérez') }

  it 'guarda el motivo exacto de «no se guardó» y desde qué pantalla, sin lo que se envió' do
    post contacts_url, params: { name: 'Otro', email: 'JUAN@cliente.com' }, headers: admin.create_new_auth_token.merge(screen), as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    event = SupportErrorEvent.last
    expect(event).to have_attributes(account_id: account.id, user_id: admin.id, http_method: 'POST', resource: 'contacts',
                                     action: 'create', status: 422, reason: 'email_taken', occurrences: 1,
                                     screen: "/app/accounts/#{account.id}/contacts")
    expect(event.fields).to eq([{ 'attribute' => 'email', 'error' => 'taken' }])
    expect(event.attributes.values.join).not_to include('Otro')
  end

  it 'el mismo error repetido suma en lugar de llenar la tabla' do
    2.times { post contacts_url, params: { email: 'juan@cliente.com' }, headers: admin.create_new_auth_token, as: :json }
    expect(SupportErrorEvent.count).to eq(1)
    expect(SupportErrorEvent.last.occurrences).to eq(2)
  end

  it 'guarda lo que no le dejan hacer, y nada de lo que sale bien ni de quien no tiene sesión' do
    post "/api/v1/accounts/#{account.id}/inboxes", params: { name: 'x' }, headers: agent.create_new_auth_token, as: :json
    expect(SupportErrorEvent.last).to have_attributes(user_id: agent.id, resource: 'inboxes')
    expect(SupportErrorEvent.last.reason).to be_in(%w[not_allowed area_denied])

    expect do
      get contacts_url, headers: admin.create_new_auth_token, as: :json
      post contacts_url, params: { email: 'juan@cliente.com' }, as: :json
    end.not_to change(SupportErrorEvent, :count)
  end

  it 'si guardarlo falla, la petición sigue igual' do
    allow(SupportErrorEvent).to receive(:create!).and_raise(ActiveRecord::StatementInvalid, 'caída')
    post contacts_url, params: { email: 'juan@cliente.com' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  # G0 (docs/soporte_configuracion_o_codigo_plan.md)
  it 'de un 500 guarda la línea; de un «no se guardó», no' do
    allow(Redis::Alfred).to receive(:incr).and_return(1)
    allow_any_instance_of(Api::V1::Accounts::ContactsController).to receive(:index) { nil.no_existe } # rubocop:disable RSpec/AnyInstance
    expect do
      get contacts_url, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:internal_server_error)
    end.to have_enqueued_job(Support::RecordInternalErrorJob)
      .with(hash_including(source: 'screen', place: 'contacts#index', account_id: account.id, error_class: 'NoMethodError'))

    expect do
      post contacts_url, params: { email: 'juan@cliente.com' }, headers: admin.create_new_auth_token, as: :json
    end.not_to have_enqueued_job(Support::RecordInternalErrorJob)
  end
end
