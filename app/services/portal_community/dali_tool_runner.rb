# Lo que hacen las herramientas propias del chat de Dali (PortalCommunity::DaliTools). Se incluye en DaliAnswer, que
# trae @member (la empresa, si ya se sabe), @guides, @zone y @user. Las que preguntan algo dejan la respuesta en @ask y el
# modelo ya no escribe nada en ese turno.
module PortalCommunity::DaliToolRunner
  MAX_OPTIONS = 4 # botones de una aclaración

  private

  def own_tool(name, args) # rubocop:disable Metrics/CyclomaticComplexity -- una línea por herramienta
    case name
    when 'buscar_guias' then @guides.search(args['texto'])
    when 'mi_cuenta' then account_facts(args)
    when 'necesito_empresa' then ask_for_company
    when 'no_lo_se' then (@unknown = true) && { ok: true }
    when 'pedir_aclaracion' then ask_with(args['pregunta'], Array(args['opciones']).first(MAX_OPTIONS))
    when 'hablar_con_persona' then offer_person
    else { error: 'función desconocida' }
    end
  end

  # support true: su 👎 no busca otra respuesta en las guías.
  def ask_with(question, options)
    return { error: 'Falta la pregunta.' } if question.blank?

    options = options.map { |option| option.to_s.squish }.compact_blank.uniq
    @ask = PortalCommunity::DaliAnswer::Result.new(content: question.to_s, choices: options, article_ids: [], answered: true, support: true)
    { ok: true }
  end

  def offer_person
    return { error: 'Ahora no se puede pasar a una persona; díselo y sugiérele escribir a su Administrador.' } unless handoff.available?

    ask_with(handoff.offer[:ask], handoff.offer[:choices])
  end

  def account_facts(args)
    return my_companies if args['tema'] == 'mis_empresas'
    return ask_for_company unless @member

    @support = true
    Support::AccountFacts.new(**account_scope).call(args['tema'], name: args['nombre'])
  rescue ArgumentError => e
    { error: e.message }
  rescue StandardError => e # se tardó o tronó: que lo diga, sin dejar la pregunta sin respuesta
    Rails.logger.error("[PortalCommunity::DaliAnswer] mi_cuenta #{args['tema']}: #{e.class} #{e.message}")
    { error: 'No se pudo consultar en este momento; que lo intente de nuevo en unos minutos.' }
  end

  def my_companies
    { empresas: memberships.map { |member| { nombre: member.account.name, rol: member.administrator? ? 'Administrador' : 'Agente' } } }
  end

  def account_scope = { account: @member.account, user: @user, grant: Access::Grant.for(@member), zone: @zone }

  # F7: primero cuál y qué le pasa; con eso, la revisión de soporte de esa bandeja.
  def diagnose_channel(call, args, tools, choices)
    return no_company(call) unless tools

    step = PortalCommunity::ChannelDiagnosis.new(**account_scope).step(canal: args['canal'], sintoma: args['sintoma'])
    if step[:inbox]
      check = { checks: step[:checks], inbox: step[:inbox].id.to_s, problem: "#{step[:inbox].name}: #{step[:sintoma]}" }
      return use_tool(call.merge('function' => { 'name' => 'support_check', 'arguments' => check.to_json }), tools, choices)
    end

    result = step[:error] ? step : ask_with(step[:ask], step[:choices])
    { role: 'tool', tool_call_id: call['id'], content: result.to_json }
  end
end
