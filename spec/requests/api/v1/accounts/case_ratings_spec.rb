# frozen_string_literal: true

require 'rails_helper'

# Informes › Calificaciones (Plan-Organizador-Sectores F1.5).
RSpec.describe 'Case ratings API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Ana Soporte') }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:support) { CaseType.create!(account: account, name: 'Soporte', color: '#2781F6', case_class: :support) }
  let(:url) { "/api/v1/accounts/#{account.id}/case_ratings" }

  def rated(rating, comment)
    CaseTicket.create!(account: account, case_type: support, contact: contact, assignee: agent, title: 'Caso',
                       description: 'x', priority: :medium).tap do |t|
      t.update_columns(status: CaseTicket.statuses['closed'], csat_rating: rating, csat_comment: comment, csat_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  it 'promedio por técnico, tipo y cliente, con los comentarios del mes' do
    rated(5, 'Excelente')
    rated(2, 'Tardaron')
    get url, params: { month: Time.current.strftime('%Y-%m') }, headers: admin.create_new_auth_token, as: :json
    body = response.parsed_body
    expect(body['summary']).to include('count' => 2, 'average' => 3.5, 'low' => 1)
    expect(body['by_assignee'].first).to include('name' => 'Ana Soporte', 'count' => 2)
    expect(body['by_type'].first).to include('name' => 'Soporte')
    expect(body['by_client'].first).to include('name' => 'Mario Duarte')
    expect(body['comments'].pluck('comment')).to contain_exactly('Excelente', 'Tardaron')
  end

  it 'sin la capacidad no se ve' do
    capability_off(:case_survey)
    get url, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end
end
