# A3 (docs/agente_soporte_plan.md §10.2): volver a sincronizar un Doc o una Hoja de Google de la Base de Conocimiento
# que falló, se atoró o nunca se sincronizó (F14). Lo mismo que «Sincronizar ahora»; con permiso para editar Agentes IA.
class Support::Fixes::KnowledgeResync < Support::Fixes::Base
  JOBS = { 'google_doc' => 'GoogleDocSyncJob', 'google_sheet' => 'GoogleSheetSyncJob' }.freeze

  def allowed? = grant.writable?('ai_agents') && source.present?
  def blocker = (openai_key? ? nil : 'Falta activar OpenAI en la cuenta (Ajustes › Integraciones): sin eso no se puede sincronizar.')
  def done = "Listo: «#{source.name}» se está sincronizando. Tarda unos minutos."

  def needed?
    return false unless source
    return true if source.sync_status == 'error'
    return source.updated_at < Support::Checks::Knowledge::STUCK.ago if source.sync_status == 'syncing'

    source.last_synced_at.nil?
  end

  def preview = { what: "Volver a sincronizar «#{source.name}»", change: 'Vuelve a leer el archivo de Google', reversible: false }

  def apply!
    before = source.sync_status
    JOBS.fetch(source.source_type).constantize.perform_later(action: 'upsert', source_id: source.id, account_id: account.id)
    source.update!(sync_status: 'syncing')
    { before: { 'sync_status' => before }, after: { 'sync_status' => 'syncing' } }
  end

  private

  def source = @source ||= account.knowledge_sources.where(source_type: JOBS.keys).find_by(id: params['source_id'])
  def openai_key? = account.hooks.exists?(app_id: 'openai', status: 'enabled')
end
