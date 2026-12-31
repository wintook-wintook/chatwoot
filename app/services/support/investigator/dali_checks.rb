# Dali investiga en la plática · I1 (docs/dali_investiga_en_la_platica_plan.md): el investigador usa las revisiones de Dali (Support::Checks::*),
# incluida la consulta en vivo a Meta y a los demás canales. Con los permisos de quien reportó; si no se sabe quién o ya no está en la
# empresa, los del Administrador (en una plática no: ahí se niega). No abre revisión, ni caso, ni ofrece arreglos: solo devuelve los hallazgos.
#   checks = Support::Investigator::DaliChecks.new(account, session)
#   checks.call(revision: 'channel', inbox: 'Ventas') → { con_permisos_de:, hallazgos… }
#   checks.codes_read  los hallazgos que puede citar como prueba. No cuentan un vistazo ni lo que no se pudo revisar
class Support::Investigator::DaliChecks
  CHECKS = Assistant::SupportTools::SUPPORT_CHECKS
  # Leen de un agente IA: «es del código» pide además haber revisado su mensaje (Support::Investigator::Verdict).
  ABOUT_AGENTS = %w[ai_agent conversation knowledge].freeze
  PARAMS = Assistant::SupportToolDefinitions::ALL.find { |tool| tool.dig(:function, :name) == 'support_check' }
                                                 .dig(:function, :parameters, :properties).except(:checks, :problem, :session_id).freeze
  UTC = ActiveSupport::TimeZone['UTC'] # como todo lo demás que lee el investigador

  # problems_read: los que además están mal (warn o fail); problem_texts: cómo lo dice la revisión, con sus horas en UTC
  attr_reader :codes_read, :problem_texts

  def problems_read = @problem_texts.keys.to_set

  def initialize(account, session, admin_fallback: true)
    @account = account
    @session = session
    @admin_fallback = admin_fallback
    @codes_read = Set.new
    @problem_texts = {}
  end

  def call(revision:, **args)
    raise Support::Investigator::Denied, "Esa revisión no existe. Hay: #{CHECKS.join(', ')}." unless CHECKS.include?(revision)

    report = read(revision, args.stringify_keys)
    report['findings'].to_a.each { |finding| remember(finding) }
    { con_permisos_de: asker ? 'quien reportó' : 'el Administrador', **report.symbolize_keys }
  end

  private

  # Lo llaman con la base en solo lectura (Toolbox#look). Hay datos estándar que el sistema crea la primera vez que alguien los pide (los roles de
  # la empresa, sus ajustes de casos): si falta alguno, se repite dentro de una transacción que siempre se deshace.
  def read(revision, args)
    tools.support_report(revision, args)
  rescue ActiveRecord::ReadOnlyError
    undone { tools.support_report(revision, args) }
  end

  def undone
    result = nil
    ActiveRecord::Base.while_preventing_writes(false) do
      ActiveRecord::Base.transaction(requires_new: true) do
        result = yield
        raise ActiveRecord::Rollback
      end
    end
    result
  end

  def remember(finding)
    return if finding['status'] == 'unknown' || finding['code'].end_with?('.overview')

    @codes_read << finding['code']
    return unless Support::Finding::PROBLEMS.include?(finding['status'])

    said = finding.values_at('title', 'detail', 'action').compact_blank
    @problem_texts[finding['code']] ||= said.map { |text| "#{text.delete_suffix('.')}." }.join(' ')
  end

  def tools
    @tools ||= Assistant::Tools.new(account: @account, user: member.user, grant: Access::Grant.for(member), zone: UTC).tap do |found|
      found.turn = { question: @session&.problem.to_s }
    end
  end

  def member = @member ||= asker || admin
  def asker = @asker ||= @session&.user_id && @account.account_users.find_by(user_id: @session.user_id)

  def admin
    raise Support::Investigator::Denied, 'Quien preguntó ya no está en la empresa.' unless @admin_fallback

    @account.account_users.administrator.order(:id).first || raise(Support::Investigator::Denied, 'La empresa no tiene Administrador.')
  end
end
