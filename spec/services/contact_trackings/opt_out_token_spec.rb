# frozen_string_literal: true

require 'rails_helper'

# Baja — liga corta «<id>-<firma>» (antes un signed_id larguísimo); la de los correos viejos sigue sirviendo y el pie
# va como liga con texto.
RSpec.describe ContactTrackings::OptOut do
  let(:contact) { create(:contact) }

  it 'el token corto lleva el contacto y su firma; alterado no vale' do
    token = described_class.token(contact)
    expect(token).to match(/\A#{contact.id}-\h{12}\z/)
    expect(described_class.contact_for(token)).to eq(contact)
    expect(described_class.contact_for("#{contact.id + 1}-#{token.split('-').last}")).to be_nil
    expect(described_class.contact_for("#{contact.id}-000000000000")).to be_nil
  end

  it 'la liga de antes (signed_id) sigue sirviendo' do
    expect(described_class.contact_for(contact.signed_id(purpose: :opt_out))).to eq(contact)
  end

  it 'el pie del correo es una liga «Darse de baja» con la dirección corta' do
    contact.account.update!(locale: 'es')
    tracking = create(:contact_tracking, contact: contact, account: contact.account)
    footer = ContactTrackings::Signature.opt_out_footer(tracking)
    expect(footer).to match(%r{\[Darse de baja\]\(.*/baja/#{contact.id}-\h{12}\)\z})
  end
end
