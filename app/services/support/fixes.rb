# Agente de soporte · F19 (docs/agente_soporte_plan.md §10.2, D16): los arreglos que Dali puede hacer con botón y
# confirmación. Cada uno (Support::Fixes::Base) dice si la persona puede (el mismo permiso que la pantalla, D16d), si el
# problema sigue, qué va a cambiar (la tarjeta), lo aplica y guarda el antes para deshacer (F21).
# Nunca: permisos, borrar, dinero, servicios de afuera ni mandar algo nuevo a un cliente (§10.2).
module Support::Fixes
  REGISTRY = {
    'own_email_notices' => 'Support::Fixes::OwnEmailNotices' # A6 (piloto de F19)
  }.freeze

  module_function

  def build(key, account:, user:, grant:, params: {})
    name = REGISTRY[key.to_s]
    name&.constantize&.new(account: account, user: user, grant: grant, params: params.to_h)
  end
end
