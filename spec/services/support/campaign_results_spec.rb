require 'rails_helper'

# docs/dali_resultados_campanas_plan.md: cómo le fue a las campañas, con los números de su pantalla.
RSpec.describe Support::CampaignResults do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
  let(:template) { create(:tracking_template, account: account) }
  let(:results) { results_for(admin) }

  def results_for(user, grant: Access::Grant.for(account.account_users.find_by(user: user)))
    described_class.new(account: account, user: user, grant: grant)
  end

  def campaign(name, engine: '2')
    account.tracking_campaigns.create!(name: name, engine: engine, status: 'running', inbox: inbox, tracking_template: template, user: admin,
                                       brief: { 'kind' => 'communicate' })
  end

  # statuses: el estado de cada toque, en orden; 'failed:131026' lleva su código.
  def reached(camp, *statuses, status: 'completed')
    contact = create(:contact, account: account, phone_number: "+52155#{format('%08d', ContactTracking.count + 1)}")
    tracking = ContactTracking.create!(account: account, contact: contact, inbox: inbox, tracking_template: template, tracking_campaign: camp,
                                       scheduled_for: 1.day.from_now, objective: 'Avisar', max_attempts: 3)
    tracking.update_columns(status: status, attempt_count: statuses.size, last_attempt_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
    statuses.each_with_index do |value, index|
      state, code = value.split(':')
      TrackingDelivery.create!(account: account, contact_tracking: tracking, tracking_campaign: camp, attempt_number: index + 1,
                               kind: 'template', status: state, error_code: code, error_title: (code && 'Message undeliverable'))
    end
    tracking
  end

  it 'compara todas: arriba del mínimo, las justas aparte, y avisa si son muy pocos envíos' do
    good = campaign('Buena')
    2.times { reached(good, 'read') }
    half = campaign('Mitad')
    reached(half, 'delivered')
    reached(half, 'failed:131026')
    campaign('Sin envíos')

    found = results.all(minimum: 50.0)
    expect(found).to include(campanas_en_total: 3, con_envios: 2)
    expect(found[:whatsapp_arriba_del_minimo]).to contain_exactly(include(nombre: 'Buena', porcentaje: 100.0, aviso: 'muy pocos envíos'))
    expect(found[:whatsapp_justo_en_el_minimo].pluck(:nombre)).to eq(['Mitad'])
    expect(results.all[:whatsapp].pluck(:nombre)).to eq(%w[Buena Mitad])
  end

  it 'si le llegó el primer toque y falló el segundo, cuenta como entregado (como en Resultados)' do
    camp = campaign('Dos toques')
    reached(camp, 'delivered', 'failed:131049')
    expect(results.one(camp.id.to_s)).to include(enviados: 1, entregados: 1, fallidos: 0, porcentaje: 100.0)
  end

  it 'una campaña: por qué falló, qué hacer y la advertencia de lo que falta por salir' do
    camp = campaign('Navidad')
    reached(camp, 'read')
    2.times { reached(camp, 'failed:131026', status: 'failed') }
    reached(camp, 'failed:131049', status: 'scheduled')

    found = results.one('Navidad')
    expect(found).to include(enviados: 4, entregados: 1, fallidos: 3, leidos: 1, porcentaje: 25.0)
    expect(found[:no_entregados_por_motivo].pluck(:motivo, :contactos)).to eq([['131026', 2], ['131049', 1]])
    expect(found[:no_entregados_por_motivo].first[:que_hacer]).to include('Revisa el número')
    expect(found[:por_salir]).to include(contactos: 1, ya_les_fallo_el_anterior: 1, advertencia: described_class::REPEAT_WARNING)
  end

  it 'la liga a la lista, con el motivo; sin nombres ni teléfonos en la consulta' do
    camp = campaign('Navidad')
    tracking = reached(camp, 'failed:131026', status: 'failed')
    expect(results.failed_link('Navidad', '131026')).to end_with("/campaigns2/#{camp.id}?error=131026&group=send_failed")
    expect { results.failed_link('Navidad', '999') }.to raise_error(ArgumentError, /131026/)
    expect(results.one('Navidad').to_json).not_to include(tracking.contact.phone_number)
    expect(results.failed_link(campaign('Vieja', engine: '1').id.to_s)).to be_nil
  end

  it 'sin acceso a Campañas no contesta' do
    grant = instance_double(Access::Grant, allowed?: false)
    expect { results_for(admin, grant: grant).all }.to raise_error(ArgumentError, /Su rol no entra/)
  end

  it 'la lista en pantalla: filtra por motivo y descarga todos sin ejecutar fórmulas' do
    camp = campaign('Navidad')
    bad = reached(camp, 'failed:131026', status: 'failed')
    bad.contact.update!(name: '=1+1')
    reached(camp, 'failed:131049', status: 'failed')
    list = TrackingCampaigns::GroupContacts.new(camp, 'send_failed', error: '131026')
    expect(list.page).to include(total: 1)
    expect(list.page[:reasons].pluck(:code)).to match_array(%w[131026 131049])
    expect(list.csv).to include("'=1+1", bad.contact.phone_number)
    expect(list.csv.lines.size).to eq(2)
    expect(TrackingCampaigns::GroupContacts.new(camp, 'no_existe').page).to eq(contacts: [], total: 0, reasons: [])
  end
end
