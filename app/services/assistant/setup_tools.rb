# frozen_string_literal: true

# Asistente (Dali) — «Arma tu cuenta con Dali»: con el giro del negocio propone los tipos de caso,
# sus etapas y los motivos de cierre (Cases::QuickSetup). Solo administradores. Se incluye en
# Assistant::Tools; lo confirmado lo hace Assistant::SetupRunner.
module Assistant::SetupTools
  include Assistant::BookingTools # Plan-Agenda-Citas: agendar con tipo de cita (va con lo de armar la agenda de la cuenta)
  SETUP_PROPOSAL_TOOLS = %w[propose_account_setup propose_booking].freeze # propose_booking: Assistant::BookingTools
  NAVIGATION_TOOLS = %w[open_page open_builder].freeze # abren una pantalla (Assistant::Tools#call)
  CLASS_NAMES = { 'commercial' => 'ventas', 'support' => 'servicio', 'work_order' => 'orden de trabajo',
                  'project' => 'proyecto' }.freeze

  # Lo de armar o cambiar la cuenta lo hace Dali · Constructor: se abre su pantalla con el pedido ya escrito (la pantalla
  # lo manda sola). Solo administradores.
  # «Tengo mi inventario en un Excel, ¿cómo lo agrego?» no es de armar la cuenta (2026-12-17): se importa en su pantalla. El
  # modelo abría el Constructor aunque la regla lo decía: se le regresan las guías una vez.
  def import_guides(text)
    return if @import_guides_given || !Assistant::GuideTools.import_file?(text)

    @import_guides_given = true
    guides = Assistant::Guides.search(text, @grant)
    (@guides_now ||= []).concat(guides.pluck(:key))
    guides.presence
  end

  def open_builder(args)
    guides = import_guides("#{turn.to_h[:question]} #{args['pedido']}")
    if guides
      return { result: { error: 'Su Excel sí se puede importar, pero en la pantalla de esos datos, no en el Constructor. Lee AHORA con ' \
                                'read_guide la guía que encaje y dale sus pasos tal cual.', guides: guides } }
    end
    return { result: { error: 'Armar o cambiar la cuenta lo hace un administrador, en «Construye tu Kontrolya con Dali».' } } unless @grant.admin?

    text = args['pedido'].to_s.squish.first(500)
    path = "/app/accounts/#{@account.id}/constructor"
    path += "?pedir=#{ERB::Util.url_encode(text)}" if text.present?
    { result: { ok: true, opened: 'Constructor', nota: 'Di en una línea que te abriste el Constructor con su pedido.' }, navigate: path }
  end

  def prepare_account_setup(args)
    raise ArgumentError, 'Armar los tipos de caso y sus etapas lo hace un administrador de la cuenta.' unless @grant.admin?

    setup = quick_setup(args)
    raise ArgumentError, setup.problems.first if setup.problems.any?

    payload = { 'types' => setup.types.map(&:stringify_keys), 'reasons' => setup.reasons,
                'retire_defaults' => args['retire_defaults'] == true }
    [payload, { 'rows' => setup_rows(setup) }]
  end

  private

  def quick_setup(args)
    Cases::QuickSetup.new(@account, types: args['case_types'], reasons: { 'won' => args['won_reasons'], 'lost' => args['lost_reasons'] },
                                    retire_defaults: args['retire_defaults'] == true)
  end

  def setup_rows(setup)
    rows = setup.types.map { |t| ["#{t[:name]} (#{CLASS_NAMES[t[:case_class]]})", t[:stages].join(' → ')] }
    rows << ['Motivos de venta ganada', setup.reasons['won'].join(', ')] if setup.reasons['won'].present?
    rows << ['Motivos de venta perdida', setup.reasons['lost'].join(', ')] if setup.reasons['lost'].present?
    retire = setup.defaults_to_retire
    rows << ['Se retiran (sin casos)', retire.join(', ')] if retire.any?
    rows
  end
end
