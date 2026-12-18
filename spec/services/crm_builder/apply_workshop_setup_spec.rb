# frozen_string_literal: true

require 'rails_helper'

# 2026-12-17: en el Constructor, prender el Taller lo deja activo («Servicio en taller» y la mano de obra) y deshacer lo regresa.
RSpec.describe CrmBuilder::Apply do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:modules) { Kontrolya::Modules.new(account) }

  def draft(changes)
    blueprint = AccountBlueprint.draft_for(account, admin)
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, changes))
    blueprint
  end

  def areas(changes) = CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account).call, draft(changes).data).changes.pluck('area')

  def undo! = CrmBuilder::Undo.new(AccountBlueprint.last_built(account)).call

  context 'with el módulo apagado' do
    before { modules.set_enabled!('workshop', false) }

    it 'prende, activa y agrega la plantilla; no duplica el proceso que proponga Dali' do
      plan = { 'modules' => { 'workshop' => true }, 'equipment_types' => ['vehicle'],
               'case_types' => [{ 'name' => 'Servicio en Taller', 'case_class' => 'work_order', 'stages' => %w[Uno Dos] }] }
      expect(areas(plan)).to eq(%w[modules workshop_setup equipment_types])
      next_draft = described_class.new(draft({}), admin).call
      expect(Workshop::Setup.status(account.reload)).to eq('active' => true, 'equipment_types' => 1)
      expect(Workshop::Setup.active?(account)).to be(true)
      expect(CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account).call, next_draft.data).changes).to be_empty
    end

    it 'deshacer quita lo que creó y vuelve a apagar el módulo' do
      described_class.new(draft('modules' => { 'workshop' => true }), admin).call
      undo!
      expect(account.reload.case_types.where(name: Workshop::Setup::TYPE_NAME)).to be_empty
      expect(account.catalog_items.where(name: Workshop::Setup::LABOR)).to be_empty
      expect(account.capability?(:workshop)).to be(false)
    end

    it 'con órdenes solo retira el tipo, y al activar otra vez se usa el mismo' do
      described_class.new(draft('modules' => { 'workshop' => true }), admin).call
      type = Workshop::Setup.case_type_for(account.reload)
      CaseTicket.create!(account: account, contact: create(:contact, account: account), case_type: type, title: 'Versa')
      undo!
      expect(type.reload.retired_at).to be_present
      expect(Workshop::Setup.new(account).call).to include(case_type: type, activated: true)
      expect(type.reload.retired_at).to be_nil
    end
  end

  context 'when Dali lo explica sin pasarlo al plano' do
    def plan_after(text)
      blueprint = AccountBlueprint.fresh(account.reload, admin)
      chat = CrmBuilder::Chat.new(blueprint)
      allow(chat).to receive(:run).and_return('Al construir se prende el Taller.')
      chat.reply(text)
      blueprint.reload.data.slice('modules', 'workshop_setup')
    end

    it 'si pidió prenderlo queda en el plano; si pregunta cómo o dice que no, no' do
      modules.set_enabled!('workshop', false)
      expect(plan_after('Reparo celulares, quiero prender el taller').dig('modules', 'workshop')).to be(true)
      expect(plan_after('¿Cómo prendo el taller?').dig('modules', 'workshop')).to be(false)
      expect(plan_after('No quiero activar el taller').dig('modules', 'workshop')).to be(false)
      modules.set_enabled!('workshop', true)
      expect(plan_after('Activa el módulo de taller')['workshop_setup']).to be(true)
    end
  end

  context 'with el módulo ya prendido sin activar' do
    before { modules.set_enabled!('workshop', true) }

    it 'no lo activa solo; sí si se pide o con un tipo de equipo nuevo' do
      expect(areas({})).to be_empty
      expect(areas('workshop_setup' => true)).to eq(%w[workshop_setup])
      expect(areas('workshop_setup' => false, 'equipment_types' => ['computer'])).to eq(%w[workshop_setup equipment_types])
      expect(areas('equipment_types' => [], 'workshop_setup' => true, 'modules_off' => ['workshop'])).to eq(%w[modules])
    end
  end
end
