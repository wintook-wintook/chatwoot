class SuperAdmin::AccountsController < SuperAdmin::ApplicationController
  # Overwrite any of the RESTful controller actions to implement custom behavior
  # For example, you may want to send an email after a foo is updated.
  #
  # def update
  #   super
  #   send_foo_updated_email(requested_resource)
  # end

  # Override this method to specify custom lookup behavior.
  # This will be used to set the resource for the `show`, `edit`, and `update`
  # actions.
  #
  # def find_resource(param)
  #   Foo.find_by!(slug: param)
  # end

  # The result of this lookup will be available as `requested_resource`

  # Override this if you have certain roles that require a subset
  # this will be used to set the records shown on the `index` action.
  #
  # def scoped_resource
  #   if current_user.super_admin?
  #     resource_class
  #   else
  #     resource_class.with_less_stuff
  #   end
  # end

  # Override `resource_params` if you want to transform the submitted
  # data before it's persisted. For example, the following would turn all
  # empty values into nil values. It uses other APIs such as `resource_class`
  # and `dashboard`:
  #
  def resource_params
    permitted_params = super
    # Vacío = el de por omisión (2026-12-16: antes quedaba "" guardado); los números como números.
    permitted_params[:limits] = permitted_params[:limits].to_h.compact_blank.transform_values { |v| numeric_limit(v) }
    permitted_params[:selected_feature_flags] = params[:enabled_features].keys.map(&:to_sym) if params[:enabled_features].present?
    permitted_params
  end

  # See https://administrate-prototype.herokuapp.com/customizing_controller_actions
  # for more information

  def seed
    Internal::SeedAccountJob.perform_later(requested_resource)
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Account seeding triggered')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  # Módulos de Kontrolya: licencia (sin fecha o hasta), prueba (con días) o sin licencia (Kontrolya::Modules).
  def set_module
    Kontrolya::Modules.new(requested_resource).set!(params[:module_key], params[:module_status],
                                                    days: params[:module_days].presence&.to_i, until_date: module_until)
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Módulo actualizado')
    # rubocop:enable Rails/I18nLocaleTexts
  rescue ArgumentError => e
    redirect_back(fallback_location: [namespace, requested_resource], alert: e.message)
  end

  # Dali incluido (Kontrolya::AiTrial): hasta qué día usa la llave de Kontrolya; vacío = ya no la usa.
  def set_ai_trial
    date = if params[:grant_days].present?
             Date.current + (Kontrolya::AiTrial.days - 1) # «Dar N días desde hoy» (hoy cuenta como el primero)
           elsif params[:ai_trial_until].present?
             Date.parse(params[:ai_trial_until])
           end
    Kontrolya::AiTrial.set_until!(requested_resource, date)
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Dali incluido actualizado')
    # rubocop:enable Rails/I18nLocaleTexts
  rescue Date::Error
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], alert: 'Fecha no válida')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  # IA de cortesía (2026-12-16): borra la marca de «ya usada» para que el cliente pueda activar otra desde su Integración.
  def allow_ai_trial
    Kontrolya::AiCourtesy.allow_again!(requested_resource)
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'La cuenta puede activar otra cortesía')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  # Código de activación de un solo uso para esta cuenta (se muestra una vez).
  def module_code
    key = params[:module_key].to_s
    code = Kontrolya::Modules.new(requested_resource).generate_code!(key, until_date: module_until)
    flash[:module_code] = code
    flash[:module_name] = Kontrolya::Modules::CATALOG.dig(key, 'name')
    redirect_back(fallback_location: [namespace, requested_resource])
  rescue ArgumentError => e
    redirect_back(fallback_location: [namespace, requested_resource], alert: e.message)
  end

  # Una parte suelta de un módulo: «como el módulo» (sin elección) o apagada. El cliente solo prende o apaga módulos
  # (2026-12-03); esto es para el caso raro de un cliente que pida quitar solo una parte.
  def set_capability
    key = params[:capability].to_s
    raise ArgumentError, 'Esa parte no se puede apagar' unless Kontrolya::Capabilities.switchable_keys.include?(key)

    store_capability(requested_resource, key, params[:capability_value] == 'off' ? false : nil)
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Parte del módulo actualizada')
    # rubocop:enable Rails/I18nLocaleTexts
  rescue ArgumentError => e
    redirect_back(fallback_location: [namespace, requested_resource], alert: e.message)
  end

  def reset_cache
    requested_resource.reset_cache_keys
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Cache keys cleared')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  def destroy
    account = Account.find(params[:id])

    DeleteObjectJob.perform_later(account) if account.present?
    # rubocop:disable Rails/I18nLocaleTexts
    redirect_back(fallback_location: [namespace, requested_resource], notice: 'Account deletion is in progress.')
    # rubocop:enable Rails/I18nLocaleTexts
  end

  private

  def module_until = params[:module_until].present? ? Date.parse(params[:module_until]) : nil

  def store_capability(account, key, value)
    attrs = account.custom_attributes.to_h
    kontrolya = attrs[Kontrolya::Capabilities::KEY].to_h
    overrides = kontrolya['capabilities'].to_h.except(key)
    overrides[key] = value unless value.nil?
    account.update!(custom_attributes: attrs.merge(Kontrolya::Capabilities::KEY => kontrolya.merge('capabilities' => overrides)))
  end

  def numeric_limit(value)
    number = Float(value.to_s, exception: false)
    return value if number.nil?

    (number % 1).zero? ? number.to_i : number
  end
end
