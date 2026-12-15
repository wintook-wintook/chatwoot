# frozen_string_literal: true

require 'rails_helper'

# Plan-Constructor-CRM (2026-12-09) — las piezas de catálogo y el ejemplo: plano, antes y después, «Construir» y «Deshacer».
RSpec.describe CrmBuilder::Extras do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:blueprint) { AccountBlueprint.draft_for(account, admin) }
  let(:plan) do
    { 'case_types' => [{ 'name' => 'Ventas', 'case_class' => 'commercial', 'stages' => %w[Nuevo Cotizado Negociación] }],
      'products' => [{ 'name' => 'Corte de cabello', 'kind' => 'service', 'price' => 250, 'minutes' => 45 },
                     { 'name' => 'Shampoo', 'kind' => 'product', 'price' => 'x' }],
      'canned_responses' => [{ 'question' => '¿Qué formas de pago aceptan?', 'answer' => 'Efectivo, tarjeta y transferencia.' }],
      'labels' => ['Cliente VIP', 'mayoreo'],
      'contract_types' => [{ 'name' => 'Póliza mensual', 'every' => 1, 'unit' => 'month', 'term_months' => 12 }],
      'obligation_types' => %w[isr_iva nada],
      'contact_fields' => [{ 'name' => 'Cumpleaños', 'type' => 'date' },
                           { 'name' => 'Cómo nos conoció', 'type' => 'list', 'values' => %w[Facebook Amigo] }],
      'teams' => ['Ventas'],
      'file_categories' => %w[Constancia Contrato], # Contrato ya viene de base
      'email_signatures' => [{ 'name' => 'Ventas', 'person' => 'Ana López', 'phone' => '81 1234 5678' }],
      'campaigns' => [{ 'name' => 'Promo de diciembre', 'kind' => 'offer', 'what' => '2x1 en cortes' }],
      'examples' => true }
  end

  def changes = CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account.reload).call, blueprint.reload.data).changes

  before { blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, plan)) }

  it 'el plano se limpia: precios válidos, etiquetas con guiones y obligaciones que existen' do
    data = blueprint.reload.data
    expect(data['products'].last).to eq('name' => 'Shampoo', 'kind' => 'product', 'price' => 0)
    expect(data['labels']).to eq(%w[cliente-vip mayoreo])
    expect(data['obligation_types']).to eq(['isr_iva'])
    expect(data['contact_fields'].last).to include('type' => 'list', 'values' => %w[Facebook Amigo])
    expect(data['examples']).to be(true)
  end

  it 'el antes y el después: cada pieza, el módulo que hace falta y el ejemplo al final' do
    list = changes
    expect(list.select { |c| c['area'] == 'extras' }.pluck('piece').uniq)
      .to match_array(%w[products canned_responses labels contract_types obligation_types contact_fields teams file_categories
                         email_signatures campaigns])
    expect(list.select { |c| c['piece'] == 'file_categories' }.pluck('row')).to eq(['Constancia'])
    expect(described_class.required_modules(CrmBuilder::Snapshot.new(account).call, blueprint.reload.data)).to eq('accounting_office' => true)
    expect(list.last['area']).to eq('examples')
    expect(list.find { |c| c['piece'] == 'products' }['label']).to eq('Servicio «Corte de cabello» a $250.00 de 45 min')
  end

  describe 'al construir' do
    before { CrmBuilder::Apply.new(blueprint.reload, admin).call }

    it 'crea productos, respuestas, etiquetas y contratos' do
      expect(blueprint.reload.result['skipped']).to eq([])
      expect(account.catalog_items.find_by(name: 'Corte de cabello')).to have_attributes(kind: 'service', duration_minutes: 45)
      expect(CannedResponse.where(account_id: account.id).pluck(:short_code)).to eq(['¿Qué formas de pago aceptan?'])
      expect(account.labels.pluck(:title)).to contain_exactly('cliente-vip', 'mayoreo')
      expect(ContractType.find_by(account_id: account.id, name: 'Póliza mensual')).to have_attributes(default_unit: 'month')
    end

    it 'crea obligaciones, datos del contacto, equipos y la campaña en borrador' do
      expect(ObligationType.where(account_id: account.id).pluck(:preset)).to eq(['isr_iva'])
      expect(account.custom_attribute_definitions.contact_attribute.pluck(:attribute_display_name)).to contain_exactly('Cumpleaños',
                                                                                                                       'Cómo nos conoció')
      expect(account.teams.pluck(:name).map(&:downcase)).to eq(['ventas'])
      expect(account.crm_lookups.file_category.pluck(:name)).to include('Constancia', 'Contrato', 'Factura')
      campaign = account.tracking_campaigns.find_by(name: 'Promo de diciembre')
      expect(campaign).to have_attributes(status: 'saved')
      expect(campaign.brief).to include('kind' => 'offer', 'offer_what' => '2x1 en cortes')
    end

    it 'deja el ejemplo con su caso y ya no hay nada que construir' do
      example = account.contacts.find_by(name: 'Cliente de ejemplo')
      expect(example.organization.name).to eq('Empresa de ejemplo')
      expect(account.case_tickets.find_by(contact_id: example.id)).to have_attributes(title: 'Ejemplo: Corte de cabello', assignee_id: admin.id)
      expect(changes.reject { |c| c['area'] == 'modules' }).to eq([])
    end

    it '«Deshacer» lo quita todo, el ejemplo también' do
      report = CrmBuilder::Undo.new(blueprint.reload).call
      expect(report['kept']).to eq([])
      expect(account.catalog_items.count + account.labels.count + account.teams.count + account.tracking_campaigns.count).to eq(0)
      expect(account.contacts.exists?(name: 'Cliente de ejemplo')).to be(false)
      expect(account.crm_lookups.file_category.pluck(:name)).not_to include('Constancia')
      expect(CannedResponse.where(account_id: account.id).count + ObligationType.where(account_id: account.id).count).to eq(0)
    end
  end

  it 'deshacer no borra lo que ya se usó: el producto cotizado se desactiva' do
    CrmBuilder::Apply.new(blueprint.reload, admin).call
    item = account.catalog_items.find_by(name: 'Shampoo')
    allow_any_instance_of(CatalogItem).to receive(:destroy!).and_raise(ActiveRecord::InvalidForeignKey) # rubocop:disable RSpec/AnyInstance
    report = CrmBuilder::Undo.new(blueprint.reload).call
    expect(report['kept']).to include('producto o servicio «Shampoo» (ya se usó: se desactivó)')
    expect(item.reload.active).to be(false)
  end
end
