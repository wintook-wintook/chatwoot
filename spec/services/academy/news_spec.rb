# frozen_string_literal: true

require 'rails_helper'

# Novedades (2026-12-16): las lecciones con news: de Mi capacitación, por versión, y lo que ya vio cada quien.
RSpec.describe Academy::News do
  let(:account) { create(:account, created_at: 1.month.ago) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:admin) { Access::Grant.new(nil, nil) }
  let(:seller) { Access::Grant.new(nil, AccessRole.for_account(account).find { |r| r.key == 'seller' }) }
  let(:version) { Academy::Versions.current.version }

  def news(grant = admin) = described_class.new(account: account, user: user, grant: grant)
  def keys(result) = result[:versions].flat_map { |v| v[:items].pluck(:key) }
  # Las novedades pueden ser de una versión anterior a la más nueva (una entrega solo con arreglos).
  def all_items(result) = result[:versions].flat_map { |v| v[:items] }

  it 'versiones.yml y los news: de la capacitación están en orden' do
    expect(Academy::Versions.problems).to eq([])
  end

  it 'el Administrador ve las novedades de su rol, las importantes y las correcciones' do
    result = news.call
    expect(result[:version]).to eq(version)
    expect(keys(result)).to include('kontrolya/capacitacion', 'administra/usuarios', 'bienvenida/dali_lista')
    expect(result[:pending]).to eq(keys(result).size)
    expect(result[:important].pluck(:key)).to include('kontrolya/capacitacion')
    expect(result[:versions].first[:corrections]).to be_present
  end

  it 'un Vendedor no ve las del Administrador ni las correcciones' do
    result = news(seller).call
    expect(keys(result)).to include('kontrolya/capacitacion', 'conversaciones/delegar')
    expect(keys(result)).not_to include('administra/usuarios', 'bienvenida/dali_lista', 'campanas/comunicar')
    expect(result[:versions].first[:corrections]).to eq([])
  end

  it '«Ya lo vi», leer la lección y «Marcar todas» las quitan de las que no ha visto' do
    expect(news.seen!('kontrolya', 'capacitacion')).to be(true)
    expect(all_items(news.call).find { |i| i[:key] == 'kontrolya/capacitacion' }[:seen]).to be(true)

    Academy::Board.new(account: account, user: user, grant: admin).start('kontrolya', 'dali')
    expect(user.reload.ui_settings['academy_news_seen']).to have_key('kontrolya/dali')

    news.seen_all!
    expect(news.call[:pending]).to eq(0)
  end

  it 'no se marca una novedad que no le toca' do
    expect(news(seller).seen!('administra', 'usuarios')).to be(false)
  end

  it 'una cuenta creada después de la versión empieza limpia' do
    account.update!(created_at: Academy::Versions.current.date + 1.day)
    expect(news.call[:pending]).to eq(0)
  end

  it '«Cambió» vuelve a salir aunque ya hubiera terminado el paso; «Nuevo» no' do
    %w[conversaciones/delegar kontrolya/capacitacion].each do |key|
      mod, step = key.split('/')
      AcademyProgress.create!(account_id: account.id, user_id: user.id, module_key: mod, step_key: step, started_at: 1.day.ago,
                              completed_at: 1.day.ago)
    end
    items = all_items(news.call).index_by { |i| i[:key] }
    expect(items['conversaciones/delegar']).to include(kind: 'changed', seen: false)
    expect(items['kontrolya/capacitacion']).to include(kind: 'new', seen: true)
  end
end
