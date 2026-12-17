# frozen_string_literal: true

require 'rails_helper'

# Dali — «¿qué módulos tengo?», «¿cuántos días de IA me quedan?» (2026-12-16).
RSpec.describe Assistant::AccountStatusTools do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :agent) }
  let(:tools) do
    Assistant::Tools.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user)),
                         zone: ActiveSupport::TimeZone['America/Mexico_City'])
  end

  it 'dice qué módulos están prendidos, de dónde sale la IA y los topes' do
    Kontrolya::Modules.new(account).set_enabled!(:ai_agents, false)
    result = tools.call('account_status', {})[:result]
    agents = result[:modules].find { |m| m[:key] == 'ai_agents' }
    expect(agents).to include(name: 'Agentes de IA', on: false)
    expect(result[:modules].size).to eq(Kontrolya::Modules.keys.size)
    expect(result[:ai][:state]).to be_present
    expect(result).to include(chat_file_mb: 16, you_are_admin: false)
    expect(result[:where][:modules]).to include('Módulos')
  end

  it '«¿qué hay de nuevo?»: las novedades de su rol, sin las correcciones si no es Administrador' do
    account.update!(created_at: 1.month.ago)
    result = tools.call('whats_new', { 'all' => true })[:result]
    expect(result[:kontrolya_version]).to eq(Academy::Versions.current.version)
    latest = result[:versions].first
    all = result[:versions].flat_map { |version| version[:news].pluck(:title) }
    expect(all).to include('Mi capacitación, tu objetivo diario y las Novedades')
    expect(latest[:news]).to be_present
    expect(all).not_to include('Usuarios y roles') # es del Administrador
    expect(latest).not_to have_key(:corrections)
    expect(result[:not_seen]).to be_positive
  end
end
