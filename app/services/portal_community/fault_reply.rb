# Fallas conocidas · K4 (docs/dali_fallas_conocidas_plan.md): lo que contesta al aviso de que una falla nuestra ya quedó. Lo decide el
# código, no el modelo, y solo si es lo último que se dijo en la plática.
#   .choices                los botones del aviso, los mismos que después de un diagnóstico (PortalCommunity::SupportOutcome)
#   reply(history, text)    «Ya quedó»: queda resuelta su revisión · «Sigue igual»: reabre el caso y avisa a su responsable (D8)
#   answers?(history, text) ¿contesta a un aviso?
class PortalCommunity::FaultReply
  SCOPE = 'portal_community.chat.fault_notice'.freeze
  OUTCOME = PortalCommunity::SupportOutcome

  def self.choices = %i[worked still].map { |key| I18n.t("#{OUTCOME::SCOPE}.#{key}") }

  def initialize(chat:, user:)
    @chat = chat
    @user = user
  end

  def answers?(history, text) = notice_of(history.last).present? && said(text).present?

  def reply(history, text)
    notice = notice_of(history.last)
    answer = notice && said(text)
    return if answer.nil?

    notice.answer!(answer)
    answer == 'worked' ? worked(notice) : still(notice)
    { content: I18n.t("#{SCOPE}.#{answer}"), choices: [] }
  end

  private

  # Suyo y de la empresa de la que hablan.
  def notice_of(last)
    notice = last&.role == 'assistant' ? last.support_fault_notice : nil
    notice if notice && notice.user_id == @user.id && notice.account_id == @chat.support_account_id
  end

  def said(text)
    answer = text.to_s.squish
    worked, still = self.class.choices
    return 'worked' if answer == worked || answer.match?(OUTCOME::WORKED)

    'still' if answer == still || answer.match?(OUTCOME::STILL)
  end

  def worked(notice) = notice.support_session&.fixed_by!(notice.case_ticket)

  def still(notice)
    reason = Support::Escalation.in_portal_locale { I18n.t('support.fault_notice.still', user: @user.name, company: notice.account.name) }
    Support::FaultReturn.reopen!(notice.case_ticket, reason)
  end
end
