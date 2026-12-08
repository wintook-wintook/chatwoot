# frozen_string_literal: true

# Escalamiento: los textos del aviso (campanita, push) y de la línea de actividad en la conversación.
# meta: { level:, minutes:, contact:, inbox:, previous:, reassigned:, ai:, fixed_owner: }
module Conversations::Escalation::Texts
  module_function

  def duration(minutes)
    minutes = minutes.to_i
    return "#{minutes} min" if minutes < 60
    return "#{minutes / 60} h #{minutes % 60} min".sub(' 0 min', '') if minutes < 1440

    "#{minutes / 1440} d #{(minutes % 1440) / 60} h".sub(' 0 h', '')
  end

  def title(meta, display_id)
    meta = meta.to_h.with_indifferent_access
    contact = meta[:contact].presence || 'El cliente'
    time = duration(meta[:minutes])
    if meta[:level].to_i >= 2
      "⚠️ Escalada: #{contact} espera respuesta (conversación ##{display_id})"
    elsif meta[:ai]
      "La IA no ha contestado a #{contact} en #{time} (conversación ##{display_id})"
    else
      "#{contact} lleva #{time} esperando respuesta (conversación ##{display_id})"
    end
  end

  def body(meta)
    meta = meta.to_h.with_indifferent_access
    text = "Lleva #{duration(meta[:minutes])} sin respuesta en #{meta[:inbox]}."
    return "#{text} Revisa la conversación." if meta[:level].to_i < 2

    text += " Le tocaba a #{meta[:previous]}." if meta[:previous].present?
    return "#{text} Ahora es tuya." if meta[:reassigned]
    return "#{text} Es de un cliente con responsable fijo: dale seguimiento con él." if meta[:fixed_owner]

    "#{text} Te toca darle seguimiento."
  end

  # La línea en la conversación (actividad: no cuenta como respuesta al cliente).
  def activity(meta, names)
    meta = meta.to_h.with_indifferent_access
    time = duration(meta[:minutes])
    who = names.to_sentence(two_words_connector: ' y ', last_word_connector: ' y ')
    return "La IA no ha contestado en #{time}: se avisó a #{who}." if meta[:ai] && meta[:level].to_i < 2
    return "Lleva #{time} esperando respuesta: se avisó a #{who}." if meta[:level].to_i < 2

    "Lleva #{time} esperando respuesta: se escaló a #{who}#{' y se le asignó' if meta[:reassigned]}."
  end
end
