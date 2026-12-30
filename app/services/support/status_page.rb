# T3 (docs/dali_terceros_y_correo_plan.md §4): lo que publica el proveedor de su propio servicio. Confirma, no decide: suelen avisar tarde.
#   Support::StatusPage.trouble?('whatsapp') → true · false · nil (no se pudo saber)
# Se consulta solo con sospecha (Support::ProviderOutage), se guarda 5 minutos y no se manda ningún dato. Están los que tienen una consulta pública
# comprobada el 30/12/2026; Telegram, TikTok y LINE no la tienen.
module Support::StatusPage
  META = 'https://metastatus.com/data/orgs.json'.freeze
  PAGES = { 'whatsapp' => [:meta, 'whatsapp-business-api'], 'facebook_page' => [:meta, 'messenger'], 'instagram' => [:meta, 'ig-messenger'],
            'twilio' => [:statuspage, 'https://status.twilio.com/api/v2/status.json'],
            'openai' => [:statuspage, 'https://status.openai.com/api/v2/status.json'],
            'google' => [:google, 'https://www.google.com/appsstatus/dashboard/incidents.json'] }.freeze
  GOOGLE_PRODUCTS = ['Google Calendar', 'Google Docs', 'Google Drive', 'Google Sheets'].freeze
  TIMEOUT = 4

  module_function

  def trouble?(provider)
    kind, value = PAGES[provider]
    return unless kind

    Rails.cache.fetch("support:status_page:#{provider}", expires_in: 5.minutes) { send(kind, value) }
  rescue StandardError => e
    Rails.logger.warn("[Support::StatusPage] #{provider}: #{e.class}")
    nil
  end

  def get(url)
    response = HTTParty.get(url, timeout: TIMEOUT)
    raise "HTTP #{response.code}" unless response.success?

    JSON.parse(response.body)
  end

  def meta(id)
    services = get(META).find { |item| item['id'] == id }.to_h['services']
    services&.any? { |service| service['status'] != 'No known issues' }
  end

  # maintenance es un mantenimiento avisado, no una falla.
  def statuspage(url) = %w[minor major critical].include?(get(url).dig('status', 'indicator'))

  def google(url)
    get(url).any? { |item| item['end'].blank? && Array(item['affected_products']).any? { |product| GOOGLE_PRODUCTS.include?(product['title']) } }
  end
end
