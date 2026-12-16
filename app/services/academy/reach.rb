# frozen_string_literal: true

# Academia (2026-12-16): cada quien ve solo los pasos de las pantallas que su rol puede abrir.
#   - La pantalla de un paso es su `screen:` (de qué pantalla habla una lección) o su `page:` (a dónde lleva «Hazlo»),
#     claves de config/assistant/pages.json.
#   - El área de la pantalla sale de su lugar en el menú (el principio de su label: «Ventas › …» → sales). Inicio,
#     Casos, Catálogos y Mi perfil no son de un área: los ve cualquiera.
#   - El Distribuidor además no abre lo de Distributors.blocked_page? (su lista blanca).
#   - Un ejercicio pide poder cambiar en esa área («Solo lo suyo» o «Todo»), no solo verla.
# Así, si el Administrador cambia los permisos de un rol, la capacitación de ese rol cambia sola.
module Academy::Reach
  AREA_BY_MENU = {
    'Conversaciones' => 'conversations', 'Ventas' => 'sales', 'Servicio' => 'service', 'Clientes' => 'clients',
    'Campañas' => 'campaigns', 'Agentes IA' => 'ai_agents', 'Informes' => 'reports', 'Ajustes' => 'settings'
  }.freeze
  WRITE_LEVELS = %w[own all].freeze

  module_function

  def step?(grant, step)
    page = step.screen.presence || step.page.presence
    return true if page.nil? || Academy::Catalog::PRACTICE_PAGES.include?(page)
    return false unless open?(grant, page)

    step.exercise? ? writes?(grant, page) : true
  end

  def open?(grant, page)
    return false if distributor?(grant) && Distributors.blocked_page?(page)

    area = area(page)
    area.nil? || grant.allowed?(area)
  end

  def writes?(grant, page)
    area = area(page)
    area.nil? || WRITE_LEVELS.include?(grant.level(area))
  end

  def area(page)
    label = Assistant::Pages.label(page).to_s
    AREA_BY_MENU[label.split('›').first.to_s.strip]
  end

  def distributor?(grant) = grant.respond_to?(:distributor?) && grant.distributor?
end
