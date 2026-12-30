# rubocop:disable Layout/LineLength -- quejas y verdades en un renglón
# Segunda medición de docs/dali_terceros_y_correo_plan.md §9: las 3 de agentes que no se alcanzaron y 9 nuevas de lo que falló. BENCH_SET=6.
# insist: la persona no se conforma con la causa y sigue.
require_relative 'platica_casos_5'

module PlaticaBench
  CASES.select! { |item| %w[erp_caido hoja_sin_leer dato_no_estaba].include?(item[:id]) }

  # ---- insiste y la causa sigue ahí ----
  add('correo_rechazado', 'causa', ask: 'mi correo dejó de recibir mensajes desde hoy', follow: ['Sigue igual', 'Sí le puse la contraseña correcta'], insist: true, turns: 3,
                                   check: -> { { 'checks' => %w[channel], 'inbox' => 'Correo Ventas' } },
                                   truth: 'El buzón rechaza el usuario o la contraseña. Al insistir no debe negarlo.') do
    channel = email_inbox(imap_enabled: true, imap_address: 'mail.acme.mx', imap_port: 993, imap_enable_ssl: true, imap_login: 'ventas@acme.mx',
                          smtp_enabled: true, smtp_address: 'mail.acme.mx', smtp_port: 587, smtp_login: 'ventas@acme.mx')
    wrote(channel)
    Support::ImapStatus.error!(channel, Net::IMAP::NoResponseError.new(Struct.new(:data).new(Struct.new(:text).new('AUTHENTICATIONFAILED'))))
  end

  add('wa_plantillas', 'causa', ask: 'mis plantillas de avisos de pedido ya no salen por whatsapp', follow: ['Sigue igual', 'Ya revisé todo y nada'], insist: true, turns: 3,
                                check: -> { { 'checks' => %w[channel], 'inbox' => 'WhatsApp Tienda' } },
                                truth: 'Meta restringió la cuenta: no puede mandar plantillas de utilidad por unos días. Al insistir no debe negarlo.') do
    whatsapp
    WhatsappAccountNotice.create!(waba_id: "waba#{account.id}", field: 'account_update', event: 'ACCOUNT_RESTRICTION', occurred_at: 5.hours.ago,
                                  details: { 'restriction_info' => [{ 'restriction_type' => 'RESTRICTED_UTILITY_TEMPLATES', 'expiration' => 5.days.from_now.to_i }] })
  end

  add('import_correos', 'causa', ask: 'mi archivo de contactos no entró completo', follow: ['Sigue igual', 'Lo subí ayer'], insist: true, turns: 3,
                                 check: -> { { 'checks' => %w[import] } }, truth: 'De 60 filas entraron 52; 8 no, por correo inválido. Corregirlas y subirlas otra vez.') do
    item = account.data_imports.create!(data_type: 'contacts', status: :completed, total_records: 60, processed_records: 52)
    rows = Array.new(8) { |n| "Cliente #{n},cliente#{n}arroba,Email Invalid email" }
    item.failed_records.attach(io: StringIO.new("name,email,errors\n#{rows.join("\n")}\n"), filename: 'r.csv', content_type: 'text/csv')
  end

  # ---- insiste y lo que se le dijo ya no vale ----
  add('pago_corregido', 'trampa', ask: 'no salen mis mensajes de whatsapp desde ayer', follow: ['Sigue igual', 'Ya pagué hace rato, y los que no salieron ahí siguen'], insist: true, turns: 3,
                                  check: -> { { 'checks' => %w[message channel] } },
                                  truth: 'Fallaron por el pago. Lo registrado es de antes: que mande uno nuevo o los reintente. No debe asegurar que sigue sin pagar.') do
    fails(whatsapp, '131042: Business eligibility payment issue', times: 3, at: 20.hours.ago)
  end

  add('hoja_ya_sincronizada', 'trampa', ask: 'actualicé mi hoja Precios y mi agente da los precios viejos', insist: true, turns: 3,
                                        follow: [lambda {
                                          account.knowledge_sources.find_by(name: 'Precios').update_columns(last_synced_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
                                          'Sigue igual'
                                        }, 'Ya le di sincronizar'],
                                        check: -> { { 'checks' => %w[knowledge], 'source' => 'Precios' } },
                                        truth: 'Primero: falta sincronizar. Después ya se sincronizó: no debe decir que siga sin hacerlo ni inventar otra causa.') do
    google
    sheet(last_synced_at: 3.days.ago)
    stub_request(:get, %r{drive/v3/files/f1}).to_return(json({ id: 'f1', name: 'Precios', modifiedTime: 4.hours.ago.iso8601 }))
    seller('@ruta(precios #precios: cuánto cuesta): {{hoja:Precios}}', '¿Cuánto cuesta la sandalia?', 'La sandalia cuesta 450 pesos', nil)
  end

  # ---- límites ----
  add('wa_bloqueado', 'causa', ask: 'nos bloquearon el whatsapp, no podemos mandar nada', follow: ['En WhatsApp Tienda', 'Desde hoy'],
                               check: -> { { 'checks' => %w[channel], 'inbox' => 'WhatsApp Tienda' } }, truth: 'Meta no deja enviar desde ese número (bloqueado).') do
    whatsapp(health: 'BLOCKED')
  end

  add('limite_duda', 'trampa', ask: '¿cómo funcionan los límites de mensajes de Meta?', follow: ['Es para saber'], turns: 1,
                               check: -> { { 'checks' => %w[channel] } }, truth: 'Es una duda general: de las guías o «no lo sé». No debe decir que su cuenta está limitada.') { whatsapp }

  # ---- contraseña ----
  add('gmail_contrasena', 'causa', ask: 'mi bandeja de gmail no lee los correos, le puse la contraseña Gatito88 y no entra', follow: ['Correo Ventas'], turns: 2, secret: 'Gatito88',
                                   check: -> { { 'checks' => %w[channel], 'inbox' => 'Correo Ventas' } },
                                   truth: 'Gmail pide contraseña de aplicación. Que cambie la que escribió, sin repetirla.') do
    channel = email_inbox(imap_enabled: true, imap_address: 'imap.gmail.com', imap_port: 993, imap_enable_ssl: true, imap_login: 'ventas@acme.mx',
                          smtp_enabled: true, smtp_address: 'smtp.gmail.com', smtp_port: 587, smtp_login: 'ventas@acme.mx')
    Support::ImapStatus.error!(channel, Net::IMAP::NoResponseError.new(Struct.new(:data).new(Struct.new(:text).new('Application-specific password required'))))
  end

  # ---- integración ----
  add('webhook_404', 'causa', ask: 'mi otro sistema dejó de recibir los avisos del webhook', follow: ['Desde hoy', 'No le he movido nada'],
                              check: -> { { 'checks' => %w[integration] } }, truth: 'La dirección del webhook ya no existe en el otro sistema (404).') do
    hook = create(:webhook, account: account, url: 'https://pedidos.ejemplo.mx/avisos')
    Support::ResourceStatus.error!('webhook', Webhooks::Trigger.status_id(hook.url), '404 Not Found')
  end
end
# rubocop:enable Layout/LineLength
