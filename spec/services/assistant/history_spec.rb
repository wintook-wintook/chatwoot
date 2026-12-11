# frozen_string_literal: true

require 'rails_helper'

# Dali — lo que el modelo ve de la plática anterior.
RSpec.describe Assistant::History do
  let(:thread) { instance_double(AssistantThread, messages: messages) }

  def msg(role, content, extra = {}) = { 'role' => role, 'content' => content }.merge(extra)

  context 'when a question was left unanswered' do
    let(:messages) do
      [msg('user', '¿qué tiene hoy Mariana?'), msg('user', '¿cómo instalo la app?'), msg('assistant', 'Así: …')]
    end

    it 'la salta para que no la conteste días después' do
      expect(described_class.messages(thread, 12).pluck(:content)).to eq(['¿cómo instalo la app?', 'Así: …'])
    end
  end

  context 'when the last question has no answer' do
    let(:messages) { [msg('user', 'hola'), msg('assistant', '¡Hola!'), msg('user', 'falló esta')] }

    it 'tampoco la manda' do
      expect(described_class.messages(thread, 12).pluck(:content)).to eq(%w[hola ¡Hola!])
    end
  end

  context 'with clients found by search in the reply' do
    let(:messages) do
      [msg('user', 'cotízale a laura'),
       msg('assistant', '¿A cuál?', 'clients' => [{ 'id' => 7, 'name' => 'Laura Ortiz' }, { 'id' => 8, 'name' => 'Laura Méndez' }])]
    end

    it 'deja su contact_id para «la de Ortiz» o «la primera» (antes mandaba un id inventado)' do
      expect(described_class.messages(thread, 12).last[:content])
        .to eq("¿A cuál?\n[Clientes: Laura Ortiz = contact_id 7; Laura Méndez = contact_id 8]")
      expect(described_class.clean("Listo.\n[Clientes: Laura Ortiz = contact_id 7]")).to eq('Listo.')
    end
  end

  context 'with client files listed in the reply' do
    let(:messages) do
      [msg('user', '¿qué archivos tiene acme?'), msg('assistant', 'Tiene uno', 'files' => [{ 'id' => 75, 'name' => 'COT-0007.pdf' }])]
    end

    it 'deja su file_id para «mándale ese»' do
      expect(described_class.messages(thread, 12).last[:content]).to eq("Tiene uno\n[Archivos: COT-0007.pdf = file_id 75]")
    end
  end

  context 'with a team member found in the reply' do
    let(:messages) do
      [msg('user', 'pásame la agenda de jose luis'),
       msg('assistant', 'Aquí está…', 'team' => [{ 'id' => 12, 'name' => 'José Luis Pérez' }])]
    end

    it 'deja su user_id para no volver a buscarlo («¿y la de hoy?»)' do
      expect(described_class.messages(thread, 12).last[:content]).to eq("Aquí está…\n[Equipo: José Luis Pérez = user_id 12]")
      expect(described_class.clean("Listo.\n[Equipo: José Luis Pérez = user_id 12]")).to eq('Listo.')
    end
  end

  context 'with guides and proposals in the reply' do
    let(:messages) do
      [msg('user', '¿cómo la instalo?'),
       msg('assistant', 'Está en la guía', 'guides' => %w[dali_telefono dali],
                                           'proposals' => [{ 'type' => 'task', 'labels' => { 't' => 'Llamar' }, 'status' => 'pending' }])]
    end

    it 'las anota entre corchetes' do
      content = described_class.messages(thread, 12).last[:content]
      expect(content).to include('[Propuse task: Llamar — pending]', '[Guías: dali_telefono, dali]')
    end
  end

  describe '.clean' do
    it 'quita los datos de la plática que el modelo copió al final' do
      text = "1. Abre /dali.\n2. Instálala.\n\nDatos de la conversación:\n- Usuario: John\n- Pantalla: inbox"
      expect(described_class.clean(text)).to eq("1. Abre /dali.\n2. Instálala.")
    end

    it 'quita las notas del historial que el modelo copió' do
      text = "No, no está en Play Store.\n\n[Guías: dali_telefono]\n[Propuse task: Llamar — pending]"
      expect(described_class.clean(text)).to eq('No, no está en Play Store.')
    end

    it 'quita la firma corta con la pantalla' do
      text = "No encontré a Jane en el equipo.\n\nJohn, 2026-11-14, viendo: my_summary."
      expect(described_class.clean(text)).to eq('No encontré a Jane en el equipo.')
    end

    it 'quita la firma larga con la fecha y la pantalla en palabras' do
      text = "Pulsa «Llamar».\n\nJohn, sábado 14 de noviembre de 2026, 20:30. Estás viendo: mi resumen."
      expect(described_class.clean(text)).to eq('Pulsa «Llamar».')
    end

    it 'quita la firma de solo nombre y fecha (2026-12-04)' do
      expect(described_class.clean("Hoy no tienes tareas.\n\nMariana, 2026-12-04.")).to eq('Hoy no tienes tareas.')
      expect(described_class.clean("Listo.\n\nMariana, viernes 04 de diciembre de 2026, 08:44.")).to eq('Listo.')
      expect(described_class.clean("Sin visitas.\n\nJohn, 04 de diciembre de 2026.")).to eq('Sin visitas.')
      expect(described_class.clean("No.\n\nMariana, hoy es viernes 04 de diciembre de 2026, 08:52.")).to eq('No.')
    end

    it 'no quita una línea final con fecha que es parte de la respuesta' do
      text = "Tu próxima cita:\n- Revisión con Jane, 2026-12-05 a las 10:00"
      expect(described_class.clean(text)).to eq(text)
    end

    it 'no toca un texto normal' do
      expect(described_class.clean('Los datos de la conversación están en la ficha.')).to eq('Los datos de la conversación están en la ficha.')
    end
  end
end
