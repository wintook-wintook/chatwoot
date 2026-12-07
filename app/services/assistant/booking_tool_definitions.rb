# frozen_string_literal: true

# Asistente (Dali) — Plan-Agenda-Citas: agendar con tipos de cita. Lo que hace vive en Assistant::BookingTools.
module Assistant::BookingToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('booking_slots', 'Horarios libres de un TIPO DE CITA de la cuenta (Agenda › Tipos de cita), con sus reglas y quién ' \
                          'atiende. Úsala antes de proponer una cita de un tipo («agéndale a Mario una limpieza facial»): para citas de un ' \
                          'tipo usa esto y propose_booking, no propose_meeting (que es para reuniones sueltas del equipo).',
         { appointment_type: D.str('El tipo de cita (nombre o id)'), desde: D.str('YYYY-MM-DD o YYYY-MM-DDTHH:MM (opcional)'),
           con: D.str('Con quién, si lo pidió y el tipo deja elegir') }, %w[appointment_type]),
    D.fn('propose_booking', 'Propone agendar una cita de un tipo en un horario que salió en booking_slots. Requiere confirmación.',
         { appointment_type_id: D.int('Id del tipo (de booking_slots)'), contact_id: D.int('Id del contacto'),
           starts_at: D.str('El inicio tal como salió en booking_slots'), user_id: D.int('Con quién (user_id de booking_slots)'),
           notes: D.str('Notas') }, %w[appointment_type_id contact_id starts_at])
  ].freeze
end
