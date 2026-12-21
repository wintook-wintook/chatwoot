require 'rails_helper'

RSpec.describe Assistant::GuideCommunity do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:grant) { Access::Grant.new(nil, nil) }
  let(:learns) { true }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                    config: { allowed_locales: %w[es], community: { comments: true, dali_learns: learns } })
  end
  let(:article) { create(:article, portal: portal, account: account, author: user, meta: { 'guide_key' => 'agenda' }) }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone) }
  let(:words) { 'quokka xilofono zarzamora' }

  def comment!(body, status: 'approved', solution: true, votes: 0)
    article.portal_comments.create!(portal: portal, body: body, author_name: 'Laura Martínez', author_email: 'l@example.com',
                                    status: status, solution: solution, votes_count: votes)
  end

  describe 'con «Dali aprende» prendido' do
    it 'solo toma lo aprobado y marcado «solución», las más votadas primero' do
      comment!("Para el #{words} usa la vista semanal", votes: 1)
      comment!('La más votada', votes: 9)
      comment!('Pendiente', status: 'pending')
      comment!('Aprobado pero no solución', solution: false)

      list = described_class.solutions['agenda']
      expect(list.pluck(:text)).to eq(['La más votada', "Para el #{words} usa la vista semanal"])
      expect(list.first).to include(author: 'Laura M.', votes: 9)
    end

    it 'la búsqueda encuentra la guía por lo que resolvió la comunidad y avisa cuántas soluciones trae' do
      expect(Assistant::Guides.search(words, grant)).to be_empty
      comment!("El #{words} se arregla así")

      result = Assistant::Guides.search(words, grant).first
      expect(result).to include(key: 'agenda', user_solutions: 1)
    end

    it 'read_guide las entrega aparte, con la nota de que no es oficial, sin tocar el texto de la guía' do
      comment!('Usa la vista semanal')
      result = tools.tool_read_guide('key' => 'agenda')

      expect(result[:community][:note]).to include('NO es documentación oficial')
      expect(result[:community][:solutions].pluck(:text)).to eq(['Usa la vista semanal'])
      expect(result[:content]).not_to include('Usa la vista semanal')
    end
  end

  describe 'con «Dali aprende» apagado' do
    let(:learns) { false }

    it 'Dali no usa nada de la comunidad' do
      comment!("El #{words} se arregla así")
      expect(described_class.solutions).to eq({})
      expect(Assistant::Guides.search(words, grant)).to be_empty
      expect(tools.tool_read_guide('key' => 'agenda')).not_to have_key(:community)
    end
  end
end
