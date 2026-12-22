# Agente de soporte · F19 (docs/agente_soporte_plan.md §10.2). Un arreglo con botón y confirmación.
#   allowed?   ¿esta persona puede hacerlo? (el mismo permiso que la pantalla donde se haría a mano)
#   needed?    ¿el problema sigue? (si ya no, no se toca nada)
#   preview    lo que dice la tarjeta: { what:, change:, reversible: }
#   apply!     lo hace (dentro de una transacción) → { before:, after: } para la bitácora y deshacer
class Support::Fixes::Base
  attr_reader :account, :user, :grant, :params

  def initialize(account:, user:, grant:, params: {})
    @account = account
    @user = user
    @grant = grant
    @params = params.stringify_keys
  end

  def allowed? = raise(NotImplementedError)
  def needed? = raise(NotImplementedError)
  def preview = raise(NotImplementedError)
  def apply! = raise(NotImplementedError)
  def reversible? = false
end
