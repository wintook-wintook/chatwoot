# frozen_string_literal: true

require 'rails_helper'

# Academia (2026-12-16): cada quien ve solo los pasos de las pantallas que su rol puede abrir.
RSpec.describe Academy::Reach do
  let(:account) { create(:account) }

  def grant_for(key)
    role = key == 'administrator' ? nil : AccessRole.for_account(account).find { |r| r.key == key }
    Access::Grant.new(nil, role)
  end

  def visible(key) = Academy::Catalog.for(grant_for(key), account).to_h { |m| [m.key, m.steps.map(&:key)] }

  it 'el Administrador ve todos los pasos de todos los módulos' do
    expect(visible('administrator')).to eq(Academy::Catalog.modules.to_h { |m| [m.key, m.steps.map(&:key)] })
  end

  it 'al Distribuidor no le enseña lo que no abre (catálogos, contratos, cobranza, embudo, ruta…)' do
    seen = visible('distributor')
    expect(seen['cotizar']).to eq(%w[cotizacion practica_cotizacion enviar con_dali])
    expect(seen['ventas']).not_to include('embudo', 'dashboard')
    expect(seen['conversaciones']).not_to include('respuestas')
    # Un módulo que se queda sin pasos no sale, aunque la empresa lo tenga prendido.
    expect(seen.keys).not_to include('unidades', 'ruta', 'encuestas', 'agenda_avanzada')
  end

  it 'ningún paso que ve el Distribuidor lleva a una pantalla de su lista bloqueada' do
    pages = Academy::Catalog.for(grant_for('distributor'), account).flat_map(&:steps).filter_map { |s| s.screen || s.page }
    expect(pages.select { |page| Distributors.blocked_page?(page) }).to eq([])
  end

  it 'el Vendedor no ve lecciones de pantallas de un área que no tiene (Informes)' do
    expect(visible('seller')['ventas']).to eq(%w[camino oportunidades embudo presupuesto])
    expect(visible('seller')['cotizar']).to include('catalogo', 'contratos', 'cobranza')
  end

  it 'un ejercicio pide poder cambiar: el Supervisor ve Campañas pero no hace la práctica' do
    expect(visible('supervisor')['campanas']).to include('comunicar')
    expect(visible('supervisor')['campanas']).not_to include('practica_campana')
  end

  it 'si el Administrador cambia el rol, la capacitación cambia sola' do
    role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    role.update!(areas: role.areas.merge('reports' => 'view'))
    expect(visible('seller')['ventas']).to include('dashboard')
  end

  it 'ningún rol que no es Administrador ve pasos de Ajustes' do
    AccessRole::KEYS.each do |key|
      pages = Academy::Catalog.for(grant_for(key), account).flat_map(&:steps).filter_map { |s| s.screen || s.page }
      expect(pages.select { |page| described_class.area(page) == 'settings' }).to eq([]), key
    end
  end
end
