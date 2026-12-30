require 'rails_helper'

# docs/dali_fallas_conocidas_plan.md K5: el recuadro «Falla nuestra» en la ficha del caso.
RSpec.describe 'Case faults API', type: :request do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:acme) { create(:account, name: 'Acme') }
  let(:admin) { create(:user, account: kontrolya, role: :administrator) }
  let(:pedro) { create(:user, account: acme) }
  let(:ana) { create(:user, account: acme) }
  let(:ticket) { fault_case(row(pedro), row(ana), row(pedro)) }
  let(:url) { url_of(ticket) }
  let(:headers) { admin.create_new_auth_token }

  before do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { chat: true } })
    admin
  end

  def body = response.parsed_body
  def url_of(ticket) = "/api/v1/accounts/#{ticket.account_id}/case_tickets/#{ticket.id}/fault"
  def row(user) = { 'account_id' => acme.id, 'user_id' => user.id }

  def fault_case(*affected)
    Support::Escalation.create_case(title: 'Falla nuestra', description: 'x').tap do |found|
      found.update!(metadata: found.metadata.to_h.merge('support_fault' => { 'key' => 'code.app/x.rb:1', 'affected' => affected }))
    end
  end

  def notes = ticket.case_events.where(event_type: :internal_note)

  it 'dice en qué va y a cuántas personas les pasó, sin repetir ni contar como avisable a quien ya no está' do
    ana.account_users.destroy_all
    get url, headers: headers
    expect(body).to include('available' => true, 'writable' => true, 'state' => 'registered', 'people' => 2, 'pending' => 1,
                            'unreachable' => 1, 'told' => 0, 'workaround' => '', 'suggested_text' => /Ya corregimos/)
  end

  it 'confirmarla guarda qué hacer mientras, y Dali ya lo puede decir' do
    patch url, params: { workaround: ' Mándalo a mano ' }, headers: headers
    expect(body).to include('state' => 'confirmed', 'workaround' => 'Mándalo a mano')
    expect(Support::KnownFault.new(ticket.reload).workaround).to eq('Mándalo a mano')
    expect(notes.last).to have_attributes(actor: admin, payload: include('content' => /Mándalo a mano/))
    expect { patch url, params: { workaround: 'Mándalo a mano' }, headers: headers }.not_to(change(notes, :count))

    patch url, params: { workaround: 'x' * 501 }, headers: headers
    expect(response).to have_http_status(:unprocessable_entity)
    expect(ticket.reload.metadata.dig('support_fault', 'workaround')).to eq('Mándalo a mano')
  end

  it 'avisa una sola vez a cada quien, dice quién avisó y qué contestaron' do
    expect { post "#{url}/notice", params: { text: 'Ya quedó', published: true }, headers: headers, as: :json }
      .to have_enqueued_job(Support::FaultNoticeJob).twice
    expect(body).to include('sent' => 2, 'state' => 'fixed', 'pending' => 0, 'told' => 2)
    expect(notes.last.actor).to eq(admin)

    ticket.support_fault_notices.find_by(user: ana).answer!('worked')
    get url, headers: headers
    expect(body).to include('told' => 2, 'worked' => 1, 'still' => 0)

    post "#{url}/notice", params: { text: 'Ya quedó', published: true }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    patch url, params: { workaround: 'otra cosa' }, headers: headers
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'sin la casilla de publicada no avisa a nadie' do
    [{ text: 'Ya quedó' }, { text: 'Ya quedó', published: false }, { text: ' ', published: true }].each do |params|
      post "#{url}/notice", params: params, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
    expect(SupportFaultNotice.count).to eq(0)
  end

  it 'en un caso que no es falla nuestra, o de otra cuenta, no hay recuadro' do
    normal = CaseTicket.create!(account: kontrolya, title: 'x', contact: create(:contact, account: kontrolya))
    acme.enable_features!('case_management')
    boss = create(:user, account: acme, role: :administrator)
    other = CaseTicket.create!(account: acme, title: 'x', contact: create(:contact, account: acme), metadata: ticket.metadata)

    [[normal, admin], [other, boss]].each do |found, user|
      get url_of(found), headers: user.create_new_auth_token
      expect(body).to eq('available' => false)
      post "#{url_of(found)}/notice", params: { text: 'Ya quedó', published: true }, headers: user.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
    get url, headers: boss.create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
  end

  it 'quien solo puede ver el caso no confirma ni avisa' do
    allow_any_instance_of(Access::Grant).to receive(:case_writable?).and_return(false) # rubocop:disable RSpec/AnyInstance
    get url, headers: headers
    expect(body).to include('available' => true, 'writable' => false)
    patch url, params: { workaround: 'x' }, headers: headers
    expect(response).to have_http_status(:forbidden)
    post "#{url}/notice", params: { text: 'Ya quedó', published: true }, headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
  end
end
