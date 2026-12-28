# Las herramientas del chat de Dali que consultan la cuenta de quien pregunta, con sus permisos y solo lectura:
#   mi_cuenta            qué tiene y cómo está configurado (Support::AccountFacts)
#   resultados_campanas  cómo le fue a sus campañas (Support::CampaignResults)
# Se incluye en PortalCommunity::DaliAnswer. Sin empresa elegida, primero se pregunta cuál.
module PortalCommunity::DaliAccountTools
  private

  def account_facts(args)
    return my_companies if args['tema'] == 'mis_empresas'

    consult("mi_cuenta #{args['tema']}") { Support::AccountFacts.new(**account_scope).call(args['tema'], name: args['nombre']) }
  end

  # docs/dali_resultados_campanas_plan.md F1/F3
  def campaign_results(args)
    consult('resultados_campanas') do
      results = Support::CampaignResults.new(**account_scope)
      name = args['campana'].to_s.strip.delete_prefix('#').presence
      next results.all(minimum: args['porcentaje_minimo']&.to_f) unless name

      found = results.one(name)
      args['lista'] == true && found[:fallidos].to_i.positive? ? found.merge(failed_list(results, name, args['motivo'])) : found
    end
  end

  # D2: los nombres y teléfonos no van en el chat; la liga la pone el sistema al final (DaliAnswer#finish).
  def failed_list(results, name, code)
    @list_url = results.failed_link(name, code)
    return { lista: 'Esta campaña no tiene lista de fallidos en pantalla: díselo y dale los motivos.' } unless @list_url

    { lista: 'El sistema agrega al final la liga a la lista completa, con nombre, teléfono y motivo, que puede descargar. Dile cuántos ' \
             'son y por qué; no escribas ligas ni digas que no puedes dársela.' }
  end

  def consult(what)
    return ask_for_company unless @member

    @support = true
    yield
  rescue ArgumentError => e
    { error: e.message }
  rescue StandardError => e # se tardó o tronó: que lo diga, sin dejar la pregunta sin respuesta
    Rails.logger.error("[PortalCommunity::DaliAnswer] #{what}: #{e.class} #{e.message}")
    { error: 'No se pudo consultar en este momento; que lo intente de nuevo en unos minutos.' }
  end

  def my_companies
    { empresas: memberships.map { |member| { nombre: member.account.name, rol: member.administrator? ? 'Administrador' : 'Agente' } } }
  end

  def with_list_link(content)
    return content unless @list_url

    "#{content}\n\n[#{I18n.t('portal_community.chat.failed_list')}](#{@list_url})"
  end
end
