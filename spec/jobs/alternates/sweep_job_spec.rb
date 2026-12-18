# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Alternates::SweepJob do
  let(:principal) { create(:account) }
  let(:admin) { create(:user, account: principal, role: :administrator) }
  let(:alternate) { Alternates::Manager.new(principal, admin).create!(name: 'Demo') }

  def used_days_ago(days)
    data = Alternates.meta(alternate).merge('used_at' => days.days.ago.iso8601)
    alternate.update_columns(custom_attributes: alternate.custom_attributes.merge('alternate' => data)) # rubocop:disable Rails/SkipsModelValidations
  end

  it 'no hace nada si se usó hace menos de 30 días' do
    used_days_ago(10)

    expect { described_class.perform_now }.not_to have_enqueued_job
  end

  it 'a los 30 días avisa una sola vez' do
    used_days_ago(31)

    expect { described_class.perform_now }.to have_enqueued_mail(AlternateAccountMailer, :warning).exactly(:once)
    expect(Alternates.meta(alternate.reload)['warned_at']).to be_present
    expect { described_class.perform_now }.not_to have_enqueued_mail(AlternateAccountMailer, :warning)
  end

  it 'a los 45 días la borra' do
    used_days_ago(46)

    expect { described_class.perform_now }.to have_enqueued_job(DeleteObjectJob).with(alternate)
  end

  it 'si alguien entra, el aviso se quita' do
    used_days_ago(31)
    described_class.perform_now
    Alternates.touch!(alternate.reload)

    expect(Alternates.meta(alternate.reload)).not_to have_key('warned_at')
  end

  it 'borra la que se quedó sin principal' do
    alternate.update_columns(parent_account_id: nil) # rubocop:disable Rails/SkipsModelValidations

    expect { described_class.perform_now }.to have_enqueued_job(DeleteObjectJob).with(alternate)
  end

  it 'la limpieza de cuentas sin confirmar no la toca' do
    used_days_ago(1)
    alternate.update_columns(created_at: 10.days.ago) # rubocop:disable Rails/SkipsModelValidations

    expect { Accounts::UnconfirmedCleanupJob.perform_now }.not_to have_enqueued_job
    expect(Account.exists?(alternate.id)).to be(true)
  end
end
