# frozen_string_literal: true

require 'rails_helper'

# Ofrecer: ya lo quiere, cuánto es por varios (con su IVA), la promoción vencida y la cotización. Frases de pruebas con IA
# real (2026-12-14).
RSpec.describe Motor2::Skills::CampaignOffer do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:item) { account.catalog_items.create!(name: 'Mantenimiento', price: 1200, kind: 'service', currency: 'MXN') }
  let(:brief) do
    { 'kind' => 'offer', 'offer_goal' => 'relay', 'offer_what' => 'Mantenimiento', 'content' => 'Promo a $990',
      'products' => [{ 'catalog_item_id' => item.id, 'promo_price' => '990' }], 'valid_until' => 5.days.from_now.to_date.iso8601 }
  end

  before { allow_any_instance_of(CatalogItem).to receive(:total_tax_percent).and_return(BigDecimal('16')) } # rubocop:disable RSpec/AnyInstance

  def runner(said, data = brief, state: {})
    campaign = account.tracking_campaigns.new(engine: '2', name: 'P', brief: TrackingCampaigns::Motor2Brief.brief(data))
    seller = TrackingCampaigns::CampaignAgent.new(campaign, admin).draft({ 'settings' => { 'tone' => 'empresa' } })
    config = Motor2::Config.new(seller, answers: TrackingCampaigns::Motor2Brief.seller_answers(campaign))
    Motor2::Runner.new(config, state: Motor2::State.new(state), history: [{ role: 'user', content: said }]).tap do |r|
      r.instance_variable_set(:@last_customer, said)
    end
  end

  def skill(said, **opts) = Motor2::Skills::Campaign.new(runner(said, **opts))

  it '«lo quiero» va directo al siguiente paso, sin mandarle antes la información' do
    expect(skill('ok, lo quiero').tools.map { |t| t.dig(:function, :name) }).to include('le_interesa').and(satisfy do |t|
                                                                                                             t.exclude?('enviar_informacion')
                                                                                                           end)
    expect(skill('sí, cuéntame').tools.map { |t| t.dig(:function, :name) }).to include('enviar_informacion')
    expect(skill('no lo quiero').send(:wants_it?)).to be(false)
  end

  it 'por varias piezas, la cuenta la hace el código y ya con IVA' do
    expect(skill('¿y para 3?').turn_note).to include('$2,970.00 MXN', '$3,445.20 MXN ya con IVA')
    expect(skill('Mi aire es de 5 toneladas').send(:pieces)).to be_nil
  end

  it 'vencida la promoción, ni su información ni su precio' do
    over = runner('hola', brief.merge('valid_until' => 2.days.ago.to_date.iso8601)).config.function
    expect(over.content).to eq('')
    expect(over.facts_block).to include('$1,200.00').and(satisfy { |t| t.exclude?('990') })
  end

  it '«ya tengo quien me lo haga» es esta vez no; «en enero», más adelante' do
    expect(runner('Ya tengo quien me lo haga').send(:soft_no?)).to be(true)
    expect(skill('mándame la info pero en enero').send(:asks_time?)).to be(true)
  end

  it 'si la cotización se armó y solo dijo el precio, avisa que ya va' do
    run = runner('¿me lo cotizas?')
    allow(run).to receive(:quoted_now?).and_return(true)
    allow(run.config.function).to receive(:quote_mode).and_return('send')
    expect(run.send(:say_quote, 'Cuesta $990 más IVA. ¿Algo más?')).to eq('Cuesta $990 más IVA. Te mando tu cotización por aquí. ¿Algo más?')
  end
end
