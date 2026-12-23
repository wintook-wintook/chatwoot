require 'rails_helper'

# 23/12/2026: el chat de Dali avisa cuando el rol de quien pregunta no entra a lo que explica la guía.
RSpec.describe PortalCommunity::GuideAccess do
  let(:account) { create(:account) }

  def article(*areas) = Article.new(meta: { 'areas' => areas })

  def member(role_key, in_account: create(:account))
    user = create(:user, account: in_account, role: role_key == :administrator ? :administrator : :agent)
    user.account_users.first.tap do |row|
      row.update!(access_role: AccessRole.for_account(in_account).find { |r| r.key == role_key.to_s }) unless role_key == :administrator
    end
  end

  # El español, solo al avisar: con él, Faker da nombres con espacios y el correo del usuario sale inválido.
  def notice(roles, *articles)
    access = described_class.new(roles.map { |role| member(role) })
    I18n.with_locale(:es) { access.notice(articles) }
  end

  it 'el Administrador entra a todo y una guía sin áreas es de todos' do
    expect(notice([:administrator], article('settings'))).to be_nil
    expect(notice([:viewer], article)).to be_nil
    expect(notice([], article('settings'))).to be_nil
  end

  it 'un vendedor no entra a Ajustes, sí a Ventas' do
    expect(notice([:seller], article('settings'))).to include('la hace un Administrador')
    expect(notice([:seller], article('sales', 'settings'))).to be_nil
    expect(notice([:technician], article('sales', 'settings'))).to include('no entras a Ventas.')
    expect(notice([:viewer], article('sales', 'service'))).to include('no entras a Ventas o Servicio.')
  end

  it 'solo consulta: lo dice, salvo en Informes (ahí no hay nada que cambiar)' do
    expect(notice([:supervisor], article('campaigns'))).to include('puedes consultar Campañas')
    expect(notice([:viewer], article('reports'))).to be_nil
  end

  it 'si alguna guía citada sí es suya, no avisa' do
    expect(notice([:seller], article('settings'), article('sales'))).to be_nil
  end

  it 'varias empresas sin elegir: depende del rol en cada una' do
    expect(notice([:seller, :technician], article('settings'))).to include('la hace un Administrador')
    expect(notice([:seller, :administrator], article('settings'))).to include('donde eres Administrador')
    expect(notice([:seller, :supervisor], article('ai_agents'))).to include('depende de tu rol')
  end

  it 'usa el rol como lo dejó la empresa' do
    row = member(:seller, in_account: account)
    row.access_role.update!(areas: row.access_role.areas.merge('campaigns' => 'all'))
    expect(described_class.new(row.reload).notice([article('campaigns')])).to be_nil
  end

  it 'who: solo la sección «Quién puede»' do
    expect(described_class.who("## Pasos\nUno\n\n## Quién puede\nSolo el Administrador.\n\n## Dudas\nX")).to eq('Solo el Administrador.')
    expect(described_class.who("## Pasos\nUno")).to be_nil
    expect(Assistant::Guides.load_files.count { |guide| described_class.who(guide.body) }).to be >= 59
  end
end
