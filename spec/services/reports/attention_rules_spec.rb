require 'rails_helper'

# Informes de conversaciones (2026-12-07): tiempo típico, recálculo del histórico y la tabla Por usuario.
RSpec.describe Reports::AttentionRules do
  describe Reports::RebuildEvents do
    let(:account) { create(:account) }
    let(:ana) { create(:user, account: account, name: 'Ana') }
    let(:inbox) { create(:inbox, account: account) }
    let(:start) { 3.days.ago.change(hour: 10) }

    def say(conversation, type, at, sender: nil, attrs: {})
      create(:message, account: account, inbox: conversation.inbox, conversation: conversation, message_type: type,
                       created_at: at, sender: sender, content_attributes: attrs)
    end

    def rebuild = described_class.new(account, since: 30.days.ago).call

    it 'arma primera respuesta desde el cliente, la espera de las siguientes y la IA aparte', :aggregate_failures do
      convo = create(:conversation, account: account, inbox: inbox, assignee: ana, created_at: 20.days.ago)
      say(convo, :incoming, start)
      say(convo, :outgoing, start + 2.minutes, sender: ana)
      say(convo, :incoming, start + 1.hour)
      say(convo, :outgoing, start + 1.hour + 30.seconds, sender: ana, attrs: { ai_agent: true })
      ReportingEvent.create!(account: account, name: 'first_response', value: 1_700_000, user_id: ana.id, conversation: convo,
                             created_at: start + 2.minutes)

      expect(rebuild[:responses]).to eq(2)
      events = account.reporting_events.order(:event_end_time)
      expect(events.map { |e| [e.name, e.value.round, e.user_id] }).to eq([['first_response', 120, ana.id], ['ai_reply_time', 30, nil]])
      expect(events.first.created_at).to be_within(1).of(start + 2.minutes)
    end

    it 'no cuenta primera respuesta si la conversación la empezamos nosotros' do
      convo = create(:conversation, account: account, inbox: inbox, assignee: ana)
      say(convo, :outgoing, start, sender: ana)
      say(convo, :incoming, start + 1.day)
      say(convo, :outgoing, start + 1.day + 5.minutes, sender: ana)
      rebuild
      expect(account.reporting_events.pluck(:name, :value)).to eq([['reply_time', 300.0]])
    end

    it 'quita lo del chat interno y corrige el inicio de la resolución' do
      internal = InternalChannel::Setup.new(account).call
      ReportingEvent.create!(account: account, inbox: internal, name: 'reply_time', value: 10, created_at: 40.days.ago)
      convo = create(:conversation, account: account, inbox: inbox, created_at: 90.days.ago)
      say(convo, :incoming, start)
      resolved = ReportingEvent.create!(account: account, inbox: inbox, conversation: convo, name: 'conversation_resolved',
                                        value: 90.days.to_i, event_start_time: convo.created_at, event_end_time: start + 3.hours,
                                        created_at: start + 3.hours)
      ReportingEvent.create!(account: account, inbox: inbox, conversation: convo, name: 'conversation_resolved', value: 1,
                             event_start_time: convo.created_at, event_end_time: 60.days.ago, created_at: 60.days.ago)
      rebuild
      expect(account.reporting_events.where(inbox_id: internal.id)).to be_empty
      expect(resolved.reload.value).to eq(3.hours.to_i)
    end
  end

  describe Reports::Typical do
    let(:account) { create(:account) }

    it 'da el tiempo típico (mediana) y el por ciento a tiempo', :aggregate_failures do
      [10, 20, 30, 40_000].each { |v| ReportingEvent.create!(account: account, name: 'reply_time', value: v) }
      events = account.reporting_events
      expect(described_class.value(events, :value)).to eq(25.0)
      expect(described_class.within(events, :value, 5.minutes)).to eq(75)
      expect(described_class.text(25)).to eq('25 s')
      expect(described_class.text(2.days.to_i)).to eq('2 días')
      expect(described_class.value(events.none, :value)).to be_nil
    end
  end

  describe Reports::AttentionByUser do
    let(:account) { create(:account) }
    let!(:ana) { create(:user, account: account, name: 'Ana') }
    let!(:luis) { create(:user, account: account, name: 'Luis') }
    let(:inbox) { create(:inbox, account: account) }

    it 'una fila por persona con sus números, la IA aparte y el equipo', :aggregate_failures do
      create(:conversation, account: account, inbox: inbox, assignee: ana, last_activity_at: 1.day.ago, waiting_since: 1.hour.ago)
      create(:conversation, account: account, inbox: inbox, assignee: ana, last_activity_at: 2.days.ago).update_columns(waiting_since: nil) # rubocop:disable Rails/SkipsModelValidations
      ReportingEvent.create!(account: account, name: 'first_response', value: 60, user_id: ana.id, created_at: 1.day.ago)
      ReportingEvent.create!(account: account, name: 'reply_time', value: 3600, user_id: ana.id, created_at: 1.day.ago)
      ReportingEvent.create!(account: account, name: 'ai_reply_time', value: 3, created_at: 1.day.ago)

      data = described_class.new(account, range: 7.days.ago..Time.current).call
      row = data[:people].first
      expect(data[:people].pluck(:user_id)).to eq([ana.id])
      expect(row.slice(:handled, :unanswered, :first_response, :reply_time, :on_time_pct, :responses))
        .to eq(handled: 2, unanswered: 1, first_response: 60.0, reply_time: 3600.0, on_time_pct: 50, responses: 2)
      expect(data[:ai]).to include(responses: 1, reply_time: 3.0, on_time_pct: 100)
      expect(data[:team]).to include(handled: 2, unanswered: 1, responses: 2)
    end

    it 'el análisis por usuario usa los mismos números' do
      ReportingEvent.create!(account: account, name: 'first_response', value: 7200, user_id: luis.id, created_at: 1.day.ago)
      stats = Cases::Ai::ConversationStats.for(account, [luis.id], 7.days.ago..Time.current)[luis.id]
      expect(stats).to include('first_reply_minutes' => 120, 'on_time_pct' => 0)
    end
  end
end
