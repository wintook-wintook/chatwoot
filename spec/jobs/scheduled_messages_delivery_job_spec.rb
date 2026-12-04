# frozen_string_literal: true

require 'rails_helper'

# fix/mensajes_programados — el job que corre cada minuto.
RSpec.describe ScheduledMessagesDeliveryJob do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: create(:inbox, account: account)) }

  def programado(scheduled_at, extra = {})
    ScheduledMessage.create!({ account: account, conversation: conversation, user: user, content: 'Hola',
                               scheduled_at: scheduled_at }.merge(extra))
  end

  it 'entrega lo que ya venció y deja lo que aún no' do
    vencido = programado(1.minute.ago)
    futuro = programado(1.hour.from_now)

    described_class.perform_now

    expect(vencido.reload.sent).to be(true)
    expect(futuro.reload.sent).to be(false)
  end

  it 'no entrega una plantilla en una bandeja que no las soporta' do
    plantilla = programado(1.minute.ago, is_template: true, template_name: 'pago', template_language: 'es_MX', template_category: 'UTILITY')

    described_class.perform_now

    expect(plantilla.reload.sent).to be(false)
  end

  # 2026-12-04: dos corridas encimadas no lo mandan dos veces.
  it 'no lo manda si otra corrida ya lo apartó' do
    stale = ScheduledMessage.find(programado(1.minute.ago).id) # lo que cargó esta corrida
    ScheduledMessage.where(id: stale.id).update_all(sent: true) # rubocop:disable Rails/SkipsModelValidations

    expect { described_class.new.send(:deliver_one, stale) }.not_to change(Message, :count)
  end

  it 'si la entrega falla lo suelta para reintentarlo' do
    programado(1.minute.ago)
    allow_any_instance_of(ScheduledMessage).to receive(:deliver!).and_return(nil) # rubocop:disable RSpec/AnyInstance

    described_class.perform_now

    expect(ScheduledMessage.last.sent).to be(false)
  end
end
