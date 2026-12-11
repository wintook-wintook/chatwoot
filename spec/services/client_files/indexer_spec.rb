# frozen_string_literal: true

require 'rails_helper'

# Expediente del cliente — qué entra solo y a dónde (ClientFiles::Indexer, ::Hook, ::Linker, ::Backfill).
RSpec.describe ClientFiles::Indexer do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:org) { account.organizations.create!(name: 'Acme') }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez', organization: org) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }

  def message_with(file_type:, asset:, type: 'image/png', **attrs)
    message = create(:message, account: account, conversation: conversation, inbox: conversation.inbox, **attrs)
    attachment = message.attachments.new(account_id: account.id, file_type: file_type)
    attachment.file.attach(io: Rails.root.join("spec/assets/#{asset}").open, filename: asset, content_type: type)
    attachment.save!
    attachment
  end

  def index(attachment, **opts) = described_class.new(attachment.file.attachment, **opts).call

  it 'mete lo que manda el cliente (imagen o documento) con su contacto, organización y caso' do
    ticket = CaseTicket.create!(account: account, title: 'Falla', contact: contact, conversation: conversation)
    file = index(message_with(file_type: :file, asset: 'sample.pdf', type: 'application/pdf', message_type: :incoming, sender: contact))
    expect(file).to have_attributes(source: 'conversation', direction: 'client', contact_id: contact.id, organization_id: org.id,
                                    case_ticket_id: ticket.id, conversation_id: conversation.id, name: 'sample.pdf', sender_contact_id: contact.id)
  end

  it 'lo que manda una persona del equipo entra como nuestro; lo de un bot o una campaña, no' do
    ours = index(message_with(file_type: :image, asset: 'avatar.png', message_type: :outgoing, sender: user))
    expect(ours).to have_attributes(direction: 'team', user_id: user.id)
    bot = message_with(file_type: :file, asset: 'sample.pdf', type: 'application/pdf', message_type: :outgoing,
                       sender: create(:agent_bot, account: account))
    expect(index(bot)).to be_nil
  end

  it 'los audios no entran solos, pero sí con «Guardar en el expediente»' do
    audio = message_with(file_type: :audio, asset: 'sample.mp3', type: 'audio/mpeg', message_type: :incoming, sender: contact)
    expect(index(audio)).to be_nil
    expect(index(audio, force: true)).to have_attributes(source: 'conversation', direction: 'client')
  end

  it 'el mismo archivo del mismo cliente no se repite; si el nuevo trae caso, se le pone' do
    first = index(message_with(file_type: :image, asset: 'avatar.png', message_type: :incoming, sender: contact))
    ticket = CaseTicket.create!(account: account, title: 'Otra', contact: contact)
    ticket.update_columns(conversation_id: conversation.id) # rubocop:disable Rails/SkipsModelValidations
    again = index(message_with(file_type: :image, asset: 'avatar.png', message_type: :incoming, sender: contact))
    expect(again.id).to eq(first.id)
    expect(account.client_files.count).to eq(1)
    expect(first.reload.case_ticket_id).to eq(ticket.id)
  end

  it 'si la conversación se liga después a un caso, sus archivos pasan a ese caso' do
    file = index(message_with(file_type: :image, asset: 'avatar.png', message_type: :incoming, sender: contact))
    expect(file.case_ticket_id).to be_nil
    ticket = CaseTicket.create!(account: account, title: 'Nuevo', contact: contact, conversation: conversation)
    expect(file.reload.case_ticket_id).to eq(ticket.id)
  end

  it 'lo que sube el cliente en una tarea de su portal entra a su caso' do
    ticket = CaseTicket.create!(account: account, title: 'Alta', contact: contact)
    task = ticket.case_tasks.create!(account: account, title: 'Manda tu INE', audience: :client)
    upload = Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/sample.pdf'), 'application/pdf')
    entry = ClientTasks::Recorder.new(task, contact: contact).attach(upload, 'Aquí va')
    file = described_class.new(entry.file.attachment).call
    expect(file).to have_attributes(source: 'portal_task', direction: 'client', case_ticket_id: ticket.id, sender_contact_id: contact.id)
  end

  it 'al adjuntar se encola solo, y si se borra el archivo de origen sale del expediente' do
    attachment = nil
    expect { attachment = message_with(file_type: :image, asset: 'avatar.png', message_type: :incoming, sender: contact) }
      .to have_enqueued_job(ClientFiles::IndexJob)
    index(attachment)
    expect { attachment.file.purge }.to change(account.client_files, :count).by(-1)
  end

  it 'la carga inicial mete lo que ya había sin repetir' do
    message_with(file_type: :image, asset: 'avatar.png', message_type: :incoming, sender: contact)
    message_with(file_type: :file, asset: 'sample.pdf', type: 'application/pdf', message_type: :incoming, sender: contact)
    expect(ClientFiles::Backfill.new(account).call).to eq(2)
    expect(ClientFiles::Backfill.new(account).call).to eq(0)
  end
end
