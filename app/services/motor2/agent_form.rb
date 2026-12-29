# frozen_string_literal: true

# Motor 2.0 — guarda la ficha 2.0. Lo que comparte con el 1.0 va a sus columnas (así campañas,
# asignación masiva, automatizaciones e intentos funcionan igual); lo propio, a motor2. Cada
# guardado que cambie algo deja una versión (Motor2Version).
#
#   Motor2::AgentForm.new(account, params, user:, template: nil).save → TrackingTemplate
class Motor2::AgentForm
  COLUMNS = %w[name customer_display_name objective ai_context inbox_id email_signature retry_interval_value
               retry_interval_unit calendar_event_duration timezone].freeze
  # Las mismas que guarda el asistente de cada función (Motor2::Functions::Form#file_rule): si faltara alguna, guardar
  # desde la página del agente la borraría (first, interest y confirm del Vendedor de campaña; about de todos).
  RULE_KEYS = %w[ask welcome attempts booking tickets topics first interest confirm about].freeze

  DEFAULT_DIRECTION = { 'direction' => 'incoming' }.freeze

  # opts: template: (el que se edita; sin él, uno nuevo), source: (de la versión), note:
  def initialize(account, params, user:, **opts)
    @account = account
    @params = Motor2::Sanitizer.plain(params)
    @user = user
    @template = opts[:template] || account.tracking_templates.new(user: user)
    @source = opts[:source] || (@template.new_record? ? 'create' : 'manual')
    @note = opts[:note]
  end

  def save
    build
    ActiveRecord::Base.transaction do
      @template.save!
      Motor2Version.record!(@template, user: @user, source: @source, note: @note)
    end
    @template
  end

  # Lo de la pantalla puesto en el agente, sin guardar (el chat de prueba usa esto).
  def build
    @template.assign_attributes(columns.merge(engine: Motor2::ENGINE))
    @template.agent_function ||= Motor2::Functions::CUSTOM # a medida 2.0 (§11.14); los de función guardan con su asistente
    assign_lists
    assign_attendance if @template.agent_function == Motor2::Functions::CUSTOM
    @template.motor2 = Motor2::Sanitizer.call(@params['motor2']) if @params.key?('motor2')
    @template
  end

  private

  def columns
    attrs = @params.slice(*COLUMNS)
    attrs['inbox_id'] = @account.inboxes.find_by(id: attrs['inbox_id'])&.id if attrs.key?('inbox_id')
    attrs
  end

  LISTS = { 'whatsapp_templates' => :whatsapp_templates_param, 'keyword_actions' => :keyword_actions,
            'calendar_integration_ids' => :calendar_ids }.freeze

  def assign_lists
    LISTS.each { |key, reader| @template.public_send("#{key}=", send(reader)) if @params.key?(key) }
    @template.follow_up_attempts = @params['attempts'] if @params['attempts'].present?
    @template.resources = (@template.resources || {}).merge('files' => file_rules) if @params.key?('file_rules')
  end

  # «Prendido: empieza a atender en estas bandejas»: el agente a medida toma las conversaciones desde el primer mensaje
  # (Motor2::InboxRouter), sin automatización. Los agentes de función lo guardan con su asistente (Functions::Form).
  def assign_attendance
    @template.attending = ActiveModel::Type::Boolean.new.cast(@params['attending']) || false if @params.key?('attending')
    return unless @params.key?('attend_inbox_ids')

    wanted = Array(@params['attend_inbox_ids']).map(&:to_i)
    @template.attend_inbox_ids = wanted & Motor2::Options.attendable_inboxes(@account).ids
  end

  def whatsapp_templates_param = Array(@params['whatsapp_templates']).map(&:to_s)

  def keyword_actions
    fields = ContactTrackings::Ficha::Settings::KEYWORD_FIELDS.map(&:to_s)
    Array(@params['keyword_actions']).map { |k| DEFAULT_DIRECTION.merge(Motor2::Sanitizer.plain(k).slice(*fields)) }
                                     .select { |k| k['keyword'].present? }
  end

  def calendar_ids
    UserCalendarIntegration.where(account_id: @account.id, id: Array(@params['calendar_integration_ids'])).pluck(:id)
  end

  # La misma regla por archivo que la ficha 1.0 ({ nombre => { ask, welcome, attempts, booking, tickets } }) más las
  # de los agentes listos (first, interest, confirm, about, topics).
  def file_rules
    Motor2::Sanitizer.plain(@params['file_rules']).transform_values do |rule|
      rule = Motor2::Sanitizer.plain(rule).slice(*RULE_KEYS)
      rule['attempts'] = Array(rule['attempts']).map(&:to_i).select(&:positive?)
      rule['tickets'] = Array(rule['tickets']).map(&:to_s)
      rule['about'] = rule['about'].to_s.squish.first(200) if rule.key?('about')
      rule
    end
  end
end
