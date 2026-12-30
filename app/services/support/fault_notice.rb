# Fallas conocidas · K3 (docs/dali_fallas_conocidas_plan.md): avisar que una falla nuestra ya quedó, a quien la reportó o le salió (D3).
#   notice = Support::FaultNotice.new(ticket)     el caso «Falla nuestra»
#   notice.pending                                a quién falta avisarle (Recipient), sin quien ya no está en esa empresa
#   notice.suggested_text                         el texto que se propone; la persona lo corrige
#   notice.summary                                lo que enseña el recuadro del caso (K5): cuántas personas, a cuántas falta avisar y qué contestaron
#   notice.send!(text:, published: true, by: user) → cuántos avisos salieron. Dos clics no avisan dos veces
# Lo dispara una persona (D1) y solo si la corrección ya está publicada: cerrar el caso no avisa. Marca la falla como corregida (fixed_at).
class Support::FaultNotice
  META = Support::SystemFault::META
  SCOPE = 'support.fault_notice'.freeze
  Error = Class.new(StandardError)
  Recipient = Struct.new(:user_id, :account_id, :session_id, keyword_init: true)

  def initialize(ticket)
    @ticket = ticket
  end

  def pending
    told = @ticket.support_fault_notices.where(fixed_at: fixed_at).pluck(:user_id)
    recipients.reject { |who| told.include?(who.user_id) }
  end

  # unreachable: ya no están en su empresa, o no se supo quién era.
  def summary
    people = Support::SystemFault.affected(@ticket).uniq { |row| row['user_id'] || row }.size
    answers = @ticket.support_fault_notices.where(fixed_at: fixed_at).group(:answer).count
    { people: people, pending: pending.size, unreachable: [people - recipients.size, 0].max, told: answers.values.sum,
      worked: answers['worked'].to_i, still: answers['still'].to_i }
  end

  def available? = fault? && Support::Escalation.portal&.account_id == @ticket.account_id

  def suggested_text = Support::Escalation.in_portal_locale { suggestion }

  def send!(text:, published:, by: nil)
    raise Error, t(:not_a_fault) unless available?
    raise Error, t(:not_published) unless published == true
    raise Error, t(:text) unless text.to_s.strip.length.between?(1, SupportFaultNotice::CONTENT_MAX)

    notices = @ticket.with_lock { create_notices(text.strip, by) }
    notices.each { |notice| Support::FaultNoticeJob.perform_later(notice) }
    notices.size
  end

  private

  def t(key, **) = I18n.t("#{SCOPE}.#{key}", **)
  def fault = @ticket.metadata.to_h[META].to_h
  def fault? = fault.present?
  def fixed_at = Support::KnownFault.new(@ticket).fixed_at

  def create_notices(text, author)
    raise Error, t(:nobody) if (people = pending).empty?

    @ticket.update!(metadata: @ticket.metadata.merge(META => fixed)) if fixed_at.nil?
    created = people.map do |who|
      @ticket.support_fault_notices.create!(account_id: who.account_id, user_id: who.user_id, content: text, fixed_at: fixed_at,
                                            support_session: SupportSession.find_by(id: who.session_id))
    end
    Support::Escalation.in_portal_locale { @ticket.add_internal_note!(content: t(:note, count: created.size, text: text), actor: author) }
    created
  end

  # Con qué versión: lo que truene con una anterior no es que haya vuelto (Support::FaultReturn).
  def fixed = fault.except('returned_at').merge('fixed_at' => Time.current.iso8601, 'fixed_version' => GIT_HASH)

  # Una vez cada quien, aunque le haya pasado varias veces o en dos empresas.
  def recipients
    rows = Support::SystemFault.affected(@ticket).filter_map { |row| recipient(row) }.uniq(&:user_id)
    members = AccountUser.where(user_id: rows.map(&:user_id)).pluck(:user_id, :account_id)
    rows.select { |who| members.include?([who.user_id, who.account_id]) }
  end

  # El caso que se levantó pidiendo una persona no tiene revisión: es de quien platicaba.
  def recipient(row)
    user_id = row['user_id'] || (row['case_ticket_id'] && asked_by(row['case_ticket_id']))
    Recipient.new(user_id: user_id, account_id: row['account_id'], session_id: row['session_id']) if user_id
  end

  def asked_by(case_id)
    PortalChat.joins(:messages).where(portal_chat_messages: { case_ticket_id: case_id }).where.not(user_id: nil).pick(:user_id)
  end

  # Con el nombre de la pantalla si se sabe; nunca archivos ni empresas.
  def suggestion
    key = fault['key'].to_s
    return t(:suggested_queue) if key == 'system.queue'
    return t(:suggested) unless key.start_with?(Support::SystemFault::SERVER_ERROR)

    resource, _, action = key.delete_prefix(Support::SystemFault::SERVER_ERROR).rpartition('.')
    t(:suggested_screen, action: Support::ScreenTexts.action_label(resource, action))
  end
end
