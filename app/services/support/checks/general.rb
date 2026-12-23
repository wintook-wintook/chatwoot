# Soporte eficiente · F5 (docs/soporte_eficiente_plan.md), la red general: para lo que ninguna otra revisión cubre. Junta los errores
# que le salieron en pantalla, las fallas del servidor y las colas, y qué cambió hace poco en la configuración.
#   Support::Checks::General.new(account:, user:, grant:, zone:).call(days: 7, mail: false)
# Si no sale nada, lo dice: que no haya errores no quiere decir que funcione bien.
class Support::Checks::General
  def initialize(account:, user:, grant:, zone: Time.zone)
    @scope = { account: account, user: user, grant: grant, zone: zone }
  end

  def call(days: 7, mail: false)
    found = screen(days) + Support::Checks::System.new(**@scope).call(hours: days.to_i * 24, mail: mail).findings
    found = found.select(&:problem?)
    # Con una falla a la vista los cambios solo distraen.
    found = [nothing, *Support::Checks::Changes.new(**@scope).call(days: days)] if found.empty?
    Support::Report.new(check: 'general', target: 'Revisión general', findings: found)
  end

  private

  def screen(days) = Support::Checks::ScreenErrors.new(**@scope.except(:grant)).call(days: days).findings

  def nothing
    Support::Finding.new(code: 'general.nothing_found', status: 'ok', title: 'No hay errores en tu pantalla ni fallas del sistema',
                         detail: 'No tengo una revisión específica para esto: que no haya errores no quiere decir que funcione bien. Los cambios ' \
                                 'recientes son pistas, no la causa.')
  end
end
