require 'rails_helper'

# docs/agente_soporte_plan.md F18 (encuestas): «no se mandó la encuesta».
RSpec.describe Support::Checks::Rules::Surveys do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas', csat_survey_enabled: false) }
  let(:contact) { create(:contact, account: account) }
  let(:check) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }

  def codes(report) = report.findings.map(&:code)

  describe 'de la conversación (CSAT)' do
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

    it 'sin resolver, la bandeja sin CSAT, y la que sí salió' do
      expect(codes(check.call(conversation: conversation.display_id))).to eq(['rules.surveys.csat_not_resolved'])

      conversation.update!(status: :resolved)
      expect(check.call(conversation: conversation.display_id).findings.first)
        .to have_attributes(code: 'rules.surveys.csat_off', where: 'Ajustes › Bandejas › «Ventas» › Configuración')

      conversation.messages.create!(account: account, inbox: inbox, message_type: :template, content_type: :input_csat,
                                    content: '¿Cómo te atendimos?')
      expect(check.call(conversation: "##{conversation.display_id}").findings.first)
        .to have_attributes(code: 'rules.surveys.csat_sent', detail: 'Todavía no la contesta.')
    end
  end

  describe 'del caso' do
    let(:soporte) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
    let(:ticket) { CaseTicket.create!(account: account, title: 'No imprime', contact: contact, case_type: soporte) }

    it 'abierto, el tipo que no la pide y la que ya se pidió' do
      allow_any_instance_of(Account).to receive(:capability?).with(:case_survey).and_return(true) # rubocop:disable RSpec/AnyInstance
      allow_any_instance_of(Account).to receive(:capability?).with(:surveys).and_return(false) # rubocop:disable RSpec/AnyInstance
      expect(codes(check.call(ticket: ticket.id.to_s))).to eq(['rules.surveys.case_open'])

      ticket.update_columns(status: CaseTicket.statuses[:resolved]) # rubocop:disable Rails/SkipsModelValidations
      soporte.update!(field_settings: soporte.field_settings.merge('ask_rating' => false))
      expect(codes(check.call(ticket: ticket.id.to_s))).to eq(['rules.surveys.case_type_off'])

      ticket.update_columns(survey_requested_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
      expect(codes(check.call(ticket: ticket.id.to_s))).to eq(['rules.surveys.case_requested'])
    end
  end
end
