# Soporte · primera respuesta de Dali (docs/dali_primera_respuesta_plan.md P1): el agente sin una conversación señalada. Tiene lo que usan
# SetupOne, SetupTwo y Abilities de un Turn, pero sin mensaje ni respuesta: solo se revisa cómo está armado hoy.
class Support::TurnReview::Unpointed
  attr_reader :account, :template, :about

  def initialize(account, template, about:)
    @account = account
    @template = template
    @about = about.to_s
  end

  def engine = Motor2.on?(@template) ? '2' : '1'
  def prompt = @template.complementary_prompt.to_s
  def routes = @routes ||= ContactTrackings::RouteMap.parse(prompt).routes
  def trace = {}
  def tracking = nil
  def reply = nil
  def incoming = nil
  def route = nil
end
