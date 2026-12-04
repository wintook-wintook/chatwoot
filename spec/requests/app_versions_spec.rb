# frozen_string_literal: true

require 'rails_helper'

# Dali y Mi ruta preguntan si hay versión nueva del front (sin sesión, sin caché).
RSpec.describe 'App version' do
  it 'regresa el archivo compilado de la aplicación' do
    allow(Webpacker.manifest).to receive(:lookup).with('application.js').and_return('/packs/js/application-abc.js')
    get '/app_version'
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq('pack' => '/packs/js/application-abc.js')
    expect(response.headers['Cache-Control']).to include('no-store')
  end
end
