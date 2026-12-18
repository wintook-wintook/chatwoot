# frozen_string_literal: true

# «Campaña» (Motor2::Skills::Campaign) · Encuesta — al contestar la última pregunta, solo el agradecimiento de la empresa
# (2026-12-15). Con IA real, a veces agregaba otra pregunta que no estaba en la encuesta («¿Qué otro aspecto valoras…?») o
# vendía («¿Quieres información de nuestro CRM?»). Si en este turno se terminó la encuesta, lo que va después del
# agradecimiento se quita; si no lo escribió, sale el agradecimiento tal cual.
# Además, una sola respuesta por mensaje del cliente: con «9» guardaba la pregunta 1 y, en la misma vuelta, también la 2
# (abierta) con el mismo «9», y la encuesta terminaba antes de tiempo (2 de 3 pláticas con IA real).
module Motor2::Skills::CampaignSurveyEnd
  ONE_PER_MESSAGE = 'Ya guardaste la respuesta de este mensaje: no guardes otra. Haz la pregunta que te dio la herramienta.'

  def polish(reply)
    thanks = survey_finished_now? && survey_thanks
    return super if thanks.blank?

    at = reply.to_s.index(thanks)
    super(at ? reply.to_s[0, at + thanks.length] : thanks)
  end

  private

  def save_answer(args)
    return { error: ONE_PER_MESSAGE } if @survey_saved_now

    super.tap { |result| @survey_saved_now = true unless result[:error] }
  end

  def survey_finished_now?
    function.survey? && trace.tools.any? { |t| t['name'] == 'guardar_respuesta' && t['ok'] } && next_question.nil?
  end

  def survey_thanks
    key = survey.any? { |n, v| function.low_answer?(n, v['calificacion']) } ? 'low' : 'achieved'
    Motor2::CampaignTouch.fill_contact(function.reply_text(key), contact).strip
  end
end
