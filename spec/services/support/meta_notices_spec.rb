require 'rails_helper'

# W2 (docs/dali_terceros_y_correo_plan.md §8): lo que Meta avisó de la cuenta de WhatsApp.
RSpec.describe Support::MetaNotices do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false).tap do |item|
      item.update_columns(provider_config: item.provider_config.merge('business_account_id' => 'waba9')) # rubocop:disable Rails/SkipsModelValidations
    end
  end
  let(:number) { channel.phone_number.delete('+') }

  before { channel }

  def notify(field, value, waba: 'waba9', time: 2.days.ago.to_i)
    Webhooks::WhatsappEventsJob.perform_now({ object: 'whatsapp_business_account',
                                              entry: [{ id: waba, time: time, changes: [{ field: field, value: value }] }] }.with_indifferent_access)
  end

  def titles = described_class.new(channel).findings.map(&:title)

  it 'dice qué restringió Meta, cuándo y hasta cuándo; el aviso repetido no cuenta dos veces' do
    value = { event: 'ACCOUNT_RESTRICTION',
              restriction_info: [{ restriction_type: 'RESTRICTED_BIZ_INITIATED_MESSAGING', expiration: 3.days.from_now.to_i }] }
    2.times { notify('account_update', value) }
    expect(WhatsappAccountNotice.count).to eq(1)
    found = described_class.new(channel).findings.first
    expect(found).to have_attributes(status: 'warn', title: start_with('Meta restringió la cuenta de WhatsApp ('),
                                     detail: start_with('No puede iniciar conversaciones con clientes (hasta el'))
  end

  it 'suspensión, reactivación, nombre rechazado y categoría de plantilla' do
    notify('account_update', { event: 'DISABLED_UPDATE', ban_info: { waba_ban_state: 'DISABLE', waba_ban_date: 'x' } }, time: 5.days.ago.to_i)
    notify('account_update', { event: 'DISABLED_UPDATE', ban_info: { waba_ban_state: 'REINSTATE' } }, time: 4.days.ago.to_i)
    notify('phone_number_name_update', { display_phone_number: number, decision: 'REJECTED', requested_verified_name: 'Ana',
                                         rejection_reason: 'NAME_INDIVIDUAL_ISSUE' }, time: 3.days.ago.to_i)
    expect(titles).to match([/rechazó el nombre/, /reactivó/, /suspendió/])
    expect(described_class.new(channel).findings.first.detail).to eq('Nombre: «Ana». Motivo: parece el nombre de una persona.')
    notify('template_category_update', { message_template_name: 'promo', previous_category: 'UTILITY', new_category: 'MARKETING' })
    expect(titles.first).to start_with('Meta cambió la categoría de la plantilla «promo» a MARKETING')
  end

  it 'no se guarda lo de una cuenta que no es de aquí, ni se dice lo de otro número o lo viejo' do
    notify('account_review_update', { decision: 'REJECTED' }, waba: 'otra')
    expect(WhatsappAccountNotice.count).to eq(0)
    notify('phone_number_name_update', { display_phone_number: '1999', decision: 'REJECTED' })
    notify('account_review_update', { decision: 'REJECTED' }, time: 40.days.ago.to_i)
    expect(titles).to eq([])
    WhatsappAccountNotice.update_all(occurred_at: 91.days.ago) # rubocop:disable Rails/SkipsModelValidations
    Support::ErrorEventsCleanupJob.perform_now
    expect(WhatsappAccountNotice.count).to eq(0)
  end
end
