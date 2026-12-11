# frozen_string_literal: true

# Asistente (Dali) — lo dicho antes en la plática, como texto para el modelo.
#
# - Lo que se propuso y en qué quedó va entre corchetes («[Propuse task: … — confirmed]»).
# - Las guías que se usaron en una respuesta también («[Guías: dali_telefono]»): así un «sí» o
#   «ábrela» en el siguiente turno sabe cuál leer (antes pedía read_guide con el título y fallaba).
# - Las personas del equipo que se encontraron («[Equipo: José Luis Pérez = user_id 12]»): «¿y la de hoy?» usa
#   ese id sin volver a buscarlo (2026-11-30; antes lo buscaba otra vez y a veces no lo hallaba).
# - Los clientes que trajo search («[Clientes: Laura Ortiz = contact_id 7; …]»): «la de Ortiz» o «la primera» después
#   de «¿a cuál?» usa ese id (2026-12-10; antes mandaba un id inventado). Igual los archivos del expediente que listó
#   («[Archivos: contrato.pdf = file_id 9]»): «mándale ese» en el siguiente turno.
# - Una pregunta que se quedó sin respuesta (falló o se cerró la ventana) se salta: si no, el
#   modelo la contesta días después junto con la nueva.
#
# Uso: Assistant::History.messages(thread, 12)
module Assistant::History
  module_function

  def messages(thread, limit)
    list = thread.messages.last(limit)
    list.each_with_index.filter_map do |message, index|
      next if unanswered?(message, list[index + 1])

      { role: message['role'], content: [message['content'], *notes(message)].compact_blank.join("\n") }
    end
  end

  def unanswered?(message, following)
    message['role'] == 'user' && (following.nil? || following['role'] == 'user')
  end

  def notes(message)
    proposals = Array(message['proposals']).map do |p|
      "[Propuse #{p['type']}: #{p['labels'].to_h.values.compact.join(', ')} — #{p['status']}]"
    end
    guides = Array(message['guides'])
    [*proposals, (guides.any? ? "[Guías: #{guides.join(', ')}]" : nil), people_note(message, 'team', 'Equipo', 'user_id'),
     people_note(message, 'clients', 'Clientes', 'contact_id'), people_note(message, 'files', 'Archivos', 'file_id')].compact
  end

  def people_note(message, key, label, id_name)
    rows = Array(message[key]).first(8).map { |row| "#{row['name']} = #{id_name} #{row['id']}" }
    rows.any? ? "[#{label}: #{rows.join('; ')}]" : nil
  end

  # Si el modelo copia al final los «Datos de esta plática» del prompt, o las notas de arriba
  # («[Guías: …]», «[Propuse …]»), se quitan (pasa con modelos chicos): el usuario no debe verlas.
  ECHO = /\n+[*_ ]*Datos de (?:la|esta) (?:conversaci[oó]n|pl[aá]tica)[*_ ]*:?.*\z/mi
  NOTE = /^[ \t]*\[(?:Guías|Propuse|Equipo|Clientes|Archivos)\b[^\]\n]*\][ \t]*$\n?/
  # La firma corta de la última línea: «John, 2026-11-14, viendo: my_summary.» o
  # «John, sábado 14 de noviembre de 2026, 20:30. Estás viendo: mi resumen.»
  SIGNATURE = /\n+[^\n]{0,80}\b(?:viendo|pantalla)\s*:\s*[\p{L}_ ]{1,40}\.?[ \t]*\z/i
  # 2026-12-04: también la de solo nombre y fecha: «Mariana, 2026-12-04.» o «John, viernes 04 de diciembre de 2026, 08:44.»
  DATED_SIGNATURE = /\n+[ \t]*[\p{L} ]{2,40},\s*(?:\p{L}+,?\s+){0,3}
                     (?:\d{4}-\d{2}-\d{2}|\d{1,2}\ de\ \p{L}+\ de\ \d{4})(?:,\s*\d{1,2}:\d{2})?\.?[ \t]*\z/ix

  def clean(text)
    text.to_s.sub(ECHO, '').gsub(NOTE, '').strip.sub(SIGNATURE, '').strip.sub(DATED_SIGNATURE, '').strip
  end
end
