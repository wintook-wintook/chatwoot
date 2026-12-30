# Dali Soporte por canales · C2 (docs/dali_soporte_canales_plan.md §4): lo mismo que contesta en el Centro de ayuda, sin lo que solo existe
# ahí: ni tarjetas «Arreglar» (D19) ni la prueba de ida y vuelta de un canal.
class PortalCommunity::ChannelAnswer < PortalCommunity::DaliAnswer
  ONLY_WEB = %w[probar_canal].freeze

  def initialize(channel:, **)
    super(**)
    @channel = channel
  end

  private

  def tools_for(member, text) = super.tap { |tools| tools.support_offer_fixes = false }

  def definitions = super.reject { |tool| ONLY_WEB.include?(tool.dig(:function, :name)) }

  # Llega en I5: aquí la respuesta tardía se manda por el canal.
  def deep_review? = false

  def offer_test(_inbox, _choices) = nil

  def system_prompt(member)
    <<~PROMPT
      #{super}
      IMPORTANTE: hablan por #{@channel}, no en la página del Centro de ayuda. Contesta en pocas líneas. Aquí no hay botones, tarjetas ni el
      selector «Empresa»: nunca digas «dale clic», «arriba» ni «abajo». No puedes arreglar nada desde aquí: di dónde se hace en el
      sistema. Para cambiar de empresa, que lo escriba («cambia a Acme»).
    PROMPT
  end
end
