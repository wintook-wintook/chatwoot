# Dali Soporte por canales · C3: las opciones de una respuesta, sin los botones del Centro de ayuda. La persona presiona el botón del
# canal, escribe el número o lo dice con sus palabras; aquí se vuelve el texto exacto que esperan Dali y sus reglas.
module DaliChannels::Choices
  NUMBER = /\A(?:la |el |opci[oó]n |#)?(\d{1,2})\s*[).]?\z/i

  module_function

  def numbered(choices) = choices.map.with_index(1) { |choice, number| "#{number}) #{choice}" }.join("\n")

  # «Hablar con una persona» no cabe en un botón de WhatsApp.
  def short(choice)
    choice == I18n.t('portal_community.ui.chat_handoff') ? I18n.t("#{DaliChannels::Turn::SCOPE}.person_button") : choice
  end

  # choices: los de la última respuesta de Dali. Lo que no es una opción se queda como está.
  def resolve(text, choices)
    said = text.to_s.squish
    number = said.match(NUMBER)&.captures&.first.to_i
    return choices[number - 1] if number.between?(1, choices.size)

    choices.find { |choice| [choice, short(choice)].any? { |option| option.casecmp?(said) } } || text
  end
end
