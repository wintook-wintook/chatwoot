# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AlternateAccountMailer do
  let(:principal) { create(:account, name: 'Taller Pérez', locale: 'es') }
  let(:admin) { create(:user, account: principal, role: :administrator) }
  let(:alternate) { Alternates::Manager.new(principal, admin).create!(name: 'Demo') }

  it 'avisa en el idioma de la cuenta cuántos días le quedan' do
    mail = described_class.with(user: admin, account: alternate, days_left: 15, idle_days: 30).warning

    expect(mail.to).to eq([admin.email])
    expect(mail.subject).to eq('La cuenta alterna «Demo» se borrará en 15 días')
    expect(mail.body.encoded).to include('Taller Pérez')
  end
end
