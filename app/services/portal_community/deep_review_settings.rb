# Dali investiga en la plática · I4 (docs/dali_investiga_en_la_platica_plan.md): community['deep_review'] del portal de Dali.
#   enabled   si las revisiones no dan la causa, investiga a fondo y contesta en el chat. Apagado de fábrica
#   no_cause  qué hacer si no la confirma: 'raise' levanta el caso solo; 'ask' le pregunta antes a la persona
module PortalCommunity::DeepReviewSettings
  DEFAULTS = { 'enabled' => false, 'no_cause' => 'raise' }.freeze
  NO_CAUSE = %w[raise ask].freeze

  module_function

  def saved(raw) = DEFAULTS.merge(raw.to_h.slice(*DEFAULTS.keys))

  def clean(raw, dali:)
    raw = raw.respond_to?(:to_h) ? raw.to_h.stringify_keys : {}
    { 'enabled' => dali && ActiveModel::Type::Boolean.new.cast(raw['enabled']) == true,
      'no_cause' => raw['no_cause'].presence_in(NO_CAUSE) || DEFAULTS['no_cause'] }
  end
end
