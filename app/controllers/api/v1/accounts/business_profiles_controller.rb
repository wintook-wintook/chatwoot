# frozen_string_literal: true

# Ajustes › Tu empresa (Plan-Organizador-Sectores, Fase 0) — a qué se dedica la empresa (sector) y qué capacidades
# de Kontrolya tiene prendidas. Solo administradores.
#   GET   /business_profile   { sector, sectors: [...], capabilities: [{ key, name, role, on, source, locked, … }] }
#   PATCH /business_profile   { sector?, capabilities?: { key => true | false | null }, sector_request?,
#                               internal_org_ids?: [] (Uso interno: las organizaciones que son tu empresa) }
#         Al cambiar de un sector a otro, lo que ya estaba prendido se queda (solo se suma); desde General se
#         acomoda a lo del sector nuevo.
#         null quita lo que decidió la empresa (vuelve a lo del sector). Las generales no se tocan (van para todos);
#         las base no se apagan; las que tienen bandera de Kontrolya apagada no se prenden.
class Api::V1::Accounts::BusinessProfilesController < Api::V1::Accounts::BaseController
  before_action :require_admin

  def show
    render json: profile_json
  end

  # Módulos (Kontrolya::Modules): el administrador activa la prueba de un módulo (una vez; se apaga sola al vencer).
  def start_trial
    with_workshop_setup { Kontrolya::Modules.new(Current.account).start_trial!(params[:module], Current.user) }
    render json: profile_json(Current.account.reload)
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # El Administrador prende o apaga un módulo con licencia (apagar solo oculta).
  def toggle_module
    enabled = ActiveModel::Type::Boolean.new.cast(params[:enabled])
    with_workshop_setup { Kontrolya::Modules.new(Current.account).set_enabled!(params[:module], enabled) }
    render json: profile_json(Current.account.reload)
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # El Administrador activa un módulo con el código que le dio Kontrolya.
  def redeem_code
    with_workshop_setup { Kontrolya::Modules.new(Current.account).redeem!(params[:code], Current.user) }
    render json: profile_json(Current.account.reload)
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def update
    attrs = Current.account.custom_attributes.to_h
    Current.account.update!(custom_attributes: attrs.merge(Kontrolya::Capabilities::KEY => profile_data(attrs)))
    Organization.set_internal_use!(Current.account, params[:internal_org_ids]) if params.key?(:internal_org_ids)
    render json: profile_json(Current.account.reload)
  end

  private

  # 2026-12-17: prender el módulo Taller (aquí, con prueba o con código) lo deja activo: crea «Servicio en taller» y la
  # mano de obra. Las cuentas que ya lo tenían prendido no cambian: lo activan en Taller tipos equipo.
  def with_workshop_setup
    before = Current.account.capability?(:workshop)
    ActiveRecord::Base.transaction do
      yield
      Current.account.reload
      Workshop::Setup.new(Current.account).call if !before && Current.account.capability?(:workshop)
    end
  end

  def profile_json(account = Current.account)
    internal = account.organizations.internal_use.ordered.map { |o| { id: o.id, name: o.name } }
    Kontrolya::Capabilities.new(account).as_json.merge(internal_orgs: internal, workshop: Workshop::Setup.status(account))
  end

  def profile_data(attrs)
    data = attrs[Kontrolya::Capabilities::KEY].to_h
    change_sector(data) if params.key?(:sector)
    data['capabilities'] = merged_overrides(data['capabilities'].to_h) if params.key?(:capabilities)
    data['sector_request'] = params[:sector_request].to_s.squish.first(500).presence if params.key?(:sector_request)
    data
  end

  # Lo que ya estaba prendido se queda (ver Kontrolya::Capabilities#carried_over).
  def change_sector(data)
    new_sector = sector_param
    kept = Current.account.capabilities.carried_over(new_sector)
    data['capabilities'] = data['capabilities'].to_h.merge(kept.index_with(true)) if kept.any?
    data['sector'] = new_sector
  end

  def sector_param
    key = params[:sector].to_s
    sector = Kontrolya::Capabilities::SECTORS[key]
    raise ActionController::BadRequest, 'sector' unless sector && sector['selectable']

    key
  end

  # Prender una capacidad prende también las que necesita (las generales ya van prendidas).
  def merged_overrides(current)
    current = current.slice(*Kontrolya::Capabilities.switchable_keys)
    changes = params.require(:capabilities).permit(Kontrolya::Capabilities.switchable_keys).to_h
    changes.each do |key, value|
      if value.nil? || value == ''
        current.delete(key)
      else
        on = ActiveModel::Type::Boolean.new.cast(value) == true
        current[key] = on
        (dependencies(key) & Kontrolya::Capabilities.switchable_keys).each { |dep| current[dep] = true } if on
      end
    end
    current
  end

  def dependencies(key, seen = [])
    Array(Kontrolya::Capabilities::CATALOG.dig(key, 'depends')).flat_map do |dep|
      seen.include?(dep) ? [] : [dep, *dependencies(dep, seen + [dep])]
    end
  end

  def require_admin
    render_access_denied unless access_grant.admin?
  end
end
