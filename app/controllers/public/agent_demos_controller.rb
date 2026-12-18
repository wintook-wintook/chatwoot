# frozen_string_literal: true

# Liga de prueba de un agente (2026-12-18) — la página que abre el prospecto, sin usuario:
#   GET  /prueba/:token                    la página con el chat
#   POST /prueba/:token/platica            { chat } empieza (o sigue) una plática → { chat, messages, ended }
#   POST /prueba/:token/mensajes           { chat, content } → { messages, ended }
#   GET  /prueba/:token/mensajes           { chat, after } lo nuevo (la persona que tomó la plática)
#   POST /prueba/:token/datos              { chat, name, phone }
# Topes: los de la liga (vigencia, mensajes por plática, pláticas al día) y 3 pláticas al día por conexión.
class Public::AgentDemosController < PublicController
  PER_IP_DAILY = 3

  layout 'public_document'

  before_action :set_link
  before_action :set_chat, only: %i[say poll visitor]
  around_action :use_account_locale

  def show
    @link.increment!(:opens_count) if @link.usable? # rubocop:disable Rails/SkipsModelValidations
    render(@link.usable? ? :show : :unavailable, status: @link.usable? ? :ok : :gone)
  end

  def start
    chat = @link.chats.find_by(token: params[:chat].to_s) if params[:chat].present?
    chat ||= new_chat
    return if performed?

    talk = AgentDemos::Talk.new(chat)
    render json: { chat: chat.token, messages: talk.messages, ended: talk.ended_reason, max: @link.max_messages,
                   used: chat.messages_count }
  end

  def say
    result = AgentDemos::Talk.new(@chat).say!(params[:content])
    render json: result.merge(used: @chat.reload.messages_count)
  end

  def poll
    talk = AgentDemos::Talk.new(@chat)
    render json: { messages: talk.messages(after: params[:after]), ended: talk.ended_reason }
  end

  def visitor
    AgentDemos::Talk.new(@chat).visitor!(name: params[:name], phone: params[:phone])
    render json: { ok: true }
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  private

  def set_link
    @link = AgentDemoLink.includes(:account, :tracking_template).find_by(token: params[:token].to_s)
    return render(:unavailable, status: :not_found) unless @link

    @account = @link.account
  end

  def set_chat
    @chat = @link.chats.find_by(token: params[:chat].to_s)
    render json: { error: I18n.t('agent_demos.public.no_chat') }, status: :not_found unless @chat
  end

  def new_chat
    return refuse(I18n.t('agent_demos.public.closed')) unless @link.usable?

    today = @link.chats.where(created_at: Time.current.all_day)
    return refuse(I18n.t('agent_demos.public.busy')) if today.count >= @link.daily_chats
    return refuse(I18n.t('agent_demos.public.busy')) if today.where(ip_digest: ip_digest).count >= PER_IP_DAILY

    @link.chats.create!(account: @account, ip_digest: ip_digest)
  end

  def refuse(message)
    render json: { error: message, ended: 'closed' }, status: :unprocessable_entity
    nil
  end

  def ip_digest = Digest::SHA256.hexdigest("#{request.remote_ip}-#{Rails.application.secret_key_base.first(16)}")

  def use_account_locale(&)
    I18n.with_locale(@account&.locale.presence || I18n.default_locale, &)
  end
end
