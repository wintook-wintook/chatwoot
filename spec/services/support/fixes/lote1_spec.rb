require 'rails_helper'

# docs/agente_soporte_plan.md §10.2 F20: el lote 1 de «Arreglar» (A1–A5). Cada uno: quién puede, ya arreglado, aplica
# y la revisión deja de verlo. A6 está en own_email_notices_spec.rb.
RSpec.describe 'Agente de soporte · Arreglar lote 1 (F20)' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas') }

  def grant_for(user) = Access::Grant.for(account.account_users.find_by(user: user))
  def build(key, params, user = admin) = Support::Fixes.build(key, account: account, user: user, grant: grant_for(user), params: params)

  describe 'A1 reenviar la invitación' do
    let(:pending) { create(:user, account: account, role: :agent).tap { |user| user.update_columns(confirmed_at: nil) } } # rubocop:disable Rails/SkipsModelValidations

    before { allow(Support::Checks::System).to receive(:mail_down?).and_return(false) }

    it 'solo el Administrador; la manda y no se ofrece otra vez enseguida' do
      pending.update_columns(confirmation_sent_at: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      expect(build(:resend_invitation, { 'user_id' => pending.id }, agent).allowed?).to be(false)

      fix = build(:resend_invitation, { 'user_id' => pending.id })
      expect([fix.allowed?, fix.needed?]).to eq([true, true])
      expect { fix.apply! }.to have_enqueued_job(ActionMailer::MailDeliveryJob).with('Devise::Mailer', 'confirmation_instructions', any_args)
      expect(fix.needed?).to be(false)
    end

    it 'con los correos del sistema caídos no se ofrece (no le llegaría)' do
      allow(Support::Checks::System).to receive(:mail_down?).and_return(true)
      expect(build(:resend_invitation, { 'user_id' => pending.id }).blocker).to include('no le llegaría')
    end
  end

  describe 'A2 reintentar mensajes' do
    let(:wa_inbox) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
    let(:conversation) { create(:conversation, account: account, inbox: wa_inbox) }

    def failed(error)
      create(:message, account: account, inbox: wa_inbox, conversation: conversation, message_type: :outgoing,
                       status: :failed, content: 'Te mando la cotización', content_attributes: { external_error: error })
    end

    it 'la revisión lo ofrece solo si fue algo pasajero' do
      check = Support::Checks::Messages.new(account: account, user: admin, grant: grant_for(admin))
      failed('131056: Pair rate limit hit')
      expect(check.call.findings.first.fix).to include('key' => 'retry_messages')

      Message.where(account_id: account.id).delete_all # nunca todos: test puede apuntar a la base de desarrollo
      failed('131047: Re-engagement message')
      expect(check.call.findings.first.fix).to be_nil
    end

    it 'los vuelve a mandar con el mismo texto; quien no ve la conversación no puede' do
      message = failed('131056: Pair rate limit hit')
      expect(build(:retry_messages, { 'message_ids' => [message.id] }, agent).allowed?).to be(false)

      fix = build(:retry_messages, { 'message_ids' => [message.id] })
      expect(fix.preview[:what]).to include('«Te mando la cotización»')
      expect { fix.apply! }.to have_enqueued_job(SendReplyJob).with(message.id)
      expect(message.reload).to have_attributes(status: 'sent', content: 'Te mando la cotización')
      expect(message.content_attributes).not_to have_key('external_error')
      expect(fix.needed?).to be(false)
    end
  end

  describe 'A3 conocimiento' do
    before { create(:integrations_hook, :openai, account: account) }

    it 'vuelve a sincronizar el Doc que falló; sin OpenAI no se puede' do
      source = create(:knowledge_source, account: account, name: 'Manual', source_type: 'google_doc', sync_status: 'error')
      fix = build(:knowledge_resync, { 'source_id' => source.id })
      expect([fix.allowed?, fix.blocker, fix.needed?]).to eq([true, nil, true])
      expect { fix.apply! }.to have_enqueued_job(GoogleDocSyncJob)
      expect(source.reload.sync_status).to eq('syncing')
      expect(fix.needed?).to be(false)

      account.hooks.delete_all
      expect(build(:knowledge_resync, { 'source_id' => source.id }).blocker).to include('OpenAI')
    end

    it 'reintenta las respuestas predefinidas con falla' do
      canned = create(:canned_response, account: account, short_code: 'x')
      canned.update_columns(embedding_status: 'failed', embedding_error: 'Sin saldo') # rubocop:disable Rails/SkipsModelValidations
      allow_any_instance_of(CannedResponse).to receive(:sync_knowledge_embedding) # rubocop:disable RSpec/AnyInstance
      fix = build(:canned_retry, {})
      expect(fix.needed?).to be(true)
      fix.apply!
      expect(canned.reload.embedding_status).to eq('pending')
      expect(fix.needed?).to be(false)
    end
  end

  it 'A4 reacomoda el reparto de la bandeja; solo el Administrador' do
    inbox.update!(enable_auto_assignment: true)
    create(:inbox_member, inbox: inbox, user: agent)
    Redis::Alfred.delete(format(Redis::Alfred::ROUND_ROBIN_AGENTS, inbox_id: inbox.id))
    expect(build(:reset_assignment_queue, { 'inbox_id' => inbox.id }, agent).allowed?).to be(false)

    fix = build(:reset_assignment_queue, { 'inbox_id' => inbox.id })
    expect(fix.needed?).to be(true)
    fix.apply!
    expect(fix.needed?).to be(false)
  end

  it 'A5 activa la encuesta de la bandeja y guarda cómo estaba' do
    fix = build(:enable_csat, { 'inbox_id' => inbox.id })
    expect([fix.allowed?, fix.needed?, fix.reversible?]).to eq([true, true, true])
    expect(fix.apply!).to eq(before: { 'csat_survey_enabled' => false }, after: { 'csat_survey_enabled' => true })
    expect(inbox.reload.csat_survey_enabled).to be(true)
    expect(fix.needed?).to be(false)

    fix.undo!(before: { 'csat_survey_enabled' => false }, after: { 'csat_survey_enabled' => true })
    expect(inbox.reload.csat_survey_enabled).to be(false)
  end

  it 'el botón dice su propio «hecho» y no deja usarlo si apareció un impedimento' do
    allow(Support::Checks::System).to receive(:mail_down?).and_return(false)
    pending = create(:user, account: account, role: :agent)
    pending.update_columns(confirmed_at: nil, confirmation_sent_at: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
    executor = Assistant::Executor.new(account: account, user: admin, grant: grant_for(admin), zone: Time.zone)
    ticket = lambda {
      Support::FixTicket.issue!(account: account, user: admin, fix: { 'key' => 'resend_invitation', 'params' => { 'user_id' => pending.id } })
    }

    expect(executor.call('support_fix', { 'ticket' => ticket.call })['label']).to include("invitación a #{pending.email}")

    pending.update_columns(confirmation_sent_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    allow(Support::Checks::System).to receive(:mail_down?).and_return(true)
    expect { executor.call('support_fix', { 'ticket' => ticket.call }) }.to raise_error(Assistant::Executor::Refused, /no le llegaría/)
  end
end
