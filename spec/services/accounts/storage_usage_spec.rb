# frozen_string_literal: true

require 'rails_helper'

# Almacenamiento por cuenta (2026-12-11): medición, límite, bloqueo de lo que sube el equipo (nunca lo del cliente),
# reglas en conversaciones y borrado de adjuntos viejos (apagado por omisión).
RSpec.describe Accounts::StorageUsage do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:png) { "\x89PNG\r\n\x1a\n#{"\x00" * 300}" }

  def message_with(file_name, bytes, type: :incoming, sender: conversation.contact)
    message = conversation.messages.new(account: account, inbox: conversation.inbox, message_type: type, content: 'x', sender: sender)
    message.attachments.new(account_id: account.id, file_type: :file,
                            file: { io: StringIO.new(bytes), filename: file_name, content_type: 'application/octet-stream' })
    message
  end

  it 'mide lo que guarda la cuenta, cada archivo una vez' do
    message_with('foto.png', png).save!
    usage = described_class.new(account).measure!
    expect(usage.used).to eq(png.bytesize)
    expect(usage.payload).to include(level: 'ok', limit: 5.gigabytes)
  end

  it 'al llegar al límite bloquea lo que manda el equipo, pero lo del cliente sigue entrando' do
    account.update!(limits: { 'storage_gb' => 0.000001 }) # ~1 KB
    account.update!(custom_attributes: account.custom_attributes.merge('storage_bytes' => 5000))

    outgoing = message_with('foto.png', png, type: :outgoing, sender: agent)
    expect(outgoing).not_to be_valid
    expect(outgoing.errors.full_messages.join).to include('límite').or include('limit')

    incoming = message_with('foto.png', png)
    expect(incoming.save).to be(true)
    expect(incoming.attachments.first.file).to be_attached
  end

  it 'del cliente: un programa no se guarda, el mensaje sí entra con el aviso' do
    message = message_with('factura.pdf', "MZ\x90\x00#{"\x00" * 200}")
    expect { message.save! }.not_to change(ActiveStorage::Blob, :count)
    attachment = message.attachments.reload.sole
    expect(attachment).to have_attributes(file_type: 'fallback')
    expect(attachment.fallback_title).to be_present
  end

  it 'borra adjuntos viejos solo si la empresa lo prendió' do
    message = message_with('foto.png', png)
    message.save!
    attachment = message.attachments.sole
    attachment.update_columns(created_at: 13.months.ago) # rubocop:disable Rails/SkipsModelValidations

    expect(Accounts::AttachmentRetention.new(account).call).to eq(0)
    account.update!(custom_attributes: account.custom_attributes.merge('attachment_retention_months' => 12))
    expect(Accounts::AttachmentRetention.new(account).call).to eq(1)
    expect(attachment.reload).to have_attributes(file_type: 'fallback')
    expect(attachment.file).not_to be_attached
  end

  # Tope por archivo de la cuenta (2026-12-16): lo del cliente que se pasa queda como aviso; la nota privada no
  # tiene tope de canal porque no sale al cliente.
  it 'lo del cliente que pasa el tope de la cuenta queda como aviso con ese tope' do
    account.update!(limits: { 'chat_file_mb' => 1 })
    message = message_with('foto.png', png + ("\x00" * 2.megabytes))
    message.save!
    expect(message.attachments.reload.sole).to have_attributes(file_type: 'fallback')
  end

  it 'el equipo sí sube hasta el tope de la cuenta y no más' do
    account.update!(limits: { 'chat_file_mb' => 1 })
    expect(message_with('foto.png', png, type: :outgoing, sender: agent)).to be_valid
    big = message_with('foto.png', png + ("\x00" * 2.megabytes), type: :outgoing, sender: agent)
    expect(big).not_to be_valid
    expect(big.errors.full_messages.join).to include('1 MB')
  end
end
