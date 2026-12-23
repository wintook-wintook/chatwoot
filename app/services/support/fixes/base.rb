# Agente de soporte · F19 (docs/agente_soporte_plan.md §10.2). Un arreglo con botón y confirmación.
#   allowed?   ¿esta persona puede hacerlo? (el mismo permiso que la pantalla donde se haría a mano)
#   needed?    ¿el problema sigue? (si ya no, no se toca nada)
#   preview    lo que dice la tarjeta: { what:, change:, reversible: }
#   apply!     lo hace (dentro de una transacción) → { before:, after: } para la bitácora y deshacer
#   blocker    por qué ahora no se puede aunque tenga permiso (p. ej. los correos del sistema caídos); nil si se puede
#   done       lo que dice la tarjeta al terminar
#   undo!(before:, after:)  (solo los reversible?, F21) lo regresa a como estaba, con lo que guardó la bitácora
#   options    (lote 2, F22) entre qué elige la persona: [[valor, texto], …] armado aquí; nil si no hay que elegir.
#              Del navegador solo llega la opción (params['choice']) y vale solo si está en esta lista.
#   question   lo que pregunta la tarjeta junto a las opciones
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
  def blocker = nil
  def done = 'Listo: ya quedó arreglado.'
  def undo!(before:, after:) = raise(NotImplementedError)
  def options = nil
  def question = nil
  def choice = params['choice'].to_s.presence

  def choose!(value)
    raise ArgumentError, 'Elige una opción.' unless options.to_a.map { |option| option.first.to_s }.include?(value.to_s)

    params['choice'] = value.to_s
  end
end
