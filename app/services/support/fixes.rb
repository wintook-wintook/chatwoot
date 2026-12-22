# Agente de soporte · F19 (docs/agente_soporte_plan.md §10.2, D16): los arreglos que Dali puede hacer con botón y
# confirmación. Cada uno (Support::Fixes::Base) dice si la persona puede (el mismo permiso que la pantalla, D16d), si el
# problema sigue, qué va a cambiar (la tarjeta), lo aplica y guarda el antes para deshacer (F21).
# Nunca: permisos, borrar, dinero, servicios de afuera ni mandar algo nuevo a un cliente (§10.2).
module Support::Fixes
  REGISTRY = {
    'resend_invitation' => 'Support::Fixes::ResendInvitation', # A1
    'retry_messages' => 'Support::Fixes::RetryMessages', # A2
    'knowledge_resync' => 'Support::Fixes::KnowledgeResync', # A3
    'canned_retry' => 'Support::Fixes::CannedRetry', # A3
    'reset_assignment_queue' => 'Support::Fixes::ResetAssignmentQueue', # A4
    'enable_csat' => 'Support::Fixes::EnableCsat', # A5
    'own_email_notices' => 'Support::Fixes::OwnEmailNotices', # A6 (piloto de F19)
    'rule_target' => 'Support::Fixes::RuleTarget', # B1 (F22)
    'funnel_entry_inbox' => 'Support::Fixes::FunnelEntryInbox', # B2 (F22)
    'publish_article' => 'Support::Fixes::PublishArticle' # B3 (F22)
  }.freeze

  module_function

  def build(key, account:, user:, grant:, params: {})
    name = REGISTRY[key.to_s]
    name&.constantize&.new(account: account, user: user, grant: grant, params: params.to_h)
  end
end
