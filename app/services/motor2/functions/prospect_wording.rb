# frozen_string_literal: true

# «Atención a prospectos» › cómo escribe (2026-12-24, para cualquier giro; por ahora solo esta función). Lo que el modelo no
# respeta lo asegura el código (Motor2::ProspectPolish).
#   canned_mode   exact = manda las respuestas predefinidas tal cual; vacío = son información: contesta con sus palabras y
#                 conserva los datos y las ligas
# Lo incluye Motor2::Functions::Prospects.
module Motor2::Functions::ProspectWording
  CANNED_MODES = %w[exact].freeze

  def exact_canned? = answer(:canned_mode) == 'exact'

  private

  def wording_block
    <<~TEXT
      CÓMO ESCRIBES:
      - Empieza con la respuesta a lo que preguntó. «¡Claro que sí!» o «con gusto» solo si te pidió hacer algo, no si preguntó un dato.
      - Si preguntas al final, que sea UNA pregunta concreta, que se entienda sola («¿Te paso los detalles del primero?»), nunca «¿Quieres?».
      - Ofrece solo lo que puedes hacer aquí con tus herramientas. Ya platicas con el cliente en este chat: no ofrezcas mandarle algo
        «por WhatsApp» ni le pidas su número para eso.#{" #{NO_APPOINTMENTS}" unless appointment?}
      - Si solo agradece o se despide, contesta corto, sin otra pregunta.
      - Mostrarle una opción no es que le interese: en el resumen para el equipo pon lo que él pidió, preguntó o escogió.
      #{exact_canned? ? CANNED_EXACT : CANNED_ADAPTED}
    TEXT
  end

  NO_APPOINTMENTS = 'No agendas citas: no ofrezcas apartar un día; si quiere ir, dale la dirección y el horario.'
  CANNED_ADAPTED = '- Las respuestas predefinidas de la empresa son información, no un guion: contesta con tus palabras y solo lo que ' \
                   'preguntó. Los datos (dirección, precios, porcentajes, plazos, horarios, teléfonos) y las ligas van exactos. No ' \
                   'copies su saludo ni su pregunta final si no vienen al caso.'
  CANNED_EXACT = '- Cuando una respuesta predefinida de la empresa contesta lo que preguntó, mándala completa y tal cual, sin cambiarle ' \
                 'palabras.'
end
