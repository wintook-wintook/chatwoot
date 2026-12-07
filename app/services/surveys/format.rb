# frozen_string_literal: true

# Plan-Encuestas — una respuesta en palabras («9 de 10», «Sí», «4 de 5»).
module Surveys::Format
  OUT_OF = { 'nps' => 10, 'rating' => 5, 'ces' => 7 }.freeze

  module_function

  def value(answer)
    value = answer['value']
    case answer['type']
    when 'nps', 'rating', 'ces' then "#{value} de #{OUT_OF[answer['type']]}"
    when 'yesno' then value == 'yes' ? 'Sí' : 'No'
    when 'staff' then User.find_by(id: value)&.name || value.to_s
    else value.to_s
    end
  end
end
