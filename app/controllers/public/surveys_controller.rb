# frozen_string_literal: true

# Plan-Encuestas — donde el cliente contesta, sin usuario:
#   GET/POST /opinion/:token              su invitación (la liga que le llegó por WhatsApp o correo)
#   GET/POST /opinion/e/:public_token     la liga general y su QR (mostrador, expo): pide nombre y teléfono o correo
#   GET/POST /opinion/r/:token            el referido de un promotor: deja los datos de a quién recomienda
class Public::SurveysController < PublicController
  layout 'public_document'

  before_action :set_invitation, only: %i[show create]
  before_action :set_general, only: %i[general answer_general]
  before_action :set_referral, only: %i[referral refer]
  around_action :use_account_locale

  def show
    @closed = !@invitation.open?
  end

  def create
    @response = Surveys::Recorder.new(@survey, answers, channel: @invitation.channel.presence || 'link', invitation: @invitation).call
    @done = true
    render :show
  rescue Surveys::Recorder::Invalid => e
    @error = e.message
    render :show
  end

  def general
    render :show
  end

  def answer_general
    contact = Surveys::PublicContact.new(@account).find_or_create(name: params[:name], reach: params[:reach])
    @response = Surveys::Recorder.new(@survey, answers, channel: 'qr', contact: contact).call
    @done = true
    render :show
  rescue Surveys::Recorder::Invalid, ActiveRecord::RecordInvalid => e
    @error = e.message
    render :show
  end

  def referral; end

  def refer
    contact = Surveys::PublicContact.new(@account).find_or_create(
      name: params[:name], reach: params[:reach], lead: true, owner_id: @source.contact&.owner_id,
      note: I18n.t('surveys.referral_note', name: @source.contact&.name, note: params[:note].to_s.strip.first(300))
    )
    @done = contact.present?
    render :referral
  rescue ActiveRecord::RecordInvalid => e
    @error = e.message
    render :referral
  end

  private

  def answers = params[:answers].respond_to?(:to_unsafe_h) ? params[:answers].to_unsafe_h : params[:answers].to_h

  def set_invitation
    @invitation = SurveyInvitation.includes(:survey, :account).find_by!(token: params[:token].to_s)
    @survey = @invitation.survey
    @account = @invitation.account
    @staff = staff
  end

  def set_general
    @survey = Survey.active.includes(:account).find_by!(public_token: params[:public_token].to_s)
    @account = @survey.account
    @general = true
    @staff = staff
  end

  def set_referral
    @source = Surveys::Referral.read(params[:token]) || raise(ActiveRecord::RecordNotFound)
    @account = @source.account
  end

  def staff = @survey.questions.any? { |q| q['type'] == 'staff' } ? @account.users.order(:name).pluck(:id, :name) : []

  def use_account_locale(&)
    I18n.with_locale(@account&.locale.presence || I18n.default_locale, &)
  end
end
