# frozen_string_literal: true

# 2026-12-07 — Dali solo agrega; para quitar guía al Administrador; al regresar después de días empieza otra plática.
require 'rails_helper'

RSpec.describe AccountBlueprint do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }

  it 'si regresa después de 7 días, la plática vieja se guarda y empieza otra' do
    old = described_class.draft_for(account, admin)
    old.add_message('user', 'Vendo autos')
    expect(described_class.draft_for(account, admin)).to eq(old)

    travel_to(8.days.from_now) do
      fresh = described_class.draft_for(account, admin)
      expect(fresh).not_to eq(old)
      expect(fresh.messages).to be_empty
      expect(old.reload.status).to eq('archived')
    end
  end

  it 'un borrador sin plática no se guarda: se reemplaza' do
    empty = described_class.draft_for(account, admin)
    empty.archive!
    expect(described_class.exists?(empty.id)).to be(false)
  end

  it 'ver_guia da la guía completa para explicar cómo empezar a usar algo' do
    chat = CrmBuilder::Chat.new(described_class.draft_for(account, admin))
    expect(chat.send(:guide, 'tareas_cliente')).to include(titulo: 'Tareas con el cliente y su portal')
    expect(chat.send(:guide, 'inventada')).to have_key(:error)
  end
end
