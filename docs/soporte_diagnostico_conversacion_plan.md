# Diagnóstico de una conversación en soporte — plan corto

Versión 1.0 · 23/12/2026 · rama `feat/soporte_diagnostico_conversacion` (desde develop 8d00c26af)

## Qué se pidió

Pasan el número o la liga de una conversación y señalan un error. La falla puede ser del canal, de la campaña, del agente
IA o de cualquier función ligada a esa conversación. Antes Dali tenía que adivinar qué revisión correr y no veía los
mensajes, así que no podía ubicar «este mensaje salió mal».

## Qué se hace

- **`Support::Checks::Conversation`** (revisión `conversation`, en el chat del Centro de ayuda y en Dali del panel): revisa
  junto el estado de la conversación, sus mensajes que no salieron, el agente IA, la campaña y qué pasó con ese contacto, las
  automatizaciones que corrieron, fallaron o no se cumplieron ahí, el canal a fondo, la cita y los casos. Cada hallazgo
  dice de dónde viene. Una parte que falla no tumba a las demás.
- **`Support::ConversationLog`**: los últimos 20 mensajes (o los de alrededor del que trae la liga, `?messageId=`), con quién
  mandó cada uno, si salió y su error.
- **`revisar_conversacion`** en el chat, con el error que señala. Se aceptan las ligas desde bandeja, etiqueta, equipo,
  carpeta, menciones y la de un mensaje.
- Un asunto nuevo abre su propia revisión: antes se mezclaba con la anterior.

## Privacidad

- Solo si la persona ve esa conversación (su rol y sus bandejas).
- Los mensajes van al modelo sin correos ni teléfonos y no se guardan en la revisión ni en el caso.

## Límites

- Las automatizaciones guardan sus últimas 20 ejecuciones, 7 días; solo las ve el Administrador.
- Los mensajes que no salieron se revisan 30 días hacia atrás.
