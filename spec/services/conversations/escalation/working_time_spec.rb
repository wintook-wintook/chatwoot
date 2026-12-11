# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Conversations::Escalation::WorkingTime do
  let(:inbox) { create(:inbox, timezone: 'America/Mexico_City') }

  it 'sin horario laboral cuenta todo' do
    expect(described_class.seconds(inbox, 2.hours.ago, Time.current)).to be_within(1).of(7200)
  end

  it 'con horario laboral solo cuenta lo que cae en horario' do
    inbox.update!(working_hours_enabled: true)
    inbox.working_hours.each do |hour|
      hour.update!(closed_all_day: false, open_all_day: false, open_hour: 9, open_minutes: 0, close_hour: 18, close_minutes: 0)
    end
    zone = ActiveSupport::TimeZone['America/Mexico_City']
    from = zone.local(2026, 12, 7, 17, 30) # lunes 17:30
    to = zone.local(2026, 12, 8, 9, 15) # martes 9:15

    expect(described_class.seconds(inbox, from, to)).to eq(45 * 60)
  end
end
