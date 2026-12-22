# frozen_string_literal: true

require 'rails_helper'

# 2026-12-22 — reglas generales del motor 2.0 que salieron de una prueba de «Atención a prospectos»:
# el horario de la bandeja no es el del negocio, decir que mandó un archivo sin mandarlo (también en pasado)
# y pedir la hora de la cita una sola vez.
RSpec.describe Motor2::InboxHours do
  it 'el horario de la bandeja dice que es el del chat y que gana el del negocio' do
    inbox = create(:inbox, working_hours_enabled: true)
    text = described_class.block(inbox, ActiveSupport::TimeZone['America/Mexico_City'])
    expect(text).to include('HORARIO DE ATENCIÓN', Motor2::InboxHours::LOCAL_HOURS)
  end

  it 'si nombra un día o pregunta el horario, la nota del turno pide buscar el horario en las fuentes' do
    expect(['el domingo', '¿a qué hora abren?', 'ok gracias'].map { |t| t.match?(Motor2::Skills::Knowledge::DAY_RE) }).to eq([true, true, false])
  end

  it 'reconoce «te envié» y «te mandé» como archivo prometido, pero no «ya te envié»' do
    claims = ['Te envié un archivo con toda la info.', 'Te mandé la foto del auto.', 'Te envío el PDF.',
              'Ya te envié el archivo hace rato.', 'Te mandé la información arriba.'].map { |t| t.match?(Motor2::AreaChecks::FILE_CLAIM) }
    expect(claims).to eq([true, true, true, false, false])
  end

  it 'la hora de la cita se pide una sola vez y sin hora no se agenda' do
    template = create(:tracking_template, engine: '2', motor2: { 'skills' => { 'appointments' => { 'on' => true } } })
    runner = Motor2::Runner.new(Motor2::Config.new(template), state: Motor2::State.new)
    expect(Motor2::Skills::Appointments.new(runner).instructions).to include('La hora se pide UNA sola vez', 'sin agendar ni')
  end
end
