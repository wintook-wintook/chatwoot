# Agente de soporte · capa ③: textos de config/support/screen_errors.yml (qué se intentaba y qué hacer).
module Support::ScreenTexts
  PATH = Rails.root.join('config/support/screen_errors.yml')

  module_function

  def data = @data ||= YAML.safe_load_file(PATH).freeze

  # Sin texto propio: el verbo, y en qué sección si se sabe; nunca el nombre interno («routes › create»).
  def action_label(resource, action)
    exact = data['actions']["#{resource}.#{action}"]
    return exact if exact

    section = data['sections'][resource.to_s]
    "#{data['verbs'].fetch(action.to_s, 'terminar lo que hacías')}#{" en #{section}" if section}"
  end

  # { action:, where: } para un recurso y motivo; si no hay pista del recurso, por motivo o por tipo de error.
  def hint(resource, reason, fields = [])
    specific = data['hints']["#{resource}.#{reason}"]
    return specific.symbolize_keys.slice(:action, :where) if specific

    generic = data['reasons'][reason] || data['errors'][Array(fields).first.to_h['error']]
    generic ? { action: generic } : {}
  end

  # «Correo electrónico» en lugar de «email», con el nombre del modelo del recurso.
  def attribute_name(resource, attribute)
    model = resource.to_s.classify.safe_constantize
    model.respond_to?(:human_attribute_name) ? model.human_attribute_name(attribute) : attribute.to_s.humanize
  end
end
