# frozen_string_literal: true

require 'rails_helper'

# «Pausar» del agente listo en la conversación: se pausa lo que el modelo deja (pendiente, programado o activo);
# si no se puede, 422 con el motivo (antes el clic no hacía nada).
RSpec.describe 'Ready agent sessions: pausar' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:seller) do
    Motor2::Functions::Form.new(account, { kind: 'campaign_seller', name: 'Vendedor', enabled: false, settings: {} }, user: admin).save
  end

  def tracking(status)
    ContactTracking.create!(account: account, contact: contact, inbox: inbox, conversation: conversation, tracking_template: seller,
                            scheduled_for: 1.hour.from_now, status: status, max_attempts: 2, objective: 'Vender la promo')
  end

  def pause(tracking)
    patch "/api/v1/accounts/#{account.id}/ready_agent_sessions/t#{tracking.id}/pause", headers: admin.create_new_auth_token, as: :json
  end

  it 'pausa uno programado (la pantalla lo enseña como activo)' do
    scheduled = tracking('scheduled')
    pause(scheduled)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('session', 'status')).to eq('paused')
    expect(scheduled.reload.status).to eq('paused')
  end

  it 'uno que ya terminó: 422 con el motivo' do
    done = tracking('completed')
    pause(done)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('ya terminó')
  end
end
