require 'rails_helper'

# docs/dali_registros_plan.md L1: el navegador avisa que se cortó la conexión.
RSpec.describe 'Centro de ayuda · conexión cortada', type: :request do
  let(:dali) { create(:account) }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: dali, config: { allowed_locales: %w[es], community: { chat: true } })
  end
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, role: :agent) }
  let(:url) { "/hc/#{portal.slug}/chat/connection_lost" }

  def sign_in = cookies['cw_d_session_info'] = user.create_new_auth_token.to_json

  def report(**extra)
    post url, params: { outcome: 'answered', seconds_ago: 120 }.merge(extra)
    response.status
  end

  it 'queda con su empresa, su persona y la hora en que pasó; nunca lo que escribió' do
    sign_in
    freeze_time do
      expect(report(question: 'mi secreto')).to eq(204)
      event = SupportErrorEvent.last
      expect(event).to have_attributes(account_id: acme.id, user_id: user.id, reason: 'connection_lost', status: 0, last_at: 2.minutes.ago)
      expect(event.attributes.to_s).not_to include('secreto')
    end
  end

  it 'con varias empresas, la de la plática; si no ha elegido, no se guarda' do
    beta = create(:account, name: 'Beta')
    create(:account_user, account: beta, user: user)
    sign_in
    expect { report }.not_to change(SupportErrorEvent, :count)

    chat = portal.portal_chats.create!(account: dali, visitor_key: "u#{user.id}", user_id: user.id, support_account_id: beta.id)
    report(chat_id: chat.id)
    expect(SupportErrorEvent.last.account_id).to eq(beta.id)
  end

  it 'sin sesión, con la plática de otra persona o un resultado inventado, no se guarda' do
    expect { expect(report).to eq(204) }.not_to change(SupportErrorEvent, :count)
    sign_in
    other = portal.portal_chats.create!(account: dali, visitor_key: 'u0', user_id: create(:user).id)
    expect { expect(report(chat_id: other.id)).to eq(404) }.not_to change(SupportErrorEvent, :count)
    expect { report(outcome: 'x') }.not_to change(SupportErrorEvent, :count)
  end

  it 'tiene tope por hora' do
    sign_in
    allow(PortalCommunity::Limiter).to receive(:exceeded?).and_return(true)
    expect { report }.not_to change(SupportErrorEvent, :count)
  end
end
