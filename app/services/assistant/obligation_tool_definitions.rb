# frozen_string_literal: true

# Asistente (Dali) — calendario de obligaciones (Plan-Organizador-Sectores F2). Lo que hace vive en Assistant::ObligationTools.
module Assistant::ObligationToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('obligations_due', 'Obligaciones de los clientes (declaraciones, DIOT, IMSS…) que siguen pendientes y vencen en ' \
                            'los próximos días o ya vencieron. Úsala con «¿qué obligaciones vencen esta semana?», ' \
                            '«¿qué me falta presentar?». mine: solo las que tiene a su cargo quien pregunta.',
         { days: D.int('Días hacia adelante, por omisión 7'), mine: { type: 'boolean' } })
  ].freeze
end
