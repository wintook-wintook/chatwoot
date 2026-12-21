require 'rails_helper'

RSpec.describe PortalComment do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:portal) { create(:portal, account: account) }
  let(:article) { create(:article, portal: portal, account: account, author: agent) }

  def build_comment(**attrs)
    described_class.new({ portal: portal, article: article, body: 'Me sirvió mucho', author_name: 'Laura Martínez',
                          author_email: 'LAURA@Example.com ' }.merge(attrs))
  end

  it 'toma la cuenta del portal, limpia el correo y queda pendiente' do
    comment = build_comment
    expect(comment.save).to be(true)
    expect(comment.account_id).to eq(account.id)
    expect(comment.author_email).to eq('laura@example.com')
    expect(comment.status).to eq('pending')
  end

  it 'muestra solo el nombre y la inicial del apellido' do
    expect(build_comment.public_author).to eq('Laura M.')
    expect(build_comment(author_name: 'Pedro').public_author).to eq('Pedro')
  end

  it 'no acepta un tipo inventado ni un texto vacío' do
    expect(build_comment(kind: 'spam')).not_to be_valid
    expect(build_comment(body: '  ')).not_to be_valid
    expect(build_comment(body: 'x' * (described_class::BODY_MAX + 1))).not_to be_valid
  end

  it 'necesita saber quién escribe (usuario o correo)' do
    expect(build_comment(author_email: nil)).not_to be_valid
    expect(build_comment(author_email: nil, user: agent)).to be_valid
  end

  it 'las respuestas son de un solo nivel, del mismo artículo y siempre «opinión»' do
    parent = build_comment.tap(&:save!)
    reply = build_comment(parent: parent, kind: 'solution')
    expect(reply.save).to be(true)
    expect(reply.kind).to eq('opinion')
    expect(build_comment(parent: reply)).not_to be_valid

    other = create(:article, portal: portal, account: account, author: agent)
    expect(build_comment(parent: parent, article: other)).not_to be_valid
  end

  it 'reconoce a su autor por usuario o por correo' do
    by_email = build_comment.tap(&:save!)
    by_user = build_comment(author_email: nil, user: agent).tap(&:save!)
    visitor_email = PortalCommunity::Visitor.new(name: 'Laura', email: 'laura@example.com')
    visitor_user = PortalCommunity::Visitor.new(name: agent.name, email: agent.email, user_id: agent.id)

    expect(by_email.written_by?(visitor_email)).to be(true)
    expect(by_user.written_by?(visitor_user)).to be(true)
    expect(by_user.written_by?(visitor_email)).to be(false)
    expect(by_email.written_by?(nil)).to be(false)
  end

  describe '#moderate!' do
    it 'aprueba y guarda quién y cuándo' do
      comment = build_comment.tap(&:save!)
      comment.moderate!(by: agent, status: 'approved')
      expect(comment.reload).to have_attributes(status: 'approved', moderated_by_id: agent.id)
    end

    it 'marcar solución sin estado lo publica; un estado no publicado quita la marca' do
      comment = build_comment.tap(&:save!)
      comment.moderate!(by: agent, solution: 'true')
      expect(comment).to have_attributes(status: 'approved', solution: true)

      comment.moderate!(by: agent, status: 'rejected')
      expect(comment).to have_attributes(status: 'rejected', solution: false)

      comment.moderate!(by: agent, status: 'pending', solution: true)
      expect(comment.solution).to be(false)
    end
  end
end
