# Dali investiga en la plática · I2 (docs/dali_investiga_en_la_platica_plan.md D2 y D5): qué herramientas tiene cada investigación.
#   de un caso (la lee el equipo de soporte)       todas
#   de una plática, pregunta un Administrador       todas menos agent_repeat, que gasta la IA de la empresa
#   de una plática, pregunta alguien más            solo las revisiones, que ya respetan sus permisos, y el código
# Las que leen tablas o agentes traen datos de toda la empresa: por eso no se le dan a quien no es Administrador.
class Support::Investigator::Reach
  SPENDS = %w[agent_repeat].freeze
  OWN = %w[revisar search_code read_code].freeze

  def initialize(investigation)
    @investigation = investigation
  end

  def tools
    @tools ||= if !@investigation.from_chat? then all
               elsif member.nil? then []
               elsif member.administrator? then all - SPENDS
               else
                 OWN
               end
  end

  def allows?(name) = tools.include?(name)

  # Solo lo que esa persona puede ver.
  def own_only? = @investigation.from_chat? && !member&.administrator?

  private

  def all = Support::Investigator::Toolbox::TOOLS.keys

  # Se mira al empezar a investigar, no al pedirla: pudo dejar la empresa o cambiar de rol.
  def member
    return @member if defined?(@member)

    @member = @investigation.account.account_users.find_by(user_id: @investigation.requested_by_id)
  end
end
