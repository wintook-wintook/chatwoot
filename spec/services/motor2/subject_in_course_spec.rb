# frozen_string_literal: true

require 'rails_helper'

# Plan-Motor-Agentes §11.17 #9 (2026-12-10): el 2.0 le pasa al selector de predefinidas el sujeto en curso y los
# últimos mensajes, como el 1.0. Así «¿y cuánto cuesta?» (sin decir cuál) no trae la ficha de otro sujeto.
RSpec.describe 'Motor 2.0 › sujeto en curso al escoger predefinidas' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:selector) { instance_double(KnowledgeBase::Selector) }
  let(:none) { { chosen: [], reasons: {}, none: true, missing: '' } }

  before do
    create(:canned_response, account: account, short_code: 'Licenciatura en Derecho — Costos', content: 'Colegiatura $4,500.', kind: 'ficha')
    create(:canned_response, account: account, short_code: 'Licenciatura en Psicología — Costos', content: 'Colegiatura $4,200.',
                             kind: 'ficha')
    create(:canned_response, account: account, short_code: 'Horario de atención', content: 'L-V 9 a 18.', kind: 'general')
    allow(KnowledgeBase::Selection).to receive(:enabled?).and_return(true)
    allow(KnowledgeBase::Selector).to receive(:new).and_return(selector)
    allow(selector).to receive(:call).and_return(none)
    allow_any_instance_of(KnowledgeBase::Candidates).to receive(:call).and_return([]) # rubocop:disable RSpec/AnyInstance
  end

  def skill_with(state, history = [])
    turn = instance_double(Motor2::Runner, state: Motor2::State.new(state), config: Motor2::Config.new(build(:tracking_template, account: account)),
                                           conversation: nil)
    Motor2::Skills::Knowledge.new(turn).tap { |s| s.prepare(history) }
  end

  it 'el sujeto es lo que guardó de la plática y es nombre de una ficha; lo demás no' do
    skill = skill_with({ 'data' => { 'carrera' => 'Derecho', 'modalidad' => 'en línea' },
                         'answers' => { '¿Tienes presupuesto?' => '20 mil' } })
    expect(skill.send(:subjects)).to eq(['Derecho'])
  end

  it 'sin nada guardado no hay sujeto (la búsqueda queda como antes)' do
    expect(skill_with({}).send(:subjects)).to eq([])
  end

  it 'el selector recibe el sujeto y los últimos mensajes' do
    history = [{ role: 'user', content: 'Me interesa Derecho' }, { role: 'assistant', content: '¡Excelente elección!' },
               { role: 'user', content: '¿y cuánto cuesta?' }]
    skill = skill_with({ 'data' => { 'carrera' => 'Derecho' } }, history)
    skill.send(:search).send(:canned).canned('costo de la colegiatura')

    expect(selector).to have_received(:call).with(
      hash_including(subjects: ['Derecho'],
                     conversation: "Cliente: Me interesa Derecho\nAsesor: ¡Excelente elección!\nCliente: ¿y cuánto cuesta?")
    )
  end

  it 'si el agente guarda el sujeto en el mismo turno, la siguiente búsqueda ya lo usa' do
    state = { 'data' => {} }
    skill = skill_with(state)
    search = skill.send(:search)
    search.send(:canned).canned('colegiatura')
    skill.send(:state).data['carrera'] = 'Derecho'
    search.send(:canned).canned('colegiatura')

    expect(selector).to have_received(:call).with(hash_including(subjects: [])).ordered
    expect(selector).to have_received(:call).with(hash_including(subjects: ['Derecho'])).ordered
  end

  it 'el Seguimiento IA (sin sujeto) busca igual que siempre' do
    AiFollowUps::KnowledgeSearch.new(account: account).canned('colegiatura')
    expect(selector).to have_received(:call).with(hash_including(subjects: [], conversation: ''))
  end
end
