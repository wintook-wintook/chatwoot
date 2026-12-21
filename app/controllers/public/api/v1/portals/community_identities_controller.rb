# Centro de ayuda · Comunidad (F1, D1). En los portales de clientes, quien comenta da su nombre y correo
# y lo confirma con un código. En el portal de Dali no aplica: ahí se comenta con la sesión del panel.
class Public::Api::V1::Portals::CommunityIdentitiesController < Public::Api::V1::Portals::BaseController
  CODES_PER_IP = 10

  before_action :portal
  before_action :ensure_email_identity

  def code
    return render(json: { error: 'name' }, status: :unprocessable_entity) unless valid_name?
    return render(json: { error: 'too_many' }, status: :too_many_requests) if too_many_from_ip?

    result = PortalCommunity::EmailCode.new(@portal, params[:email]).deliver(visitor_name)
    render json: { result: result }, status: result == :sent ? :ok : status_for(result)
  end

  def verify
    return render(json: { error: 'name' }, status: :unprocessable_entity) unless valid_name?

    result = PortalCommunity::EmailCode.new(@portal, params[:email]).verify(params[:code])
    return render(json: { result: result }, status: status_for(result)) unless result == :ok

    PortalCommunity::Visitor.remember_email(@portal, cookies, name: visitor_name, email: params[:email].to_s.strip.downcase)
    render json: { result: result, viewer: { identified: true, name: visitor_name, via: 'email' } }
  end

  def destroy
    cookies.delete(PortalCommunity::Visitor.email_cookie_key(@portal))
    head :no_content
  end

  private

  def visitor_name = params[:name].to_s.squish
  def valid_name? = visitor_name.length.between?(2, 80)

  def ensure_email_identity
    head :not_found if @portal.dali_portal? || (!@portal.community_enabled?(:comments) && !@portal.community_enabled?(:chat))
  end

  def too_many_from_ip?
    PortalCommunity::Limiter.exceeded?("code_ip:#{request.remote_ip}", max: CODES_PER_IP, period: 1.hour)
  end

  def status_for(result)
    result == :too_many ? :too_many_requests : :unprocessable_entity
  end
end
