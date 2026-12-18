# frozen_string_literal: true

require 'rails_helper'

RSpec.describe KnowledgeBase::LinkGuard do
  let(:fuente) { "Liga para inscribirse: https://neoclase.com/cursos/ad101-fundamentos-de-administracion/\nWhatsApp 55 6857 4646" }

  it 'deja las ligas que estaban en lo que vio el modelo' do
    reply = 'Inscríbete aquí: https://neoclase.com/cursos/ad101-fundamentos-de-administracion/ ¿Te inscribes ya?'

    expect(described_class.call(reply, fuente)).to eq([reply, []])
  end

  it 'acepta la misma liga sin la diagonal final ni con punto pegado' do
    reply = 'Liga: https://neoclase.com/cursos/ad101-fundamentos-de-administracion.'

    expect(described_class.call(reply, fuente).last).to eq([])
  end

  it 'quita la liga inventada y el renglón que queda colgando' do
    reply = "La segunda beca es del 52%.\n\nPuedes inscribirte aquí: https://neoclase.com/cursos/lic-administracion/\n\n¿Te gustaría inscribirte ya?"

    texto, quitadas = described_class.call(reply, fuente)
    expect(quitadas).to eq(['https://neoclase.com/cursos/lic-administracion/'])
    expect(texto).to eq("La segunda beca es del 52%.\n\n¿Te gustaría inscribirte ya?")
  end

  it 'deja el texto de un enlace en formato markdown inventado' do
    texto, quitadas = described_class.call('Revisa el [plan de estudios](https://neoclase.com/plan-ri.pdf) de la carrera.', fuente)

    expect(quitadas).to eq(['https://neoclase.com/plan-ri.pdf'])
    expect(texto).to eq('Revisa el plan de estudios de la carrera.')
  end

  # 2026-12-17 (Seminuevos Valera): lo que regresa la búsqueda se ve en JSON; la liga del catálogo de WhatsApp va seguida de
  # un salto de línea («\\n») y se quitaba aunque el agente la copió de la respuesta de la empresa.
  it 'una liga que vio dentro de un JSON (seguida de \\n) no se quita' do
    seen = [{ texto: "Te comparto nuestro catálogo.\n\nhttps://wa.me/c/5213324497975\n\n¿Te interesa alguna unidad?" }].to_json
    reply = "Claro que sí. Te comparto nuestro catálogo.\n\nhttps://wa.me/c/5213324497975"

    expect(described_class.call(reply, seen)).to eq([reply, []])
  end
end
