# Agente de soporte (docs/agente_soporte_plan.md §7, D12): aprender y sugerir soluciones entre empresas.
#
# Sugerir: solo APROBADAS del mismo tema cuyos códigos estén TODOS en el problema de ahora (una solución para
# «correo desconectado» sirve aunque además haya otro hallazgo); primero la firma exacta, luego la que más
# funcionó (funcionó − no funcionó). Sin códigos no se sugiere nada: sin revisar no se sabe qué es.
#
# Aprender:
#   learn_from_finding!  el «qué hacer» de un hallazgo le funcionó → solución de catálogo, aprobada sola (texto nuestro)
#   learn_written!       lo que contó el usuario → por revisar (puede traer datos de su empresa: lo revisa Kontrolya)
module Support::Solutions
  LIMIT = 3
  TITLE_MAX = 160

  module_function

  def suggest(topic:, codes:, limit: LIMIT)
    codes = Array(codes).map(&:to_s).uniq.sort
    return [] if topic.blank? || codes.empty?

    best = rank(candidates(topic, codes), SupportSolution.signature_for(topic, codes)).first(limit)
    SupportSolution.where(id: best.map(&:id)).update_all(last_suggested_at: Time.current) if best.any? # rubocop:disable Rails/SkipsModelValidations
    best
  end

  # Aprobadas del tema cuyos códigos están todos en el problema de ahora.
  def candidates(topic, codes)
    SupportSolution.approved.where(topic: topic).where('codes <@ ?::jsonb', codes.to_json).where('jsonb_array_length(codes) > 0').to_a
  end

  def rank(solutions, exact)
    solutions.sort_by { |solution| [solution.signature == exact ? 0 : 1, -solution.score, -solution.worked_count, solution.id] }
  end

  def learn_from_finding!(session, code)
    finding = session.problem_findings.find { |item| item['code'] == code.to_s && item['action'].present? }
    raise ArgumentError, 'Ese hallazgo no tiene un «qué hacer» que aprender.' unless finding

    topic = finding['check'].presence || session.topic
    solution = SupportSolution.create_or_find_by!(signature: SupportSolution.signature_for(topic, [finding['code']]),
                                                  source: 'catalog') do |new_solution|
      new_solution.assign_attributes(topic: topic, codes: [finding['code']], title: finding['title'].truncate(TITLE_MAX),
                                     steps: steps_from(finding), status: 'approved')
    end
    solution.record_feedback!(worked: true, account_id: session.account_id)
    solution
  end

  # Lo escrito siempre crea una nueva por revisar (no se mezcla con otras hasta que Kontrolya la apruebe).
  def learn_written!(session, note)
    return if session.topic.blank?

    SupportSolution.create!(topic: session.topic, codes: session.problem_codes, source: 'written', status: 'pending',
                            signature: SupportSolution.signature_for(session.topic, session.problem_codes),
                            title: session.problem.truncate(TITLE_MAX), steps: note.to_s.squish,
                            worked_count: 1, account_ids: [session.account_id])
  end

  def steps_from(finding)
    [finding['action'], finding['where'].presence && "(#{finding['where']})"].compact.join(' ')
  end
end
