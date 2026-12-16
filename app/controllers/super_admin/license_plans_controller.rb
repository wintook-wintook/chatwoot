# frozen_string_literal: true

# Súper Administrador › Planes (2026-12-16): el catálogo de planes de licencia (LicensePlan). Crear, editar,
# «Duplicar como nuevo plan», descontinuar y volver a la venta. No hay borrar. Cada cambio queda en su bitácora.
# Etapa 1: solo el catálogo; todavía no se asigna a las cuentas.
#
#   GET   /super_admin/license_plans                lista (a la venta primero) y módulos que no están en ningún plan
#   GET   /super_admin/license_plans/new | :id/edit formulario
#   POST  /super_admin/license_plans                crea
#   PATCH /super_admin/license_plans/:id            guarda
#   GET   /super_admin/license_plans/:id            detalle con su bitácora
#   POST  /super_admin/license_plans/:id/duplicate  { name } copia a la venta
#   POST  /super_admin/license_plans/:id/discontinue | resume
# rubocop:disable Rails/I18nLocaleTexts -- el Súper Administrador está en español, como sus demás avisos
class SuperAdmin::LicensePlansController < SuperAdmin::ApplicationController
  before_action :set_plan, only: %i[show edit update duplicate discontinue resume]

  def index
    @plans = LicensePlan.ordered.includes(:next_plan)
    @missing = LicensePlan.modules_without_plan
  end

  def show; end

  def new
    @plan = LicensePlan.new(trial_days: LicensePlan::DEFAULT_TRIAL_DAYS, users_included: 2)
  end

  def edit; end

  def create
    @plan = LicensePlan.new(plan_params)
    return render(:new, status: :unprocessable_entity) unless persist('lo creó')

    redirect_to super_admin_license_plan_path(@plan), notice: "Plan «#{@plan.name}» creado"
  end

  def update
    @plan.assign_attributes(plan_params)
    return render(:edit, status: :unprocessable_entity) unless persist

    redirect_to super_admin_license_plan_path(@plan), notice: 'Plan guardado'
  end

  def duplicate
    original = @plan
    copy = @plan = original.duplicate(params[:name].to_s.squish.presence || "#{original.name} (copia)")
    unless persist("lo creó como copia de «#{original.name}»")
      return redirect_back(fallback_location: super_admin_license_plans_path, alert: copy.errors.full_messages.to_sentence)
    end

    redirect_to edit_super_admin_license_plan_path(copy), notice: "Copia «#{copy.name}» creada: revísala y guárdala"
  end

  def discontinue = change_status('discontinued', 'Plan descontinuado: ya no se asigna a cuentas nuevas')

  def resume = change_status('on_sale', 'El plan está otra vez a la venta')

  private

  def set_plan = @plan = LicensePlan.find(params[:id])

  def change_status(status, notice)
    @plan.status = status
    persist
    redirect_to super_admin_license_plan_path(@plan), notice: notice
  end

  # Guarda y anota en la bitácora lo que cambió (o `created`, al crearlo).
  def persist(created = nil)
    @plan.save_with_default!
    changes = LicensePlans::Changes.new(@plan)
    summary = created || changes.summary
    @plan.events.create!(actor: current_super_admin&.email, summary: summary, changes_made: changes.details) unless summary == 'sin cambios'
    true
  rescue ActiveRecord::RecordInvalid
    false
  end

  def plan_params
    permitted = params.require(:license_plan).permit(:name, :users_included, :extra_users, :trial_days, :next_plan_id, :default_for_new,
                                                     :free, :price, :currency, :period, :offer_from, :offer_until, :notes,
                                                     modules: [], limits: LicensePlan::LIMIT_KEYS)
    price = permitted.delete(:price)
    permitted[:price_cents] = price.present? ? (price.to_s.delete(',').to_d * 100).round : nil
    permitted[:modules] ||= []
    permitted
  end
end
# rubocop:enable Rails/I18nLocaleTexts
