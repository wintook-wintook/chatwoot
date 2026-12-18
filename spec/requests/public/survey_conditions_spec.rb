# frozen_string_literal: true

require 'rails_helper'

# 2026-12-18: en la página, la pregunta que depende de un sí/no lleva su condición.
RSpec.describe 'Encuesta pública con condición por respuesta' do
  let(:account) { create(:account) }
  let(:survey) do
    Survey.create!(account: account, name: 'Entrevista', questions: [
                     { 'key' => 'ayudo', 'type' => 'yesno', 'text' => '¿Te ayudó la demo?' },
                     { 'key' => 'dudas', 'type' => 'open', 'text' => '¿Cuáles son tus dudas?', 'required' => false,
                       'show_if' => { 'key' => 'ayudo', 'equals' => 'no' } }
                   ])
  end

  it 'pinta la condición y solo pide la pregunta si contestó lo que dice' do
    Kontrolya::Modules.new(account).set_enabled!('surveys', true)
    get "/opinion/e/#{survey.public_token}"

    expect(response.body).to include('data-show-equals="no"')
  end
end
