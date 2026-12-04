# frozen_string_literal: true

require 'rails_helper'

# Limpieza de cuentas sin confirmar (2026-12-04): solo las registradas desde fuera; aviso al día 5, borrado al 7.
RSpec.describe Accounts::UnconfirmedCleanupJob do
  include ActiveJob::TestHelper

  def signup_account(age, confirmed: false, self_signup: true)
    account = create(:account, created_at: age.ago)
    account.update_columns(custom_attributes: { 'self_signup_at' => age.ago.iso8601 }) if self_signup # rubocop:disable Rails/SkipsModelValidations
    user = create(:user, account: account)
    user.update_columns(confirmed_at: nil) unless confirmed # rubocop:disable Rails/SkipsModelValidations
    [account, user]
  end

  it 'al día 5 avisa una sola vez; al día 7 borra la cuenta y su usuario' do
    warned, = signup_account(6.days)
    expect { described_class.perform_now }.to have_enqueued_mail(UnconfirmedAccountMailer, :warning)
    expect(warned.reload.custom_attributes['unconfirmed_warned_at']).to be_present
    expect { described_class.perform_now }.not_to have_enqueued_mail(UnconfirmedAccountMailer, :warning)

    old, user = signup_account(8.days)
    described_class.perform_now
    expect(Account.exists?(old.id)).to be(false)
    expect(User.exists?(user.id)).to be(false)
    expect(Account.exists?(warned.id)).to be(true)
  end

  it 'no toca las que no son registro desde fuera ni las que tienen un usuario confirmado' do
    inside, = signup_account(10.days, self_signup: false)
    confirmed, = signup_account(10.days, confirmed: true)
    described_class.perform_now
    expect(Account.exists?(inside.id)).to be(true)
    expect(Account.exists?(confirmed.id)).to be(true)
  end

  it 'el correo trae la liga para confirmar y cuántos días faltan' do
    account, user = signup_account(5.days + 1.hour)
    mail = UnconfirmedAccountMailer.with(user: user, account: account, days_left: 2).warning
    expect(mail.to).to eq([user.email])
    expect(mail.subject).to include('2 días')
    expect(mail.body.encoded).to include('auth/confirmation')
  end
end
