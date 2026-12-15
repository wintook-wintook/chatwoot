# frozen_string_literal: true

require 'rails_helper'

# Campaña con IA — el borrador se guarda aunque el evento ya empezó o la vigencia venció (antes daba 422 y «Redactar
# con Dali», «Revisar» y «Probar» no avanzaban); la revisión lo marca en rojo para no lanzarla así.
RSpec.describe TrackingCampaigns::Motor2DateCheck do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }

  def save(params, campaign: nil) = TrackingCampaigns::Motor2Form.new(account, admin, params, campaign: campaign).save

  it 'Invitar a un evento que ya empezó: se guarda sin fin y la revisión dice «El evento ya empezó»' do
    event = account.events.create!(name: 'Webinar', starts_at: 10.minutes.ago)
    result = save({ name: 'Webinar', brief: { kind: 'invite', event_id: event.id } })

    expect(result[:error]).to be_nil
    expect(result[:campaign].ends_at).to be_nil
    item = TrackingCampaigns::Motor2Check.new(result[:campaign]).call.find { |i| i[:key] == :offer }
    expect(item).to include(level: 'error')
    expect(item[:text]).to start_with('El evento ya empezó')
  end

  it 'un evento que viene sigue siendo el fin de la campaña' do
    event = account.events.create!(name: 'Expo', starts_at: 3.days.from_now)
    campaign = save({ name: 'Expo', brief: { kind: 'invite', event_id: event.id } })[:campaign]

    expect(campaign.ends_at).to be_within(1.second).of(event.starts_at)
    expect(described_class.new(campaign).event(event)).to be_nil
  end

  it 'Ofrecer con la vigencia vencida: se guarda y la revisión dice «La vigencia ya venció»' do
    result = save({ name: 'Promo', brief: { kind: 'offer', offer_what: 'Aire', valid_until: 3.days.ago.to_date.iso8601 } })

    expect(result[:error]).to be_nil
    expect(result[:campaign].ends_at).to be_nil
    item = TrackingCampaigns::Motor2Check.new(result[:campaign]).call.find { |i| i[:key] == :validity }
    expect(item[:level]).to eq('error')
    expect(item[:text]).to start_with('La vigencia ya venció')
  end

  it 'una fecha de fin que ya pasó no tumba el guardado' do
    result = save({ name: 'Fin viejo', brief: { kind: 'offer', offer_what: 'Aire' }, ends_at: 1.day.ago.iso8601 })

    expect(result[:error]).to be_nil
    expect(result[:campaign].ends_at).to be_nil
  end

  it 'la ventana: fin antes del inicio en rojo y fin válido en verde' do
    # Un miércoles a las 10 h de México: en horario (fuera de horario la revisión avisa).
    travel_to(Time.find_zone('America/Mexico_City').local(2027, 1, 13, 10, 0)) do
      campaign = account.tracking_campaigns.new(scheduled_for: 2.days.from_now, ends_at: 1.day.from_now, brief: {})
      expect(described_class.new(campaign).window).to eq([:window, 'error', 'La fecha de fin es antes del inicio.'])

      campaign.ends_at = 5.days.from_now
      expect(described_class.new(campaign).window[1]).to eq('ok')
    end
  end
end
