require 'rails_helper'

# docs/agente_soporte_plan.md F18 (Oportunidades): «no entró al embudo», «no pasó a la columna».
RSpec.describe Support::Checks::Rules::Funnel do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, name: 'WhatsApp ventas') }
  let(:other_inbox) { create(:inbox, account: account, name: 'Soporte') }
  let!(:board) do
    create(:kanban_type_process, account: account, process_name: 'Ventas').tap do |b|
      Kanban::FunnelTemplate.new(b).apply!
      b.update!(entry_inbox_ids: [inbox.id])
    end
  end
  let(:columns) { board.kanban_processes.by_position.index_by(&:type_process_name) }
  let(:check) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }

  def codes(report) = report.findings.map(&:code)
  def place(conversation, column) = conversation.update!(kanban_type_process_id: board.id, kanban_process_id: column.id)

  it 'no entró: la bandeja no es de ningún embudo, o el contacto ya había escrito' do
    lonely = create(:conversation, account: account, inbox: other_inbox)
    expect(codes(check.call(conversation: lonely.display_id))).to eq(['rules.funnel.no_board'])

    contact = create(:contact, account: account)
    create(:conversation, account: account, inbox: inbox, contact: contact)
    again = create(:conversation, account: account, inbox: inbox, contact: contact)
    again.update_columns(kanban_type_process_id: nil, kanban_process_id: nil) # rubocop:disable Rails/SkipsModelValidations
    expect(codes(check.call(conversation: again.display_id))).to eq(['rules.funnel.not_new'])
  end

  it 'qué la mueve hacia adelante, lo que ya pasó sin moverla y que nunca regresa' do
    conversation = create(:conversation, account: account, inbox: inbox)
    place(conversation, columns['En contacto'])
    conversation.update!(label_list: ['interesado'])

    report = check.call(conversation: "##{conversation.display_id}")
    expect(report.findings.first.title).to eq('Está en «Ventas» › «En contacto»')
    expect(report.findings.second).to have_attributes(code: 'rules.funnel.missed',
                                                      title: 'Ya tiene la etiqueta «interesado», pero no pasó a «Interesado»')
    expect(report.findings.third.title).to eq('Pasa a «Cita» cuando se agenda una cita')
    expect(report.findings.last.code).to eq('rules.funnel.never_back')
  end

  it 'convertida ya no se mueve; un embudo sin movimiento automático' do
    conversation = create(:conversation, account: account, inbox: inbox)
    place(conversation, columns['Convertido'])
    expect(codes(check.call(conversation: conversation.display_id))).to eq(%w[rules.funnel.here rules.funnel.converted])

    board.update!(auto_move: false)
    expect(codes(check.call(conversation: conversation.display_id))).to eq(['rules.funnel.manual_board'])
  end
end
