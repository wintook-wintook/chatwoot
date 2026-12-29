# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1, D9): cada error de la API del panel que le sale a un
# usuario de la cuenta queda guardado (Support::ErrorEvents) para que Dali le diga «no se guardó porque…».
# Se guarda al final de la petición (después de rescue_from) con la cuenta y la persona de @current_account_user,
# porque handle_with_exception limpia Current al terminar. Sin @current_account_user (sin sesión, bots) no guarda.
module SupportErrorCapture
  extend ActiveSupport::Concern

  private

  def process_action(*)
    super.tap { support_capture_error(response.status) }
  rescue StandardError => e
    support_capture_error(500)
    support_capture_line(e)
    raise
  end

  # El motivo exacto del modelo (email :taken…), no el texto traducido: con él se arma la firma del problema.
  def render_record_invalid(exception)
    @support_invalid = exception.record.errors.details
    super
  end

  def support_capture_error(status)
    return if status.to_i < 400 || @current_account_user.nil?

    Support::ErrorEvents.record(account_user: @current_account_user, http_method: request.method, resource: controller_name,
                                action: action_name, status: status, body: support_error_body, invalid: @support_invalid,
                                screen: support_screen, record_id: params[:id])
  end

  # G0 (docs/soporte_configuracion_o_codigo_plan.md): la línea, solo de lo que de verdad es un 500.
  def support_capture_line(error)
    return if ActionDispatch::ExceptionWrapper.status_code_for_exception(error.class.name) < 500

    Support::InternalErrors.record(error, source: 'screen', place: "#{controller_name}##{action_name}",
                                          account_id: @current_account_user&.account_id)
  end

  def support_error_body
    return {} unless response.media_type.to_s.include?('json') && response.body.to_s.bytesize < 20_000

    JSON.parse(response.body)
  rescue JSON::ParserError
    {}
  end

  # La pantalla del panel desde donde se pidió (Referer del mismo sitio), sin dominio ni parámetros.
  def support_screen
    uri = URI.parse(request.referer.to_s)
    uri.host == request.host ? uri.path : nil
  rescue URI::InvalidURIError
    nil
  end
end
