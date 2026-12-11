# Plan-Constructor-CRM K2 — «Construye tu Kontrolya con Dali» (solo el Administrador).
#
#   GET   /crm_builder            el plano (borrador), la plática, lo que ya tiene la cuenta y lo que haría «Construir»
#   POST  /crm_builder/messages   { content }  Dali contesta y ajusta el plano (CrmBuilder::Chat)
#   PATCH /crm_builder/plan       { plan }     cambios a mano desde la pantalla (quitar algo, prender o apagar un módulo)
#   POST  /crm_builder/build      aplica el plano (CrmBuilder::Apply) y regresa lo que hizo
#   POST  /crm_builder/undo       deshace la última construcción (CrmBuilder::Undo)
#   POST  /crm_builder/reset      empieza otra plática (la de antes se guarda; el plano vuelve a lo que tiene la cuenta)
class Api::V1::Accounts::CrmBuilderController < Api::V1::Accounts::BaseController
  MAX_CONTENT = 2000

  before_action :check_admin
  before_action :set_draft

  def show
    render json: state
  end

  def messages
    content = params[:content].to_s.strip.first(MAX_CONTENT)
    return render(json: { error: 'Escribe algo.' }, status: :unprocessable_entity) if content.blank?

    CrmBuilder::Chat.new(@draft).reply(content)
    render json: state
  end

  def plan
    @draft.update!(data: CrmBuilder::Plan.normalize(params.require(:plan).permit!.to_h))
    render json: state
  end

  def build
    return render(json: { error: I18n.t('crm_builder.nothing_to_build') }, status: :unprocessable_entity) if diff.changes.empty?

    built = @draft
    @draft = CrmBuilder::Apply.new(built, current_user).call
    @snapshot = nil
    render json: state.merge(built: built_json(built.reload))
  end

  def undo
    last = AccountBlueprint.last_built(Current.account)
    return render(json: { error: I18n.t('crm_builder.nothing_to_undo') }, status: :unprocessable_entity) unless last

    report = CrmBuilder::Undo.new(last).call
    @snapshot = nil
    render json: state.merge(undone: report)
  end

  # La plática anterior se guarda (archived); la nueva arranca con lo que la cuenta tiene hoy.
  def reset
    @draft.archive!
    @draft = AccountBlueprint.fresh(Current.account, current_user)
    render json: state
  end

  private

  def check_admin
    render_access_denied unless Current.account_user&.administrator?
  end

  def set_draft
    @draft = AccountBlueprint.draft_for(Current.account, current_user)
  end

  def snapshot = @snapshot ||= CrmBuilder::Snapshot.new(Current.account).call

  def diff = CrmBuilder::Diff.new(snapshot, @draft.data)

  def state
    current = diff
    last = AccountBlueprint.last_built(Current.account)
    { plan: @draft.data, messages: @draft.messages, snapshot: snapshot, changes: current.changes, kept: current.kept,
      last_built: last && built_json(last), next_steps: last && CrmBuilder::NextSteps.new(Current.account).call,
      assistant_name: Assistant::Settings.name_for(Current.account), available: CrmBuilder::Chat.new(@draft).available? }
      .merge(catalogs)
  end

  # Los nombres para pintar el plano: módulos, plantillas, lo que ya existe y las etapas fijas de cada clase.
  def catalogs
    { modules: Kontrolya::Modules::CATALOG.transform_values { |m| m.slice('name', 'about') },
      presets: { unit_types: UnitSales::Presets.all.to_h { |p| [p['preset'], p['plural']] },
                 equipment_types: Workshop::Presets.all.to_h { |p| [p['preset'], p['plural']] },
                 surveys: Surveys::Presets.all.to_h { |p| [p['preset'], p['name']] },
                 obligation_types: Obligations::Presets::LIST.to_h { |p| [p[:key], p[:name]] } },
      features: features_json, fixed_stages: CrmBuilder::Plan::FIXED_LABELS }
  end

  # Lo que ya existe en Kontrolya y va a usar: nombre y dónde está (para «Ya existe en Kontrolya»).
  def features_json
    keys = Array(@draft.data['features'])
    Assistant::Guides.all.select { |g| keys.include?(g.key) }.to_h do |guide|
      [guide.key, { title: guide.title, where: guide.pages.filter_map { |page| Assistant::Pages.label(page) }.first }]
    end
  end

  def built_json(blueprint)
    { id: blueprint.id, built_at: blueprint.built_at, done: blueprint.result['done'], skipped: blueprint.result['skipped'] }
  end
end
