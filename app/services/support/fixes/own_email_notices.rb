# A6 (docs/agente_soporte_plan.md §10.2): encender tus propios avisos por correo que la revisión de acceso (F17)
# encontró apagados. Solo toca tus preferencias de notificación en esta cuenta; se puede deshacer.
class Support::Fixes::OwnEmailNotices < Support::Fixes::Base
  def allowed? = user.present? && account.account_users.exists?(user_id: user.id)
  def needed? = off.any?
  def reversible? = true

  def preview
    { what: "Encender tus avisos por correo: #{off.values.map { |label| "«#{label}»" }.join(', ')}",
      change: 'Apagados → Encendidos', reversible: true }
  end

  def apply!
    before = setting.selected_email_flags.map(&:to_s)
    setting.selected_email_flags = (setting.selected_email_flags + off.keys.map { |type| :"email_#{type}" }).uniq
    setting.save!
    { before: { 'email_flags' => before }, after: { 'email_flags' => setting.reload.selected_email_flags.map(&:to_s) } }
  end

  # Solo apaga los que encendió el arreglo; lo que la persona cambió después a mano se respeta.
  def undo!(before:, after:)
    added = after['email_flags'].to_a - before['email_flags'].to_a
    setting.selected_email_flags = setting.selected_email_flags.reject { |flag| added.include?(flag.to_s) }
    setting.save!
  end

  private

  def setting = @setting ||= user.notification_settings.find_or_create_by!(account_id: account.id)
  def off = Support::Checks::Access::KEY_TYPES.reject { |type, _label| setting.public_send("email_#{type}") }
end
