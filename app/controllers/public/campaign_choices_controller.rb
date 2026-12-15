# frozen_string_literal: true

# Campaña con IA — los botones del correo de Generar citas (TrackingCampaigns::EmailChoices), sin usuario:
#   GET  /respuesta/agendar/:token → cuenta el clic («Quiso agendar») y lo lleva a la página de reservas
#   GET  /respuesta/dudas/:token   → página «Tengo dudas» (su WhatsApp y su duda, opcionales)
#   GET  /respuesta/no/:token      → página «No me interesa» (por ahora no / no quiero más correos)
#   POST /respuesta/:choice/:token → lo de la página: a una persona, o deja la campaña, o la baja
# Abrir solo marca (los antivirus abren las ligas solos); lo que cambia algo es el POST.
# Token «p…» (TrackingCampaigns::EmailChoicesDemo): el correo de «Enviar prueba»; las páginas se ven igual y no guardan nada.
class Public::CampaignChoicesController < PublicController
  layout 'public_document'

  before_action :set_tracking
  around_action :use_account_locale

  def show
    return render(:show) if @demo

    TrackingCampaigns::EmailChoices.opened!(@tracking, @choice)
    return go_book if @choice == 'book'

    @done = TrackingCampaigns::EmailChoices.answered?(@tracking.reload)
    render :show
  end

  def create
    return demo_done if @demo

    unless TrackingCampaigns::EmailChoices.answered?(@tracking)
      if @choice == 'doubts'
        TrackingCampaigns::EmailChoiceAnswers.doubts!(@tracking, phone: params[:phone], question: params[:question])
      elsif @choice == 'no'
        TrackingCampaigns::EmailChoiceAnswers.no!(@tracking, params[:answer].to_s)
      end
    end
    @done = true
    @tracking.reload
    render :show
  end

  private

  def set_tracking
    @choice = TrackingCampaigns::EmailChoices.choice_for(params[:choice])
    @token = params[:token].to_s
    return set_demo if @token.start_with?('p')

    @tracking = TrackingCampaigns::EmailChoices.read(@token) if @choice
    @campaign = @tracking&.tracking_campaign
    return render(plain: 'Not found', status: :not_found) unless @campaign&.motor2?

    @account = @tracking.account
  end

  def set_demo
    @account = TrackingCampaigns::EmailChoicesDemo.read(@token) if @choice && @choice != 'book'
    return render(plain: 'Not found', status: :not_found) unless @account

    @demo = true
  end

  # Prueba: el «¡Listo!» de lo que eligió, sin guardar nada.
  def demo_done
    @done = true
    @demo_answer = if @choice == 'no' && params[:answer].to_s == 'unsubscribe'
                     'unsubscribe'
                   else
                     (@choice == 'no' ? 'not_now' : 'doubts')
                   end
    render :show
  end

  # A la página de reservas con el token: al reservar, la cita queda en la campaña. Sin página (se apagó o el tipo dejó
  # de ser público), la de «Tengo dudas».
  def go_book
    url = TrackingCampaigns::EmailChoices.book_url(@campaign)
    return redirect_to("#{url}?r=#{@token}", allow_other_host: true) if url

    @choice = 'doubts'
    @done = TrackingCampaigns::EmailChoices.answered?(@tracking.reload)
    render :show
  end

  def use_account_locale(&)
    I18n.with_locale(@account&.locale.presence || I18n.default_locale, &)
  end
end
