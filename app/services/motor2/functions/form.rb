# frozen_string_literal: true

# Motor 2.0 — guarda un agente de función con lo que contestó en su asistente (Agentes listos ›
# «Atención a prospectos» › Crear uno). Es un tracking_template 2.0 como cualquier otro: sale en
# la lista de agentes y se usa en campañas, automatizaciones, asignación masiva, Delegar y Dali.
#
#   { kind: 'prospects', name: 'Ana – Facebook', display_name: 'Ana', enabled: true,
#     inbox_ids: [3, 4], settings: { …respuestas del asistente…, instructions: '…' } }
#
#   kind          → agent_function
#   enabled       → attending (atiende a quien escribe a sus bandejas)
#   inbox_ids     → attend_inbox_ids (la primera también es la bandeja del agente: identidad, plantillas)
#   display_name  → customer_display_name (el nombre que ve el cliente)
#   settings      → motor2['answers'] (limpias por la función); settings.instructions → motor2['instructions'];
#                   settings.welcome → motor2['welcome'] (la bienvenida, combinada con la primera respuesta)
#   sources       → motor2['sources'] (las fuentes que marcó en «Qué sabe»; las predefinidas van siempre)
#   files         → cuándo se manda cada archivo del agente (resources['files'], Motor2::Skills::Files):
#                   { 'folleto' => { about, ask, welcome, interest, confirm, booking, first, tickets: [], attempts: [] } }
#                   (first = desde el primer envío: va con el toque 1, ContactTrackings::AttemptFiles)
#   channel       → «Vendedor de campaña» (no atiende bandejas: lo usa una campaña): por dónde escribe y sus
#                   toques { inbox_id, whatsapp_templates: [], retry_value, retry_unit, attempts, email_signature }
# Sin `settings` (p. ej. prender o apagar desde la lista) no se tocan las respuestas.
class Motor2::Functions::Form
  def initialize(account, params, user:, template: nil)
    @account = account
    @params = Motor2::Sanitizer.plain(params)
    @user = user
    @template = template || account.tracking_templates.new(user: user)
  end

  def save
    build
    ActiveRecord::Base.transaction do
      @template.save!
      Motor2Version.record!(@template, user: @user, source: @template.previously_new_record? ? 'create' : 'manual')
    end
    @template
  end

  # Lo de la pantalla puesto en el agente, sin guardar (el chat de prueba usa esto).
  def build
    kind = @template.agent_function.presence || @params['kind'].to_s
    raise ArgumentError, 'Función desconocida.' unless Motor2::Functions.available?(kind)

    @template.assign_attributes(engine: Motor2::ENGINE, agent_function: kind)
    @template.objective = Motor2::Functions.entry(kind)['objective'] if @template.objective.blank?
    assign_columns
    assign_settings(kind) if @params.key?('settings')
    default_welcome(kind)
    assign_extras(kind)
    @template
  end

  private

  # 2026-12-10: un agente nuevo de prospectos o de clientes nace con bienvenida según su negocio (Motor2::Welcome)
  # (y el de prospectos, con su mensaje final),
  # salvo que la pantalla mande la suya (aunque sea vacía: la borró a propósito). La usan el Constructor, Dali y kits.
  def default_welcome(kind)
    return unless @template.new_record? && Motor2::Welcome::KINDS.include?(kind)

    settings = Motor2::Sanitizer.plain(@params['settings'])
    data = @template.motor2.to_h
    data = data.merge('welcome' => Motor2::Welcome.default_text(@account, kind, data['answers'])) unless settings.key?('welcome')
    @template.motor2 = default_closings(kind, settings, data)
  end

  # Y sus mensajes finales (Motor2::Functions::ProspectClosing): prospectos al calificar y al pasarlo; clientes al levantar
  # el caso y al pasarlo. Igual: solo si la pantalla no mandó el suyo.
  CLOSING_DEFAULTS = { 'prospects' => { 'closing_message' => 'qualified', 'handoff_message' => 'handoff' },
                       'customers' => { 'case_message' => 'case', 'handoff_message' => 'handoff' } }.freeze

  def default_closings(kind, settings, data)
    return data unless CLOSING_DEFAULTS.key?(kind)

    answers = data['answers'].to_h.dup
    CLOSING_DEFAULTS[kind].each do |field, closing|
      answers[field] = Motor2::Welcome.default_closing(@account, closing) unless settings.key?(field)
    end
    data.merge('answers' => answers)
  end

  # Fuentes, archivos y (Vendedor de campaña) canal y toques.
  def assign_extras(kind)
    assign_sources if @params.key?('sources')
    assign_channel if [Motor2::Functions::CampaignSeller::KEY, Motor2::Functions::Collections::KEY].include?(kind)
    assign_files if @params.key?('files')
  end

  def assign_columns
    @template.name = @params['name'].to_s.squish.first(100) if @params.key?('name')
    @template.customer_display_name = @params['display_name'].to_s.squish.first(30) if @params.key?('display_name')
    @template.attending = ActiveModel::Type::Boolean.new.cast(@params['enabled']) || false if @params.key?('enabled')
    assign_inboxes if @params.key?('inbox_ids')
  end

  def assign_inboxes
    ids = @account.inboxes.where(id: Array(@params['inbox_ids'])).where.not(channel_type: 'Channel::Internal')
                  .where.not(id: AgentDemos::Inbox.id_for(@account)).ids # «Pruebas de agentes» no se atiende
    ordered = Array(@params['inbox_ids']).map(&:to_i) & ids
    @template.attend_inbox_ids = ordered
    @template.inbox_id = ordered.first
  end

  UNITS = %w[minutes hours days].freeze
  FILE_FLAGS = %w[ask welcome interest confirm booking first].freeze

  # Las reglas de los archivos (los que se suben después de crear el agente ya traen su regla por nombre).
  def assign_files
    rules = Motor2::Sanitizer.plain(@params['files']).to_h { |name, raw| [name.to_s.first(60), file_rule(Motor2::Sanitizer.plain(raw))] }
    @template.resources = @template.resources.to_h.merge('files' => rules)
  end

  def file_rule(raw)
    FILE_FLAGS.index_with { |f| ActiveModel::Type::Boolean.new.cast(raw[f]) || false }
              .merge('about' => raw['about'].to_s.squish.first(200), 'topics' => raw['topics'].to_s.squish.first(200),
                     'tickets' => Array(raw['tickets']).map(&:to_s).first(10),
                     'attempts' => Array(raw['attempts']).map(&:to_i).select(&:positive?).first(10))
  end

  # El Vendedor de campaña y Cobranza no atienden bandejas: escriben por la de su canal (y les contestan ahí mismo).
  def assign_channel
    @template.attending = false
    @template.attend_inbox_ids = []
    return unless @params['channel'].is_a?(Hash)

    channel = @params['channel']
    @template.inbox_id = @account.inboxes.where(id: channel['inbox_id']).pick(:id) if channel.key?('inbox_id')
    @template.email_signature = channel['email_signature'].to_s.first(1000) if channel.key?('email_signature')
    assign_touches(channel)
  end

  # Cada cuánto y cuántos toques (sin plantillas, los que diga; con plantillas, uno por plantilla).
  def assign_touches(channel)
    @template.whatsapp_templates = Array(channel['whatsapp_templates']).map { |t| t.to_s.strip }.first(10) if channel.key?('whatsapp_templates')
    @template.retry_interval_value = channel['retry_value'].to_i.clamp(1, 999) if channel['retry_value'].present?
    @template.retry_interval_unit = channel['retry_unit'].to_s.presence_in(UNITS) || 'days' if channel.key?('retry_unit')
    @template.follow_up_attempts = channel['attempts'] if channel['attempts'].present?
  end

  # Solo las que la cuenta tiene (Motor2::SourceMap#available), en el orden de consulta que dejó la empresa
  # (las predefinidas van siempre: si vienen en la lista, es solo para su lugar en el orden).
  def assign_sources
    allowed = Motor2::SourceMap.new(@account).available.pluck(:key) | [Motor2::SourceMap::CANNED]
    # «Sin predefinidas» (Motor2::Search::NO_CANNED) no sale en la pantalla: se conserva al guardar.
    kept = Array(@template.motor2.to_h['sources']) & [Motor2::Search::NO_CANNED]
    @template.motor2 = @template.motor2.to_h.merge('sources' => (Array(@params['sources']).map(&:to_s) & allowed) + kept)
  end

  # Indicaciones, bienvenida y lo de «Cómo habla tu empresa» que es solo para este agente.
  def texts(data, settings)
    %w[instructions welcome].each do |key|
      data[key] = settings[key].to_s.strip.first(Motor2::Sanitizer::TEXTS[key]) if settings.key?(key)
    end
    # Sin tono: el del agente se elige en su combo «Tono» (Motor2::Config#tone_key).
    data['voice'] = AgentBase::CompanyVoice.clean(settings['voice'].to_h.except('tone')) if settings.key?('voice')
    data['voice_mode'] = settings['voice_mode'].to_s.presence_in(%w[company own]) || 'company' if settings.key?('voice_mode')
  end

  # Plan-Agenda-Citas: «Agenda citas» con un tipo de cita (Booking::AgentSettings). Vacío = sus campos de siempre.
  def booking(data, settings)
    return unless settings.key?('appointment_type_id')

    id = settings['appointment_type_id'].to_s.presence&.to_i
    id = nil unless id && AppointmentType.exists?(account_id: @account.id, id: id)
    # Cómo le ofrece la cita (2026-12-09): horarios en el chat, la liga de reservas o ambas.
    offer = settings['appointment_offer'].to_s.presence_in(Booking::AgentSettings::OFFERS) if id
    data['booking'] = { 'appointment_type_id' => id, 'offer' => offer }.compact
  end

  def assign_settings(kind)
    settings = Motor2::Sanitizer.plain(@params['settings'])
    data = @template.motor2.to_h.deep_dup
    data['answers'] = someone_receives(kind, Motor2::Functions.klass(kind).sanitize(settings))
    texts(data, settings)
    booking(data, settings)
    @template.motor2 = data
    minutes = data.dig('answers', 'appointment_minutes').to_i
    @template.calendar_event_duration = minutes if minutes.positive?
  end

  # «Atención a prospectos» (2026-12-08): el prospecto calificado (y el cliente sin responsable) nunca se queda sin dueño.
  # Sin persona ni equipo, a quien guarda el agente (también los que arma el Constructor).
  # Atención a clientes (2026-12-08): a quién va lo que no tiene área (o si el área no dice), igual.
  HANDOFF_PAIRS = { Motor2::Functions::Prospects::KEY => [%w[handoff_user_id handoff_team_id], %w[client_user_id client_team_id]],
                    Motor2::Functions::Customers::KEY => [%w[user_id team_id]],
                    # Cobranza: el cobrador por omisión (si la cartera no trae cobrador para ese cliente).
                    Motor2::Functions::Collections::KEY => [%w[user_id team_id]] }.freeze

  def someone_receives(kind, answers)
    return answers unless HANDOFF_PAIRS.key?(kind) && @user

    HANDOFF_PAIRS[kind].each do |user_key, team_key|
      answers[user_key] = @user.id if answers[user_key].blank? && answers[team_key].blank?
    end
    answers
  end
end
