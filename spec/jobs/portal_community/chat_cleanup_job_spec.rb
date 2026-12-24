require 'rails_helper'

# docs/soporte_eficiente_plan.md D13: 12 meses desde el último mensaje; las que tienen caso no se borran.
RSpec.describe PortalCommunity::ChatCleanupJob do
  let(:portal) { create(:portal) }
  let(:ticket) do
    portal.account.enable_features!('case_management')
    Cases::OrchestratorService.new(account: portal.account).create_internal(
      requester: create(:user, account: portal.account), title: 'Caso', description: 'x', priority: 'medium',
      case_type_id: CaseType.ensure_defaults_for(portal.account).first.id
    )
  end

  def chat!(at, **attrs)
    chat = PortalChat.create!({ portal: portal, visitor_key: 'v', last_message_at: at, created_at: 3.years.ago }.merge(attrs))
    chat.messages.create!(role: 'user', content: 'hola')
    chat
  end

  def session(**attrs) = SupportSession.create!(account: portal.account, problem: 'x', source: 'portal', **attrs)

  it 'borra solo las viejas sin caso, con sus mensajes' do
    old = chat!(13.months.ago)
    empty = PortalChat.create!(portal: portal, visitor_key: 'v', created_at: 2.years.ago)
    hidden = chat!(13.months.ago, hidden_at: 13.months.ago)
    kept = [chat!(11.months.ago), PortalChat.create!(portal: portal, visitor_key: 'v')]
    described_class.perform_now
    expect(PortalChat.where(id: [old, empty, hidden])).to be_empty
    expect(PortalChatMessage.where(portal_chat_id: old.id)).to be_empty
    expect(PortalChat.where(id: kept).count).to eq(2)
    expect(PortalChatMessage.count).to eq(1)
  end

  it 'conserva las que tienen caso: del chat, de la revisión en curso o de una revisión anterior' do
    by_message = chat!(2.years.ago).tap { |chat| chat.messages.first.update!(case_ticket: ticket) }
    current = chat!(2.years.ago, support_session: session(case_ticket: ticket))
    earlier = chat!(2.years.ago).tap { |chat| chat.messages.first.update!(support_session: session(case_ticket: ticket)) }
    chat!(2.years.ago, support_session: session)
    described_class.perform_now
    expect(PortalChat.ids).to match_array([by_message, current, earlier].map(&:id))
  end

  it 'está en el horario de cada noche' do
    schedule = YAML.load_file(Rails.root.join('config/schedule.yml'))
    expect(schedule['portal_chat_cleanup_job']).to include('class' => described_class.name)
  end
end
