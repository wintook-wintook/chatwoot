require 'rails_helper'

RSpec.describe 'Case investigations API', type: :request do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:admin) { create(:user, account: kontrolya, role: :administrator) }
  let(:ticket) { CaseTicket.create!(account: kontrolya, title: 'No salen', contact: create(:contact, account: kontrolya)) }
  let(:url) { "/api/v1/accounts/#{kontrolya.id}/case_tickets/#{ticket.id}/investigation" }

  before do
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug)
    allow(Support::Investigator::Database).to receive(:role?).and_return(true)
  end

  def support_case! = SupportSession.open!(account: create(:account), problem: 'no salen').update!(case_ticket: ticket)

  it 'empieza una investigación y dice cómo va' do
    support_case!
    get url, headers: admin.create_new_auth_token
    expect(response.parsed_body).to eq('available' => true, 'investigation' => nil)
    expect { post url, headers: admin.create_new_auth_token }.to have_enqueued_job(Support::InvestigateJob)
    expect(response).to have_http_status(:created)
    expect(SupportInvestigation.last.requested_by).to eq(admin)
    SupportInvestigation.last.stop!('ai_unavailable')
    get url, headers: admin.create_new_auth_token
    expect(response.parsed_body['investigation']).to include('status' => 'stopped', 'error' => be_present)
  end

  it 'no se ofrece ni se puede en un caso que no dice de qué empresa es' do
    get url, headers: admin.create_new_auth_token
    expect(response.parsed_body['available']).to be(false)
    post url, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'no hay acceso sin sesión ni desde otra cuenta' do
    support_case!
    post url
    expect(response).to have_http_status(:unauthorized)
    post url, headers: create(:user, account: create(:account), role: :administrator).create_new_auth_token
    expect(response).to have_http_status(:unauthorized)
    expect(SupportInvestigation.count).to eq(0)
  end
end
