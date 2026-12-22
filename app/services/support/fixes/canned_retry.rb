# A3 (docs/agente_soporte_plan.md §10.2): reintentar las respuestas predefinidas que no se pudieron vectorizar (F14).
# Lo mismo que «Reintentar» de la lista; con permiso para editar Agentes IA.
class Support::Fixes::CannedRetry < Support::Fixes::Base
  MAX = 200

  def allowed? = grant.writable?('ai_agents')
  def needed? = failed.exists?
  def done = 'Listo: se están vectorizando otra vez. Si vuelven a fallar, revisa tu saldo de OpenAI.'

  def preview
    { what: "Reintentar #{failed.count} respuestas predefinidas que no se pudieron vectorizar", change: 'Con falla → Vectorizando',
      reversible: false }
  end

  def apply!
    ids = failed.limit(MAX).pluck(:id)
    account.canned_responses.where(id: ids).find_each(&:queue_embedding!)
    { before: { 'canned_response_ids' => ids, 'embedding_status' => 'failed' }, after: { 'embedding_status' => 'pending' } }
  end

  private

  def failed = account.canned_responses.where(embedding_status: 'failed')
end
