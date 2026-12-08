# frozen_string_literal: true

# Plan-Encuestas — plantillas de encuestas (por uso y por giro) para no empezar en blanco. Las usa la pantalla
# («Nueva desde plantilla») y el Constructor (pieza «surveys»).
module Surveys::Presets
  WHY = { 'type' => 'open', 'text' => '¿Qué podríamos hacer mejor?', 'required' => false }.freeze

  ALL = [
    { 'preset' => 'nps', 'name' => 'Recomendación (NPS)', 'for' => 'Cualquier giro: cada 3 meses a tus clientes',
      'settings' => { 'every_days' => 90, 'promoter' => { 'referral' => true } },
      'questions' => [{ 'key' => 'nps', 'type' => 'nps', 'text' => 'Del 0 al 10, ¿qué tan probable es que nos recomiendes con un amigo o colega?' },
                      { 'key' => 'why', 'type' => 'open', 'text' => '¿Qué es lo principal por lo que nos diste esa calificación?',
                        'required' => false }] },
    { 'preset' => 'service', 'name' => 'Satisfacción del servicio', 'for' => 'Al cerrar un caso de servicio o soporte',
      'trigger' => 'case_closed',
      'questions' => [{ 'key' => 'rating', 'type' => 'rating', 'text' => '¿Cómo calificas el servicio que te dimos?' },
                      { 'key' => 'ces', 'type' => 'ces', 'text' => 'Del 1 al 7, ¿qué tan fácil fue resolver lo que necesitabas?' },
                      WHY.merge('key' => 'why', 'show_if' => { 'key' => 'rating', 'below' => 4 })] },
    { 'preset' => 'workshop', 'name' => 'Entrega en taller', 'for' => 'Taller: al entregar el equipo',
      'trigger' => 'case_closed',
      'questions' => [{ 'key' => 'rating', 'type' => 'rating', 'text' => '¿Cómo calificas la reparación de tu equipo?' },
                      { 'key' => 'on_time', 'type' => 'yesno', 'text' => '¿Te lo entregamos en la fecha que te dijimos?', 'low' => 'no' },
                      WHY.merge('key' => 'why')] },
    { 'preset' => 'visit', 'name' => 'Visita del técnico o vendedor', 'for' => 'Al reportar una visita agendada',
      'trigger' => 'visit_done',
      'questions' => [{ 'key' => 'rating', 'type' => 'rating', 'text' => '¿Cómo calificas la visita de quien te atendió?' },
                      { 'key' => 'punctual', 'type' => 'yesno', 'text' => '¿Llegó a la hora acordada?', 'low' => 'no' },
                      WHY.merge('key' => 'why', 'show_if' => { 'key' => 'rating', 'below' => 4 })] },
    { 'preset' => 'purchase', 'name' => 'Después de la compra', 'for' => 'Ventas: al ganar la venta',
      'trigger' => 'case_stage',
      'questions' => [{ 'key' => 'rating', 'type' => 'rating', 'text' => '¿Cómo fue tu experiencia de compra con nosotros?' },
                      { 'key' => 'reason', 'type' => 'choice', 'text' => '¿Qué fue lo que más te convenció?',
                        'options' => ['El precio', 'La atención', 'La rapidez', 'La calidad', 'Nos recomendaron'] },
                      WHY.merge('key' => 'why', 'show_if' => { 'key' => 'rating', 'below' => 4 })] },
    { 'preset' => 'event', 'name' => 'Después del evento', 'for' => 'Eventos y cursos: a quien asistió',
      'trigger' => 'event_attended',
      'questions' => [{ 'key' => 'rating', 'type' => 'rating', 'text' => '¿Qué te pareció el evento?' },
                      { 'key' => 'again', 'type' => 'yesno', 'text' => '¿Te gustaría que te invitemos al siguiente?', 'low' => 'no' },
                      { 'key' => 'topics', 'type' => 'open', 'text' => '¿De qué tema te gustaría el próximo?', 'required' => false }] },
    { 'preset' => 'renewal', 'name' => 'Antes de renovar', 'for' => 'Contratos y pólizas: antes de que venzan',
      'trigger' => 'contract_renewal', 'settings' => { 'every_days' => 180 },
      'questions' => [{ 'key' => 'nps', 'type' => 'nps', 'text' => 'Del 0 al 10, ¿qué tan probable es que nos recomiendes?' },
                      { 'key' => 'renew', 'type' => 'yesno', 'text' => '¿Piensas renovar con nosotros?', 'low' => 'no' },
                      WHY.merge('key' => 'why')] },
    { 'preset' => 'interview', 'name' => 'Entrevista de diagnóstico', 'for' => 'La llena tu equipo platicando con el cliente',
      'questions' => [{ 'key' => 'need', 'type' => 'open', 'text' => '¿Qué necesita resolver el cliente?' },
                      { 'key' => 'urgency', 'type' => 'choice', 'text' => '¿Para cuándo lo necesita?',
                        'options' => ['Esta semana', 'Este mes', 'En 3 meses', 'Sin fecha'] },
                      { 'key' => 'budget', 'type' => 'yesno', 'text' => '¿Tiene presupuesto asignado?' },
                      { 'key' => 'decision', 'type' => 'open', 'text' => '¿Quién más decide la compra?', 'required' => false }] }
  ].freeze

  def self.all = ALL

  def self.find(key) = ALL.find { |p| p['preset'] == key.to_s }

  # Crea la encuesta de la plantilla (y su disparador si la plantilla lo trae y se pide).
  def self.create!(account, key, user: nil, with_trigger: false, conditions: {})
    preset = find(key) || raise(ArgumentError, 'Plantilla desconocida')
    survey = Survey.create!(account: account, name: preset['name'], description: preset['for'], preset: key,
                            questions: preset['questions'], settings: preset['settings'].to_h, created_by: user)
    survey.survey_triggers.create!(account: account, event: preset['trigger'], conditions: conditions) if with_trigger && preset['trigger']
    survey
  end
end
