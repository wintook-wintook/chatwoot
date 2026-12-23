# A1 (docs/agente_soporte_plan.md §10.2): volver a mandar la invitación a un compañero que no la ha aceptado (F17).
# Lo mismo que «Reenviar» del perfil; solo el Administrador. Si los correos del sistema están caídos no se ofrece: no
# llegaría. Para no mandarle varias seguidas, no se ofrece si se le mandó hace menos de 10 minutos.
class Support::Fixes::ResendInvitation < Support::Fixes::Base
  AGAIN_AFTER = 10.minutes

  def allowed? = grant.admin?
  def blocker = ('Los correos del sistema no están saliendo: la invitación no le llegaría. Levanta un caso.' if Support::Checks::System.mail_down?)
  def needed? = person.present? && !person.confirmed? && (person.confirmation_sent_at.nil? || person.confirmation_sent_at < AGAIN_AFTER.ago)
  def done = "Listo: le volví a mandar la invitación a #{person.email}."

  def preview
    { what: "Volver a mandar la invitación a «#{person.name}» (#{person.email})", change: 'Le llega un correo para entrar',
      reversible: false }
  end

  def apply!
    before = person.confirmation_sent_at&.iso8601
    person.send_confirmation_instructions
    { before: { 'confirmation_sent_at' => before }, after: { 'confirmation_sent_at' => person.reload.confirmation_sent_at&.iso8601 } }
  end

  private

  def person = @person ||= account.users.find_by(id: params['user_id'])
end
