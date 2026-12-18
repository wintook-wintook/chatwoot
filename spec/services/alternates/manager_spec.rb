# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Alternates::Manager do
  let(:principal) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: principal, role: :administrator) }
  let(:seller_role) { AccessRole.for_account(principal).find { |role| role.key == 'seller' } }
  let(:seller) do
    create(:user, account: principal, role: :agent).tap do |user|
      principal.account_users.find_by(user_id: user.id).update!(access_role: seller_role)
    end
  end
  let(:manager) { described_class.new(principal, admin) }

  describe '#create!' do
    context 'with módulos y un rol cambiado en la principal' do
      let(:alternate) do
        seller_role.update!(actions: seller_role.actions.merge('export' => true))
        principal.update!(custom_attributes: { 'kontrolya' => { 'sector' => 'general', 'modules' => { 'workshop' => { 'enabled' => true } },
                                                                'module_codes' => [{ 'digest' => 'x' }] } })
        manager.create!(name: 'Demo taller', user_ids: [seller.id])
      end

      it 'queda ligada a la principal con sus topes' do
        expect(alternate.parent_account).to eq(principal)
        expect(alternate).to be_alternate
        expect(alternate.locale).to eq('es')
        expect(alternate.auto_resolve_duration).to eq(30)
        expect(alternate.limits).to include('inboxes' => 2, 'storage_gb' => 0.2)
      end

      it 'copia los módulos sin los códigos y no trae registro ni IA de cortesía propios' do
        expect(alternate.custom_attributes['kontrolya']['modules']).to eq('workshop' => { 'enabled' => true })
        expect(alternate.custom_attributes['kontrolya']).not_to have_key('module_codes')
        expect(alternate.custom_attributes.keys).not_to include('self_signup_at', 'ai_trial_until')
      end

      it 'copia los roles y cada quien entra con el rol que tiene en la principal' do
        expect(alternate.access_roles.find_by(key: 'seller').actions['export']).to be(true)
        expect(alternate.account_users.find_by(user_id: admin.id)).to be_administrator
        expect(alternate.account_users.find_by(user_id: seller.id).access_role.key).to eq('seller')
      end
    end

    it 'solo deja entrar a usuarios de la principal' do
      outsider = create(:user)
      alternate = manager.create!(name: 'Demo', user_ids: [outsider.id])

      expect(alternate.account_users.pluck(:user_id)).to eq([admin.id])
    end

    it 'no la crea quien no es Administrador de la principal' do
      expect { described_class.new(principal, seller).create!(name: 'Demo') }.to raise_error(Alternates::Error)
    end

    it 'no la crea un usuario sin confirmar su correo' do
      admin.update_columns(confirmed_at: nil) # rubocop:disable Rails/SkipsModelValidations

      expect { manager.create!(name: 'Demo') }.to raise_error(Alternates::Error, I18n.t('alternates.errors.unconfirmed'))
    end

    it 'una alterna no tiene sus propias alternas' do
      alternate = manager.create!(name: 'Demo')

      expect(described_class.can_manage?(alternate, admin)).to be(false)
    end
  end

  describe 'usuarios de la alterna' do
    let!(:alternate) { manager.create!(name: 'Demo', user_ids: [seller.id]) }

    it 'dentro de la alterna nadie invita, ni su Administrador' do
      other = create(:user, account: principal)
      record = alternate.account_users.new(user: other, role: :agent)

      expect(record).not_to be_valid
    end

    it 'el Administrador cambia quién entra' do
      manager.update!(alternate, user_ids: [])

      expect(alternate.account_users.pluck(:user_id)).to eq([admin.id])
    end

    it 'quien sale de la principal sale de sus alternas' do
      principal.account_users.find_by(user_id: seller.id).destroy!

      expect(alternate.account_users.exists?(user_id: seller.id)).to be(false)
    end
  end

  describe 'entrar con un rol' do
    let!(:alternate) { manager.create!(name: 'Demo', user_ids: [seller.id]) }

    it 'quien no es Administrador escoge un rol, pero no Administrador' do
      Alternates::Membership.enter!(alternate, seller, 'technician')

      account_user = alternate.account_users.find_by(user_id: seller.id)
      expect(account_user).to be_agent
      expect(account_user.access_role.key).to eq('technician')
      expect { Alternates::Membership.enter!(alternate, seller, 'administrator') }.to raise_error(Alternates::Error)
    end

    it 'el Administrador de la principal puede probar otro rol y regresar a Administrador' do
      Alternates::Membership.enter!(alternate, admin, 'seller')
      expect(Alternates.status(alternate, admin)[:role]).to eq('seller')

      Alternates::Membership.enter!(alternate, admin, 'administrator')
      expect(alternate.account_users.find_by(user_id: admin.id)).to be_administrator
    end
  end

  describe '#destroy!' do
    let!(:alternate) { manager.create!(name: 'Demo taller') }

    it 'pide el nombre para borrarla' do
      expect { manager.destroy!(alternate, confirm_name: 'otra') }.to raise_error(Alternates::Error)
      expect { manager.destroy!(alternate, confirm_name: 'demo taller') }.to have_enqueued_job(DeleteObjectJob)
    end
  end
end
