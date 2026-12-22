require 'rails_helper'

# docs/agente_soporte_plan.md F18 (Centro de ayuda): «mi artículo no aparece».
RSpec.describe Support::Checks::Rules::Portal do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:portal) { create(:portal, account: account, name: 'Ayuda', config: { 'allowed_locales' => %w[es en], 'default_locale' => 'es' }) }
  let(:category) { create(:category, portal: portal, locale: 'es', name: 'Facturación', slug: 'facturacion') }
  let(:check) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }

  def article!(title, **attrs)
    create(:article, { account_id: account.id, portal: portal, category_id: category.id, author_id: admin.id, locale: 'es', title: title,
                       status: :published }.merge(attrs))
  end

  def codes(report) = report.findings.map(&:code)

  it 'publicado, con categoría y en el idioma del portal: se ve, con su liga' do
    article!('Cómo facturar')
    expect(check.call(article: 'facturar').findings.first).to have_attributes(code: 'rules.portal.visible', detail: include('/hc/'))
  end

  it 'en borrador, o el portal archivado: no se ve nada más que eso' do
    article!('Cómo facturar', status: :draft)
    expect(codes(check.call(article: 'facturar'))).to eq(['rules.portal.draft'])

    portal.update!(archived: true)
    expect(codes(check.call(article: 'facturar'))).to eq(%w[rules.portal.portal_archived rules.portal.draft])
  end

  it 'sin categoría, en otro idioma y fuera de los primeros 5 de su categoría' do
    article!('Sin tema', category_id: nil)
    expect(codes(check.call(article: 'Sin tema'))).to eq(%w[rules.portal.no_category])

    english = create(:category, portal: portal, locale: 'en', name: 'Billing', slug: 'billing')
    article!('How to bill', category_id: english.id)
    expect(check.call(article: 'How to bill').findings.first).to have_attributes(code: 'rules.portal.other_locale',
                                                                                 detail: include("/hc/#{portal.slug}/en"))

    5.times { |i| article!("Otro #{i}", position: i) }
    article!('El sexto', position: 10)
    expect(check.call(article: 'sexto').findings.first).to have_attributes(code: 'rules.portal.not_on_home', status: 'unknown')
  end
end
