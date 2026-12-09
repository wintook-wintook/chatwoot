# frozen_string_literal: true

# «Cómo habla tu empresa» — base común de Seguimiento IA y Agentes listos (no Agentes a medida).
# GET   /ai_voice           { voice: { who, tone, … }, fields: { who: 'Quiénes somos', … },
#                             business: { fixed: { what, … }, rows: [{ label, value }] } }
# PATCH /ai_voice           { voice: { … }, business: { … } } → guarda (los datos del negocio los usan
#                           también los agentes del Motor 2.0)
# POST  /ai_voice/preview   { voice: { … }, message_format: { … }, kind: 'follow_up' | 'prospects' } → { message } de ejemplo,
#                           con lo del formulario sin guardar, con el formato de WhatsApp; no manda nada.
# message_format (2026-12-09): «Formato de los mensajes» (AgentBase::MessageFormat) en PATCH (GET lo regresa como format;
# el parámetro no se llama format porque Rails lo usa para el tipo de respuesta).
# guided (2026-12-09): «Plática guiada» de los agentes listos (Motor2::Guided), prendida por omisión.
# POST  /ai_voice/format_suggest { notes, welcome? } → { format: { … }, tips: [] }: Dali lee las «Indicaciones del
#                           formato» y acomoda los combos (no guarda).
# Solo administradores.
class Api::V1::Accounts::AiVoiceController < Api::V1::Accounts::BaseController
  before_action :require_admin

  def show
    render json: payload
  end

  def update
    AgentBase::CompanyVoice.update!(Current.account, voice_params)
    AgentBase::BusinessData.update!(Current.account, business_params) if params.key?(:business)
    AgentBase::MessageFormat.update!(Current.account, format_params) if params.key?(:message_format)
    Motor2::Guided.set!(Current.account, params[:guided]) if params.key?(:guided)
    render json: payload
  end

  def preview
    format = params.key?(:message_format) ? AgentBase::MessageFormat.clean(format_params) : AgentBase::MessageFormat.get(Current.account)
    message = AgentBase::VoicePreview.new(Current.account, voice_params, kind: params[:kind], format: format).call
    return render json: { error: 'No se pudo armar el ejemplo (¿la cuenta tiene OpenAI?).' }, status: :unprocessable_entity if message.blank?

    render json: { message: message }
  end

  def format_suggest
    result = AgentBase::FormatSuggest.new(Current.account, params[:notes].to_s, welcome: params[:welcome].to_s,
                                                                                current: format_params).call
    return render json: { error: 'No se pudo leer (¿la cuenta tiene OpenAI?).' }, status: :unprocessable_entity unless result

    render json: result
  end

  private

  def require_admin
    render_access_denied unless access_grant.admin?
  end

  def voice_params
    params.fetch(:voice, {}).permit(*AgentBase::CompanyVoice::FIELDS.keys).to_h
  end

  def format_params
    params.fetch(:message_format, {}).permit(*AgentBase::MessageFormat::DEFAULTS.keys).to_h
  end

  def business_params
    params.fetch(:business, {}).permit(fixed: AgentBase::BusinessData::FIXED.keys, rows: %i[label value]).to_h
  end

  def payload
    { voice: AgentBase::CompanyVoice.get(Current.account), fields: AgentBase::CompanyVoice::FIELDS,
      business: AgentBase::BusinessData.get(Current.account), business_fields: AgentBase::BusinessData::FIXED,
      format: AgentBase::MessageFormat.get(Current.account), format_options: AgentBase::MessageFormat::OPTIONS,
      guided: Motor2::Guided.on?(Current.account) }
  end
end
