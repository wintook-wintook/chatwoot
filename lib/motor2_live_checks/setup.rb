# frozen_string_literal: true

# Revisión con IA real (Motor2LiveChecks) — arma cada agente y sus datos de prueba DENTRO de la transacción que se deshace:
# autos de prueba, hoja en modo Datos, predefinidas, un producto y las campañas. Nada de esto queda.
class Motor2LiveChecks::Setup
  CARS = [['Nissan', 'Versa', 2018, 145_000, 'Sedán'], ['Chevrolet', 'Aveo', 2019, 165_000, 'Sedán'],
          ['Kia', 'Rio', 2017, 155_000, 'Hatchback'], ['Volkswagen', 'Gol', 2016, 118_000, 'Hatchback'],
          ['Hyundai', 'Accent', 2019, 189_000, 'Sedán'], ['Toyota', 'Yaris', 2020, 235_000, 'Sedán'],
          ['Kia', 'Forte', 2021, 289_000, 'Sedán'], ['Mazda', 'CX-5', 2020, 415_000, 'SUV']].freeze
  LISTS = { 'in_range' => CARS.select { |c| c[3].between?(100_000, 200_000) }.map(&:second), 'all_cars' => CARS.map(&:second) }.freeze
  FINANCING = "Manejamos estas opciones de financiamiento:\n\n*1. Crédito bancario*\n- Enganche desde 20%\n\n" \
              "*2. Crédito directo*\n- Sin checar buró"
  CATALOG = "Aquí puedes ver fotos y todo nuestro inventario en el catálogo de WhatsApp:\nhttps://wa.me/c/5210000000000"
  CLOSING = 'Gracias, ya tengo todo lo que necesito. {{asesor}} te escribe {{cuando}}.'

  def initialize(account) = @account = account

  # → { template:, campaign: (o nil), opener: (o nil) }
  def call(kind)
    Current.account = @account
    send(kind)
  end

  def calendar_host
    return @calendar_host if defined?(@calendar_host)

    @calendar_host = UserCalendarIntegration.where(account_id: @account.id).first&.user
  end

  private

  def inventory
    units!
    canned!
    prospects('price_source' => 'units', 'question_list' => ['¿Qué tipo de auto buscas?'], 'qualified_when' => 'Sabe qué auto quiere',
              'doubts' => true)
  end

  def sheet
    source = KnowledgeSource.create!(account: @account, name: "Revisión autos #{SecureRandom.hex(2)}", source_type: 'google_sheet',
                                     config: { 'sheet_mode' => 'data' })
    CARS.each_with_index do |(brand, model, year, price), i|
      GoogleSheetRow.create!(account: @account, knowledge_source: source, row_index: i + 1,
                             data: { 'MARCA' => brand, 'MODELO' => model, 'AÑO' => year.to_s, 'PRECIO' => price.to_s })
    end
    key = "google_sheet:#{source.id}"
    prospects({ 'price_source' => key, 'question_list' => ['¿Qué tipo de auto buscas?'] }, ['canned', key])
  end

  def appointments
    prospects('question_list' => ['¿Qué servicio te interesa?'], 'qualify_actions' => ['appointment'],
              'appointment_user_ids' => [calendar_host&.id].compact, 'appointment_minutes' => 45)
  end

  def customers = { template: form('customers', { 'human' => 'now' }, ['canned']) }

  def sell
    item = @account.catalog_items.create!(name: 'Mantenimiento preventivo revisión', price: 1200, kind: :service)
    campaign('offer', 'offer_what' => item.name, 'products' => [{ 'catalog_item_id' => item.id, 'promo_price' => '960' }])
  end

  def book
    campaign('appointments', 'offer_what' => 'Mantenimiento de aire acondicionado',
                             'facts' => { 'hook' => 'Diagnóstico gratis a domicilio', 'services' => 'Instalación y reparación' })
  end

  def communicate
    campaign('communicate', 'offer_what' => 'Horario de diciembre',
                            'facts' => { 'notice' => 'Del 24 de diciembre al 1 de enero cerramos. Urgencias al 33 1234 5678.' })
  end

  def invite
    starts = 5.days.from_now.in_time_zone('America/Mexico_City').change(hour: 10)
    event = @account.events.create!(name: 'Demo de producto revisión', starts_at: starts,
                                    location: 'Sucursal Centro', status: 1, description: 'Demostración en vivo y preguntas')
    campaign('invite', 'offer_what' => event.name, 'event_id' => event.id, 'offer_goal' => 'confirm', 'facts' => { 'cost' => 'Sin costo' })
  end

  def renew
    campaign('renew', 'offer_what' => 'Póliza anual', 'offer_goal' => 'done', 'renew_source' => { 'offsets' => [7, 1, 0] },
                      'facts' => { 'how' => 'Transferencia y nos mandas el comprobante', 'where_pay' => 'BBVA 0123456789' })
  end

  def survey
    campaign('survey', 'offer_what' => 'Encuesta de servicio',
                       'survey_items' => [{ 'text' => 'Del 0 al 10, ¿qué tanto nos recomendarías?', 'type' => 'scale10', 'low' => 7 },
                                          { 'text' => '¿Qué podemos mejorar?', 'type' => 'open' }])
  end

  def prospects(settings, sources = ['canned'])
    defaults = { 'qualify_actions' => [], 'qualify_handoff' => false, 'closing_message' => CLOSING, 'welcome' => '' }
    { template: form('prospects', defaults.merge(settings), sources) }
  end

  def form(kind, settings, sources)
    Motor2::Functions::Form.new(@account, { kind: kind, name: "Revisión #{kind}", inbox_ids: [], settings: settings, sources: sources },
                                user: admin).save
  end

  def units!
    type = UnitType.create!(UnitSales::Presets.find('car').merge('account_id' => @account.id, 'name' => 'Auto revisión'))
    InventoryUnit.where(account_id: @account.id).find_each(&:destroy)
    CARS.each_with_index do |(brand, model, year, price, body), i|
      InventoryUnit.create!(account: @account, unit_type: type, code: "RV#{i}", price: price, status: :available,
                            values: { 'brand' => brand, 'model' => model, 'year' => year, 'body' => body })
    end
  end

  def canned!
    CannedResponse.where(account_id: @account.id).destroy_all
    CannedResponse.create!(account_id: @account.id, short_code: '¿Qué opciones de financiamiento manejan?', content: FINANCING)
    CannedResponse.create!(account_id: @account.id, short_code: 'Catálogo y fotos de los vehículos', content: CATALOG)
  end

  def campaign(kind, brief)
    goal = %w[offer appointments].include?(kind) ? { 'offer_goal' => 'appointment' } : {}
    brief = TrackingCampaigns::Motor2Brief.brief({ 'kind' => kind }.merge(goal).merge(brief))
    camp = @account.tracking_campaigns.create!(name: "Revisión #{kind}", engine: '2', status: 'saved', user: admin, inbox: inbox,
                                               scheduled_for: Time.current, brief: brief)
    attend = TrackingCampaigns::CampaignAgent.starter(@account)
    attend['settings'].merge!('appointment_user_ids' => [calendar_host&.id].compact, 'quote' => { 'mode' => 'draft' })
    { template: TrackingCampaigns::CampaignAgent.new(camp, admin).save!(attend), campaign: camp,
      opener: "Hola, te escribimos por: #{brief['offer_what']}. ¿Te interesa?" }
  end

  def inbox = @account.inboxes.where(channel_type: 'Channel::Email').first || @account.inboxes.first

  def admin = @admin ||= @account.administrators.first || @account.users.first
end
