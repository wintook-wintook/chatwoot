# frozen_string_literal: true

# Asistente (Dali) — cómo está la cuenta: módulos, IA y topes (2026-12-16). Lo que hace vive en Assistant::AccountStatusTools.
module Assistant::AccountStatusToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('account_status', 'Cómo está la cuenta de la empresa: qué módulos tiene prendidos o apagados (Agentes de IA, Tablero de ' \
                           'control, Agenda avanzada, Encuestas, Venta de unidades, Taller, Venta en ruta, Despacho contable), ' \
                           'de dónde sale su IA (su OpenAI, la IA de cortesía de Kontrolya y cuántos días le quedan, o si puede ' \
                           'activarla), el tope de archivos en conversaciones y el espacio usado. Úsala con «¿qué módulos tengo?», ' \
                           '«¿por qué no puedo delegar?», «¿cuántos días de IA me quedan?», «¿puedo mandar campañas por WhatsApp?».',
         {}),
    D.fn('whats_new', 'Las novedades de Kontrolya para este usuario (las de su rol y sus módulos): qué es nuevo y qué cambió en ' \
                      'la última versión, cuáles no ha visto y, si es Administrador, las correcciones. La versión es la fecha de ' \
                      'la entrega (2026.12.16). Úsala con «¿qué hay de nuevo?», «¿qué cambió?», «¿qué versión tengo?», «¿qué ' \
                      'se corrigió?». all: true para las últimas versiones, no solo la más nueva.',
         { all: { type: 'boolean', description: 'true: también las versiones anteriores' } })
  ].freeze
end
