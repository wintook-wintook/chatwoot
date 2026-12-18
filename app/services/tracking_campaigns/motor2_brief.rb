# frozen_string_literal: true

# Campaña con IA (Motor 2.0) — lo que trae la campaña (la campaña arma su agente: TrackingCampaigns::CampaignAgent):
#
#   brief    { kind        offer | invite | reactivate | renew | survey | communicate   (para qué es)
#              offer_what  el nombre corto de lo que ofrece / a qué invita (llena {{oferta}} y las plantillas)
#              offer_goal  qué cuenta como logrado (TrackingCampaigns::CampaignKit::GOALS, según el tipo)
#              goal_keyword  con «external»: la palabra con la que avisa que ya lo hizo (REGISTRADO)
#              facts       LA FICHA: lo que sabe la IA, por campos del tipo (CampaignKit#facts); si no está, no lo sabe
#              objections  [{ objection, answer }] preguntas y objeciones con su respuesta autorizada
#              links       [{ name, url, use: package | request | problem, note }] cada liga con cuándo se manda
#              replies     { achieved, not_now, future_yes, opt_out } respuestas fijas (vacía: la de fábrica)
#              labels      { achieved, future_yes, opt_out } etiquetas que le quedan al contacto
#              event_id    Invitar: el evento (también arma la audiencia)
#              survey_questions [≤3] · low_score (menor a esto, de 0 a 10, es baja)
#              rest_days   no se le escribe si otra campaña 2.0 le escribió hace menos de estos días (0 = sin regla); de
#                          inicio, los de las reglas de envío de la bandeja (TrackingCampaigns::SendRules)
#              rest_all_channels  el descanso cuenta también las campañas de otros canales (si no, solo las del mismo)
#              warmup      calentar el dominio: el tope diario arranca en WARMUP_START y se duplica cada día
#              content     WhatsApp, «el paquete»: lo que se manda TAL CUAL cuando muestra interés (el copy; sus
#                          imágenes son los archivos «con la información»). Es lo que se MANDA; lo que sabe es la ficha.
#              touch_texts WhatsApp: lo mismo para cada toque a quien no contesta (toque 1, 2…; vacío: la IA)
#              relay       '' (lo que diga el vendedor) | agent | person · relay_user_id / relay_team_id: quién atiende
#                          a los de esta campaña (el interesado y el que pide una persona)
#              not_found / off_topic / handoff_message   «Cómo platica» (Motor2::Functions::CampaignTalk)
#              lead        Conseguir prospectos: preguntas y oportunidad (TrackingCampaigns::LeadOptions)
#              email_choices  Conseguir prospectos por correo: los botones agendar / dudas / no (TrackingCampaigns::EmailChoices) }
#   touches  { attempts 1..6 · every_value / every_unit (hours | days) entre toques
#              templates [nombre de plantilla de WhatsApp por toque] · template_vars { plantilla => { variable =>
#                        { source, text } } }: de dónde sale cada variable (TrackingCampaigns::TemplateVars)
#              resolve_days  si nunca contesta, su conversación se resuelve sola a los N días del último mensaje (0 = no;
#                        TrackingCampaigns::NoReplyResolve)
#              emails    [{ body, blocks, clicked_body }] por toque (el asunto del primero es email_subject / _b);
#                        un cuerpo vacío lo escribe el agente con IA; clicked_body: el que sale si ya dio clic }
#
# El agente lo recibe como si lo hubiera contestado en su asistente (seller_answers → Motor2::Config).
module TrackingCampaigns::Motor2Brief # rubocop:disable Metrics/ModuleLength -- 2026-12-18: + resolve_days (TrackingCampaigns::NoReplyResolve)
  KINDS = TrackingCampaigns::CampaignKit::KINDS
  GOALS = TrackingCampaigns::CampaignKit::GOALS
  UNITS = %w[hours days].freeze
  MAX_TOUCHES = 6
  MAX_QUESTIONS = 3
  MAX_TEXT = 1500
  MAX_BODY = 6000
  WARMUP_START = 50
  TEST_EVERY_MINUTES = 3

  module_function

  # Calentando: cuántos van el día n (0, 1, 2…) desde que empezó: 50, 100, 200… hasta el tope de la campaña.
  def warmup_cap(cap, day) = [cap, WARMUP_START * (2**day.clamp(0, 20))].min

  # Calentando y por lote: en qué día (0, 1, 2…) sale el inscrito número n.
  def warmup_day(index, cap)
    day = 0
    total = warmup_cap(cap, 0)
    while index >= total
      day += 1
      total += warmup_cap(cap, day)
    end
    day
  end

  def brief(raw)
    raw = TrackingCampaigns::CampaignKit.own(Motor2::Sanitizer.plain(raw))
    kind = raw['kind'].to_s.presence_in(KINDS) || 'offer'
    goal = TrackingCampaigns::CampaignKit.goal(kind, raw['offer_goal'])
    {
      'kind' => kind, 'offer_goal' => goal, 'goal_keyword' => TrackingCampaigns::CampaignKit.keyword(raw, goal),
      'offer_what' => text(raw['offer_what']), 'event_id' => id(raw['event_id']), 'survey_questions' => questions(raw['survey_questions']),
      'low_score' => number(raw['low_score'], 7, 1..10), 'rest_days' => number(raw['rest_days'], 0, 0..90),
      'warmup' => flag(raw['warmup'])
    }.merge(TrackingCampaigns::CampaignKit.sanitize(kind, raw)).merge(talk(raw)).compact
  end

  # Cómo atiende a los de ESTA campaña, encima del vendedor: objeciones de la oferta y el relevo.
  def talk(raw)
    { 'preheader' => TrackingCampaigns::EmailPreheader.clean(raw['preheader']),
      'signature_id' => EmailSignatures::Campaign.clean(raw['signature_id']), # la del catálogo, o 'none'
      'objections' => objections(raw['objections']), 'content' => raw['content'].to_s.strip.first(MAX_CONTENT),
      'survey_id' => id(raw['survey_id']), # Plan-Encuestas: la encuesta del catálogo de donde salieron las preguntas
      # Vender productos a «Clientes que ya no compran»: la IA lo trata como cliente de antes (CampaignKit.voice).
      'winback' => (true if raw['kind'] == 'offer' && flag(raw['winback'])),
      'touch_texts' => Motor2::CampaignTouch.clean_texts(raw['touch_texts'], MAX_TEXT),
      'rest_all_channels' => (true if flag(raw['rest_all_channels'])) } # TrackingCampaigns::SendRules
      .merge(relay(raw), prospects(raw), Motor2::Functions::CampaignTalk.brief(raw))
  end

  # Conseguir prospectos, Ofrecer y Vender productos: las preguntas y la oportunidad (LeadOptions); Conseguir prospectos,
  # además, por correo, los botones agendar / dudas / no.
  def prospects(raw)
    return {} unless TrackingCampaigns::LeadOptions.kind?(raw['kind'])

    lead = { 'lead' => TrackingCampaigns::LeadOptions.sanitize(raw['lead']) }.compact
    return lead unless raw['kind'] == TrackingCampaigns::LeadOptions::KIND

    lead.merge('email_choices' => TrackingCampaigns::EmailChoices.sanitize(raw['email_choices']))
  end

  MAX_OBJECTIONS = 15
  MAX_CONTENT = 4000 # lo más que manda WhatsApp en un mensaje de texto es 4,096

  def objections(list)
    Array(list).filter_map { |o| Motor2::Functions::ProspectAnswers.objection_row(Motor2::Sanitizer.plain(o)) }.first(MAX_OBJECTIONS)
  end

  # Vacío: el relevo del vendedor. La persona y el equipo van siempre: con «agente» son para quien pide una persona (y por
  # si la bandeja no tiene agente).
  def relay(raw)
    { 'relay' => raw['relay'].to_s.presence_in(%w[agent person]), 'relay_user_id' => id(raw['relay_user_id']),
      'relay_team_id' => id(raw['relay_team_id']),
      'after_booking' => (TrackingCampaigns::AfterBooking.sanitize(raw['after_booking']) if raw.key?('after_booking')) }
  end

  def touches(raw)
    raw = Motor2::Sanitizer.plain(raw)
    attempts = number(raw['attempts'], 2, 1..MAX_TOUCHES)
    { 'attempts' => attempts, 'every_value' => number(raw['every_value'], 2, 1..30),
      'every_unit' => raw['every_unit'].to_s.presence_in(UNITS) || 'days',
      'templates' => Array(raw['templates']).map { |t| t.to_s.strip.first(200) }.first(attempts),
      'emails' => Array(raw['emails']).first(attempts).map { |e| TrackingCampaigns::EmailDraft.clean(e.to_h) },
      'template_vars' => TrackingCampaigns::TemplateVars.sanitize(raw['template_vars']),
      'resolve_days' => number(raw['resolve_days'], TrackingCampaigns::NoReplyResolve::DEFAULT_DAYS, 0..TrackingCampaigns::NoReplyResolve::MAX_DAYS) }
  end

  def questions(list) = Array(list).map { |q| q.to_s.squish.first(300) }.compact_blank.first(MAX_QUESTIONS)

  def id(value) = value.to_s.presence&.to_i

  def flag(value) = ActiveModel::Type::Boolean.new.cast(value) || false

  def number(value, default, range) = (value.presence || default).to_i.clamp(range.min, range.max)

  def text(value) = value.to_s.strip.first(MAX_TEXT)

  # Lo que el «Vendedor de campaña» usa como si viniera de su asistente (Motor2::Functions::CampaignSeller).
  def seller_answers(campaign)
    data = campaign.brief.to_h
    same = data.slice(*Motor2::Functions::CampaignTalk::SAME_KEYS)
    { 'purpose' => data['kind'], 'facts' => data['facts'].presence, 'links' => data['links'].presence, 'replies' => data['replies'].presence,
      'campaign_objections' => data['objections'].presence, 'content' => data['content'].presence,
      'products' => data['products'].presence }.merge(same, relay_answers(data)).compact
  end

  # El relevo de la campaña encima del del vendedor (solo si la campaña lo eligió).
  def relay_answers(data)
    return {} unless %w[agent person].include?(data['relay'])

    { 'relay' => data['relay'], 'user_id' => data['relay_user_id'], 'team_id' => data['relay_team_id'] }
  end

  # Los intentos y su ritmo para cada seguimiento (TrackingCampaigns::TrackingBuilder).
  def tracking_touches(campaign)
    data = campaign.touches.to_h
    attempts = (data['attempts'].presence || 2).to_i
    templates = campaign.inbox&.whatsapp? ? Array(data['templates']).first(attempts) : []
    { max_attempts: attempts, whatsapp_templates: templates }.merge(pace(campaign, data))
  end

  # Cada cuánto: el de la campaña; en «Prueba real», cada test_every_minutes minutos.
  def pace(campaign, data)
    if campaign.test_run?
      return { retry_interval_value: (data['test_every_minutes'].presence || TEST_EVERY_MINUTES).to_i.clamp(1, 60),
               retry_interval_unit: 'minutes' }
    end

    { retry_interval_value: (data['every_value'].presence || 2).to_i, retry_interval_unit: data['every_unit'] == 'hours' ? 'hours' : 'days' }
  end

  # El cuerpo del correo del toque n (1, 2…), o nil si lo escribe el agente. clicked: ya dio clic en una liga de la
  # campaña (sale su versión «si ya dio clic», si la tiene).
  def email_body(campaign, touch, clicked: false)
    email = TrackingCampaigns::CommunicateRepeats.email(campaign, Array(campaign.touches.to_h['emails']), touch.to_i - 1)
    return email['clicked_body'] if clicked && email['clicked_body'].present?

    email['body'].presence unless TrackingCampaigns::EmailFiles.on?(campaign) && TrackingCampaigns::EmailFiles.ai_writes?(email)
  end
end
