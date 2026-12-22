require 'rails_helper'

# docs/agente_soporte_plan.md §10.2 F22: el lote 2 de «Arreglar» (B1–B3): hay que elegir (B1, B2) o solo confirmar (B3).
# Del navegador solo cuenta la opción, y solo si es una de las que armó el servidor.
RSpec.describe 'Agente de soporte · Arreglar lote 2 (F22)' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas WA') }

  def grant_for(user) = Access::Grant.for(account.account_users.find_by(user: user))
  def build(key, params, user = admin) = Support::Fixes.build(key, account: account, user: user, grant: grant_for(user), params: params)
  def executor(user = admin) = Assistant::Executor.new(account: account, user: user, grant: grant_for(user), zone: Time.zone)

  def confirm(key, params, choice: nil, user: admin)
    ticket = Support::FixTicket.issue!(account: account, user: user, fix: { 'key' => key, 'params' => params })
    executor(user).call('support_fix', { 'ticket' => ticket, 'choice' => choice })
  end

  def undo(result, user = admin) = executor(user).call('support_fix_undo', { 'fix_log_id' => result['fix_log_id'] })

  describe 'B1 regla de Tickets que asigna a un equipo que ya no existe' do
    let!(:team) { create(:team, account: account, name: 'Infra') }
    let!(:rule) { CaseRule.create!(account: account, name: 'Soporte → Equipo', actions: [{ 'type' => 'assign_team', 'value' => 'Soporte Técnico' }]) }
    let(:params) { { 'rule_id' => rule.id, 'index' => 0, 'type' => 'assign_team' } }

    it 'la revisión lo ofrece con la pregunta y los equipos de la cuenta' do
      ticket = CaseTicket.create!(account: account, title: 'Falla', contact: create(:contact, account: account),
                                  case_type: CaseType.create!(account: account, name: 'Soporte', color: '#000'))
      ticket.update_columns(team_id: nil, assignee_id: nil) # rubocop:disable Rails/SkipsModelValidations
      finding = Support::Checks::Rules::Tickets.new(account: account, user: admin, grant: grant_for(admin)).call(ticket: ticket.id.to_s)
                                               .findings.find { |item| item.code == 'rules.tickets.rule_target_missing' }
      expect(finding.fix).to eq('key' => 'rule_target', 'params' => params)

      fix = build(:rule_target, params)
      expect(fix.question).to eq('¿A qué equipo asigna ahora?')
      expect(fix.options).to eq([[team.id, 'infra']])
      expect(build(:rule_target, params, agent).allowed?).to be(false)
    end

    it 'sin opción o con una inventada no cambia nada; con la elegida guarda el nombre y se deshace' do
      expect { confirm('rule_target', params) }.to raise_error(Assistant::Executor::Refused, 'Elige una opción.')
      expect { confirm('rule_target', params, choice: '999999') }.to raise_error(Assistant::Executor::Refused, 'Elige una opción.')
      expect(rule.reload.actions.first['value']).to eq('Soporte Técnico')

      result = confirm('rule_target', params, choice: team.id.to_s)
      expect(result['label']).to eq('Listo: la regla «Soporte → Equipo» ya asigna a «infra».')
      expect(rule.reload.actions.first['value']).to eq('infra')

      undo(result)
      expect(rule.reload.actions.first['value']).to eq('Soporte Técnico')
    end

    it 'si la regla cambió después del arreglo, no la deshace' do
      result = confirm('rule_target', params, choice: team.id.to_s)
      rule.update!(actions: [{ 'type' => 'assign_team', 'value' => 'Otro' }])
      expect { undo(result) }.to raise_error(Assistant::Executor::Refused, /cambió después/)
    end
  end

  describe 'B2 bandeja que no entra a ningún embudo' do
    let!(:board) { create(:kanban_type_process, account: account, process_name: 'Prospectos', auto_move: true) }

    it 'ofrece los embudos con Movimiento automático; agrega la bandeja y se deshace' do
      fix = build(:funnel_entry_inbox, { 'inbox_id' => inbox.id })
      expect([fix.allowed?, fix.needed?, fix.options]).to eq([true, true, [[board.id, 'Prospectos']]])
      expect(build(:funnel_entry_inbox, { 'inbox_id' => inbox.id }, agent).allowed?).to be(false)

      result = confirm('funnel_entry_inbox', { 'inbox_id' => inbox.id }, choice: board.id.to_s)
      expect(board.reload.entry_inbox?(inbox.id)).to be(true)
      expect(result['label']).to include('entran a «Prospectos»')

      undo(result)
      expect(board.reload.entry_inbox?(inbox.id)).to be(false)
    end

    it 'sin embudos con Movimiento automático no sale la tarjeta (no hay de dónde elegir)' do
      board.update!(auto_move: false)
      tools = Assistant::Tools.new(account: account, user: admin, grant: grant_for(admin), zone: Time.zone)
      expect(tools.send(:support_fix_offerable?, build(:funnel_entry_inbox, { 'inbox_id' => inbox.id }))).to be(false)
    end
  end

  describe 'B3 artículo en borrador' do
    let(:portal) { create(:portal, account: account, name: 'Ayuda', config: { 'allowed_locales' => %w[es], 'default_locale' => 'es' }) }
    let!(:article) do
      create(:article, account_id: account.id, portal: portal, author_id: admin.id, locale: 'es', title: 'Cómo facturar', status: :draft)
    end

    it 'lo publica sin preguntar nada, solo con el permiso de la pantalla, y se deshace' do
      fix = build(:publish_article, { 'article_id' => article.id })
      expect(fix.options).to be_nil
      expect(fix.preview[:what]).to eq('Publicar «Cómo facturar» en «Ayuda»')
      expect(build(:publish_article, { 'article_id' => article.id }, agent).allowed?).to be(false)

      result = confirm('publish_article', { 'article_id' => article.id })
      expect(article.reload).to be_published
      undo(result)
      expect(article.reload).to be_draft
    end
  end
end
