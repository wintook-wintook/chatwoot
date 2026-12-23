# Con qué nombre contesta el chat de un portal (docs/soporte_eficiente_plan.md E1): portal.community['agent_name'].
module PortalCommunity::AgentName
  DEFAULT = 'Dali Soporte'.freeze
  MAX = 40

  # En una línea y corto; vacío → el de siempre.
  def self.clean(raw) = raw.to_s.squish.first(MAX).strip.presence || DEFAULT
end
