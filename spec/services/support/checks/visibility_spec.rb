require 'rails_helper'

# docs/soporte_eficiente_plan.md F5: «no me aparece la conversación / el caso», «mi filtro sale vacío».
RSpec.describe Support::Checks::Visibility do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Jefa') }
  let(:seller) do
    create(:user, account: account, role: :agent).tap do |user|
      account.account_users.find_by(user: user).update!(access_role: AccessRole.for_account(account).find { |role| role.key == 'seller' })
    end
  end
  let(:inbox) { create(:channel_api, account: account).inbox.tap { |found| found.update!(name: 'Secreta') } }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: nil) }

  before { admin }

  def check(user = admin, **)
    described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user))).call(**)
  end

  def codes(user = admin, **) = check(user, **).findings.map { |item| item.code.delete_prefix('visibility.') }

  def view(name, *conditions, user: admin, type: :conversation)
    payload = conditions.map do |key, operator, values|
      { attribute_key: key, filter_operator: operator, values: values, query_operator: 'and', attribute_model: 'standard' }
    end
    create(:custom_filter, account: account, user: user, name: name, filter_type: type, query: { payload: payload })
  end

  describe 'una conversación' do
    it 'no existe, no está en su bandeja o su rol no la deja: dice por qué sin decir de quién es ni la bandeja' do
      expect(codes(conversation: 99_999)).to eq(['conversation.missing'])

      report = check(seller, conversation: conversation.display_id)
      expect(report.problem_codes).to eq(['visibility.conversation.not_in_inbox'])
      expect(report.to_h.to_json).not_to include('Secreta')
      expect(report.findings.first.action).to include('Ana Jefa')

      create(:inbox_member, inbox: inbox, user: seller)
      conversation.update!(assignee: admin)
      report = check(seller, conversation: conversation.display_id)
      expect(report.problem_codes).to eq(['visibility.conversation.not_yours'])
      expect(report.findings.first.detail).not_to include('Ana Jefa')
    end

    it 'la ve, pero su lista muestra otro estado' do
      conversation.update!(status: :resolved)
      report = check(conversation: conversation.display_id)
      expect(report.findings.map(&:code)).to eq(%w[visibility.conversation.visible visibility.conversation.other_status])
      expect(report.findings.last.title).to eq('Está en «Resueltas» y tu lista muestra «Abiertas»')

      admin.update!(ui_settings: { conversations_filter_by: { status: 'all' } })
      expect(codes(conversation: conversation.display_id)).to eq(['conversation.visible'])
    end

    it 'la atiende una campaña: sale solo en su pestaña' do
      conversation.update!(additional_attributes: { ai_campaign: 1 })
      expect(check(conversation: conversation.display_id).findings.last)
        .to have_attributes(code: 'visibility.conversation.in_campaign', action: include('«En campaña»'))
    end
  end

  describe 'un filtro guardado' do
    it 'cuál condición deja fuera a la conversación' do
      view('Urgentes', ['assignee_id', 'equal_to', [seller.id]], ['status', 'equal_to', ['open']])
      found = check(conversation: conversation.display_id, view: 'urgentes').findings.last
      expect(found).to have_attributes(code: 'visibility.view.leaves_out', detail: include('Agente asignado'))
      expect(found.detail).not_to include('Estado')
    end

    it 'sin conversación: cuántas trae, o cuál condición lo deja vacío' do
      conversation
      view('Abiertas', ['status', 'equal_to', ['open']])
      expect(check(view: 'Abiertas').findings.first).to have_attributes(code: 'visibility.view.works', title: include('trae 1 conversación'))
      view('Resueltas web', ['status', 'equal_to', ['resolved']], ['inbox_id', 'equal_to', [inbox.id]])
      expect(check(view: 'Resueltas web').findings.first)
        .to have_attributes(code: 'visibility.view.empty', detail: include('cumple: «Estado igual a Resueltas»'))
    end

    it 'usa un atributo borrado; el de otro usuario sin compartir no se encuentra' do
      view('Viejo', ['ya_no_existe', 'equal_to', ['x']])
      view('Roto', ['priority', 'equal_to', ['urgent']])
      expect([codes(view: 'Viejo'), codes(view: 'Roto')]).to all(eq(['view.broken']))
      view('Privado', ['status', 'equal_to', ['open']], user: seller)
      expect { check(view: 'Privado') }.to raise_error(ArgumentError, /No encontré el filtro/)
    end
  end

  describe 'un caso' do
    let(:ticket) do
      type = CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6')
      account.case_tickets.create!(title: 'Falla', case_type: type, contact: create(:contact, account: account))
    end

    it 'no existe, su rol no entra a esa área, o lo esconde su lista' do
      expect(codes(ticket: 'NO-1')).to eq(['ticket.missing'])
      report = check(seller, ticket: ticket.id.to_s)
      expect(report.problem_codes).to eq(['visibility.ticket.role'])
      expect(report.findings.first.detail).to include('Servicio')

      ticket.update_columns(status: CaseTicket.statuses[:closed]) # rubocop:disable Rails/SkipsModelValidations
      expect(codes(ticket: ticket.id.to_s)).to eq(%w[ticket.visible ticket.closed ticket.not_mine_tab])
    end
  end

  it 'sin saber qué, lo pide' do
    expect { check }.to raise_error(ArgumentError, /Falta saber qué/)
  end
end
