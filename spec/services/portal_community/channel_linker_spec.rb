require 'rails_helper'

# docs/dali_soporte_canales_plan.md C1: quién escribe por un canal. Un error aquí enseña la cuenta de otro.
RSpec.describe PortalCommunity::ChannelLinker do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_telegram, account: account)) }
  let(:contact_inbox) { person('111') }

  before do
    stub_request(:any, /api.telegram.org/).to_return(status: 200, body: { result: { username: 'bot' } }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
  end

  def person(source_id, box = inbox, **contact)
    create(:contact_inbox, contact: create(:contact, account: account, **contact), inbox: box, source_id: source_id)
  end

  def new_code = described_class.code_in(described_class.issue(user))
  def redeem(code, who = contact_inbox) = described_class.new(who).redeem(code)
  def user_of(who) = SupportChannelLink.user_for(who)

  it 'solo el mensaje que es un código se toma como código' do
    text = described_class.issue(user)
    expect(described_class.code_in(" #{text.downcase} ")).to eq(text.delete('^A-Z0-9').delete_prefix('DALI'))
    ['dali campanas', 'Dali, no me llegan los correos', "mi código es #{text}", nil].each { |other| expect(described_class.code_in(other)).to be_nil }
  end

  it 'vincula a quien lo mandó y a nadie más; el código no sirve dos veces' do
    code = new_code
    other = person('222')
    expect(redeem(code)).to eq(:ok)
    expect(redeem(code, other)).to eq(:wrong)
    expect([user_of(contact_inbox), user_of(other)]).to eq([user, nil])
  end

  it 'un código vencido no sirve, y pedir otro anula el anterior' do
    first = new_code
    second = new_code
    expect(redeem(first)).to eq(:wrong)
    Redis::Alfred.delete("portal_community:channel_link:code:#{Digest::SHA256.hexdigest(second)}") # lo que hace Redis a los 10 min
    expect(redeem(second)).to eq(:wrong)
    expect(user_of(contact_inbox)).to be_nil
  end

  it 'el código vence a los 10 minutos y en Redis no se guarda tal cual' do
    code = new_code
    key = "portal_community:channel_link:code:#{Digest::SHA256.hexdigest(code)}"
    expect($alfred.with { |conn| conn.ttl(key) }).to be_between(590, 600) # rubocop:disable Style/GlobalVars
    expect(Redis::Alfred.exists?("portal_community:channel_link:code:#{code}")).to be_in([false, 0])
  end

  it 'tras 5 códigos malos ese contacto espera, aunque mande uno bueno; los demás no' do
    5.times { expect(redeem('ZZZZZZZZ')).to eq(:wrong) }
    code = new_code
    expect(redeem(code)).to eq(:too_many)
    expect(redeem(code, person('222'))).to eq(:ok)
  end

  it 'no da más de 10 códigos por hora' do
    codes = Array.new(11) { described_class.issue(user) }
    expect(codes.first(10)).to all(be_present)
    expect(codes.last).to be_nil
  end

  it 'en un grupo de WhatsApp no vincula y el código queda anulado: ya lo vieron todos' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    group = person('12036304@g.us', channel.inbox)
    code = new_code
    expect(redeem(code, group)).to eq(:group)
    expect(redeem(code)).to eq(:wrong)
    SupportChannelLink.create!(contact_inbox: group, user: user, source_id: group.source_id, last_used_at: Time.current)
    expect(user_of(group)).to be_nil
  end

  it 'por correo no se vincula: el remitente se puede falsificar' do
    mail = person('ana@example.com', create(:inbox, account: account, channel: create(:channel_email, account: account)))
    expect(redeem(new_code, mail)).to eq(:channel)
  end

  it 'al unir contactos no se hereda el acceso' do
    redeem(new_code)
    other = person('222')
    ContactMergeAction.new(account: account, base_contact: other.contact, mergee_contact: contact_inbox.contact).perform
    expect(other.contact.reload.contact_inboxes.count).to eq(2)
    expect([user_of(contact_inbox.reload), user_of(other.reload)]).to eq([user, nil])
  end

  it 'otro usuario en el mismo contacto reemplaza al anterior' do
    redeem(new_code)
    boss = create(:user, account: account)
    redeem(described_class.code_in(described_class.issue(boss)))
    expect(user_of(contact_inbox)).to eq(boss)
    expect(SupportChannelLink.where(revoked_at: nil).count).to eq(1)
  end

  it 'deja de valer al desvincular, a los 90 días sin uso, si cambia el número o si lo quitan de todas sus empresas' do
    redeem(new_code)
    link = SupportChannelLink.last
    travel_to(89.days.from_now) { expect(user_of(contact_inbox)).to eq(user) } # y el uso lo renueva
    travel_to(178.days.from_now) { expect(user_of(contact_inbox)).to eq(user) }
    travel_to(270.days.from_now) { expect(user_of(contact_inbox)).to be_nil }

    link.update!(last_used_at: Time.current)
    contact_inbox.update!(source_id: '999')
    expect(user_of(contact_inbox)).to be_nil

    contact_inbox.update!(source_id: '111')
    expect { link.revoke! }.to change { user_of(contact_inbox) }.from(user).to(nil)

    link.update!(revoked_at: nil)
    user.account_users.destroy_all
    expect(user_of(contact_inbox)).to be_nil
  end
end
