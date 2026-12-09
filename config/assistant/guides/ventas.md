---
key: ventas
title: Panorama de Ventas
areas: [sales]
keywords: [ventas, area de ventas, menu de ventas, vender, oportunidades, embudo de contactos, cotizaciones, presupuesto, metas, dashboard de ventas, productos, catalogo, prospecto, vendido, sin iva, por donde empiezo, cobranza, venta en ruta, control de viaticos, horas por cobrar, donde quedo]
pages: [opportunities, contact_funnel, quotes, budget, my_budget, route_today, route_orders, delivery_runs, collections, travel_expenses, billable_hours, pipeline, catalog, contact_funnels, business_modules]
sources:
  - app/javascript/dashboard/components/layout/config/sidebarItems/v2/index.js
  - app/services/quotes/opportunity_sync.rb
  - config/kontrolya/modules.yml
reviewed: 2026-12-09
---
## Para qué sirve
El área Ventas lleva al cliente desde la primera conversación hasta la venta ganada y cobrada: el prospecto entra al Embudo de contactos, se convierte en oportunidad, se le manda una cotización y, al ganarse, cuenta para la meta.

## Dónde está
El menú Ventas, en este orden (al entrar abre Oportunidades en la última vista que usaste; sin casos, el Embudo de contactos):
- Ventas › Oportunidades ([[opportunities]]): las ventas en curso, en Lista, Tablero o Dashboard.
- Ventas › Embudo de contactos ([[contact_funnel]]): las conversaciones con prospectos, antes de ser oportunidad. Los embudos se crean en Ajustes › Embudos de contactos (administrador).
- Ventas › Cotizaciones ([[quotes]]): las propuestas con precios que se le mandan al cliente (también desde la oportunidad, en «Más ▾» › Cotizaciones).
- Ventas › Presupuesto ([[budget]]): las metas de venta de todos y su avance. Solo lo ven el Administrador y el Supervisor; los demás ven sus metas en Inicio › Mi presupuesto ([[my_budget]]).
- Ventas › Venta en ruta (solo con el módulo «Venta en ruta y reparto»): se abre con «Ruta de hoy», «Pedidos» y «Repartos». Ver [[venta_en_ruta]].
- Ventas › Inventario de unidades ([[unit_inventory]], solo con el módulo «Venta de unidades»): autos, lotes, casas o maquinaria que se venden una sola vez. Ver [[venta_de_unidades]].
- Ventas › Cobranza ([[collections]]): la cartera por cobrar y su agente (solo administradores). Ver [[cobranza]].
- Ventas › Control de viáticos ([[travel_expenses]]): gastos de vendedores y choferes (viene con el módulo «Venta en ruta y reparto»). Ver [[viaticos]].
- Ventas › Horas por cobrar ([[billable_hours]]): sale cuando tu cuenta ya cobra por hora (algún cliente con tarifa por hora, un producto de tarifa elegido o una póliza con horas). Ver [[horas_cobrables]].
- Fuera del menú de Ventas: Informes › Dashboard de ventas ([[pipeline]]) con las cifras, Catálogos › Productos y servicios ([[catalog]]) con lo que vendes y sus precios (fijos o variables), y en Catálogos › Ventas las condiciones de venta ([[sales_conditions]]), los tipos de contrato, Rutas y flotilla y los «Tipos de cita» ([[appointment_types]]). «Tipos de unidad» quedó en Catálogos › Casos y servicio ([[unit_types]]).
- Los módulos se prenden o apagan en Ajustes › Tu empresa › Módulos ([[business_modules]]); al apagar uno se ocultan sus opciones y no se borra nada.

## Cómo se hace
### El camino de una venta
1. Llega una conversación y su tarjeta entra al Embudo de contactos.
2. Cuando hay interés real, la tarjeta pasa a Convertido y nace la oportunidad (o la creas en Ventas › Oportunidades con «Oportunidad»).
3. Desde la oportunidad haces la cotización con productos del catálogo y la envías.
4. El cliente la acepta desde su enlace (o tú la marcas «Ganada») y la oportunidad queda Ganada; si no, Perdida con su motivo.
5. Lo ganado suma al Presupuesto y al Dashboard de ventas. Si se cobra en partes, los pagos de la cotización (cobro por hitos) entran a Cobranza.

## Dudas frecuentes
- ¿Lo vendido lleva IVA? No. Todo lo vendido se cuenta sin IVA y una vez por trato: con la cotización aceptada (subtotal menos descuento) si la hay; si no, con el monto de la oportunidad.
- No veo «Venta en ruta» ni «Control de viáticos»: prende el módulo «Venta en ruta y reparto» en Ajustes › Tu empresa › Módulos (Administrador).
- No veo «Inventario de unidades»: prende el módulo «Venta de unidades» en Ajustes › Tu empresa › Módulos.
- No puedo cambiar el precio en una cotización: el producto tiene precio fijo y tu rol no tiene el permiso «Cambiar precios» (Ajustes › Roles). Ver [[cotizaciones]].
- No veo «Horas por cobrar»: sale hasta que algún cliente tiene tarifa por hora, la cuenta eligió un producto de tarifa o hay una póliza con horas.
- No veo «Presupuesto»: es de Administrador y Supervisor; tus metas están en Inicio › Mi presupuesto.
- Para el detalle, consulta estas guías: [[oportunidades]], [[embudo_contactos]], [[cotizaciones]], [[catalogo_productos]], [[presupuesto]] y [[dashboard_ventas]].
- Dali contesta «¿cómo vamos este mes?», «¿quién va atrás de su meta?» o «¿qué cierra esta semana?» con las cifras reales.

## Quién puede
Lo que ves depende del nivel de Ventas de tu rol: «Todo», «Solo lo suyo», «Ve todo (sin cambiar)» o «No entra». El Vendedor ve solo lo suyo; el Supervisor y el Administrador, todo. Cobranza es solo de administradores; Horas por cobrar, de quien ve Ventas completo (sin «Solo lo suyo») y del Administrador.
