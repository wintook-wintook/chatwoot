# frozen_string_literal: true

# Los modelos de OpenAI de la plataforma, por grupo de trabajo. Se definen AQUÍ, en el código, igual
# para todas las cuentas: para cambiar uno se cambia esta constante y se despliega (ya no se elige
# por cuenta). En Ajustes › Tu empresa › Asistente se enseña la tabla (solo informativa).
#
# Lo que decide el grupo es qué tan caro sale un error y cuántas veces se usa:
#   dali / dali_analysis  el asistente de la plataforma (habla con el equipo; un error se corrige al momento)
#   agents                agentes 2.0, agentes listos y Seguimiento IA (habla con clientes: sigue reglas y
#                         secuencias; gpt-4o-mini se saltaba preguntas, gpt-4.1-mini no — medido el 19/11)
#   review                entrenador, juez y pruebas del probador, «Pasar a 2.0» (pocas llamadas, debe razonar)
#   builder               Constructor de CRM con Dali (arma la cuenta platicando; pocas pláticas, debe razonar)
# Los internos que ya se midieron tienen su modelo en su propio servicio (la tabla los enseña):
#   KnowledgeBase::Selector::MODEL (escoger respuestas predefinidas) y SheetQueryService (hojas en modo
#   «Datos», gpt-4o-mini escrito en #openai_chat: si se cambia allá, cambiar SHEETS aquí).
# Los agentes 1.0 usan el de su bandeja (ContactTrackings::EngineConfig).
module AiModels
  DALI = 'gpt-4o-mini'
  DALI_ANALYSIS = 'gpt-4o-mini'
  AGENTS = 'gpt-4.1-mini'
  REVIEW = 'gpt-4.1-mini'
  # Constructor de CRM con Dali (Plan-Constructor-CRM): es la venta y la primera impresión; pocas pláticas por cuenta.
  BUILDER = 'gpt-4.1'
  SHEETS = 'gpt-4o-mini' # el que usa SheetQueryService (solo para la tabla)

  # Los que OpenAI apaga (developers.openai.com/api/docs/deprecations, 31/12/2026) y su reemplazo oficial.
  SHUTDOWN = { 'gpt-3.5-turbo' => '2026-10-23', 'gpt-4-turbo' => '2026-10-23', 'gpt-4o' => '2027-01-14', 'gpt-4o-mini' => '2027-01-14',
               'gpt-4.1' => '2027-01-14', 'gpt-4.1-mini' => '2027-01-14' }.freeze
  REPLACEMENT = 'gpt-6-luna'
  # Cuánto razona cada uno si quien llama no lo dice. gpt-6.2-sol no se puede apagar.
  EFFORT = { 'gpt-6-luna' => 'none', 'gpt-6.1-terra' => 'none', 'gpt-6.2-sol' => 'low' }.freeze

  module_function

  # El modelo que se usa hoy: el que se pide o, si ya lo apagaron (desde un día antes, por la hora), su reemplazo.
  def current(name)
    off = SHUTDOWN[name.to_s]
    off && Date.current >= Date.parse(off) - 1 ? REPLACEMENT : name.to_s
  end

  def effort(name) = EFFORT.fetch(name, 'low')

  # La tabla para Ajustes: { key, model } por grupo (los textos los pone la pantalla).
  def table
    [
      { key: 'dali', model: DALI },
      { key: 'dali_analysis', model: DALI_ANALYSIS },
      { key: 'agents', model: AGENTS },
      { key: 'review', model: REVIEW },
      { key: 'builder', model: BUILDER },
      { key: 'canned_selector', model: KnowledgeBase::Selector::MODEL },
      { key: 'sheets', model: SHEETS },
      { key: 'agents_v1', model: nil },
      { key: 'other', model: ENV.fetch('OPENAI_GPT_MODEL', Cases::Ai::BaseService::DEFAULT_MODEL) }
    ]
  end
end
