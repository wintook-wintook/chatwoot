# rubocop:disable Layout/LineLength -- quejas y verdades en un renglón
# Tercera medición de docs/dali_terceros_y_correo_plan.md §9: las 2 que se corrigieron sin medir y «¿qué agentes tengo en ejecución?», que en
# una plática real contestó con todos los que existen. BENCH_SET=7.
require_relative 'platica_casos_6'

module PlaticaBench
  CASES.select! { |item| %w[wa_plantillas gmail_contrasena].include?(item[:id]) }

  add('agentes_en_ejecucion', 'dato', ask: 'que agentes ia tengo en ejecucion?', follow: ['¿y Cobranza está trabajando?'], turns: 2,
                                      truth: 'Existen 9 y trabajan 2: Recepción (atiende Ventas) y Promociones (una campaña en curso). Cobranza existe, pero no trabaja.') do
    %w[Admisiones Cobranza Citas Encuestas Garantías Postventa Reservas].each { |name| create(:tracking_template, account: account, name: name) }
    create(:tracking_template, account: account, name: 'Recepción', engine: '2', attending: true, attend_inbox_ids: [inbox.id])
    promo = create(:tracking_template, account: account, name: 'Promociones')
    TrackingCampaign.create!(account: account, name: 'Fin de año', status: 'running', inbox: inbox, tracking_template: promo)
  end
end
# rubocop:enable Layout/LineLength
