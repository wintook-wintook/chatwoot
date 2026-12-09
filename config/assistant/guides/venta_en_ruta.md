---
key: venta_en_ruta
title: Venta en ruta y reparto (rutas, pedidos, repartos y liquidación)
areas: [sales]
keywords: [venta en ruta, preventa, ruta, rutas, ruta de hoy, mi ruta de venta, visitar clientes, levantar pedido, pedido, pedidos, no compro, reparto, repartos, armar reparto, entregar, entrega, entrega parcial, devolucion, cobro contra entrega, cobrar, efectivo, transferencia, a credito, liquidar, liquidacion, faltante, sobrante, chofer, choferes, camion, camiones, flotilla, vehiculo de reparto, liga del chofer, liga fija, cambiar liga, sin senal, mala senal, sin internet, por enviar, enviar ahora, ultimo reporte, efectividad, distribuidora]
pages: [route_today, route_orders, delivery_runs, route_fleet, sales_routes, route_sales_report]
sources: [app/javascript/dashboard/views/routeSales/*.vue, app/services/route_sales/*.rb, app/controllers/api/v1/accounts/route_day_controller.rb, app/controllers/api/v1/accounts/delivery_runs_controller.rb, app/controllers/public/delivery_runs_controller.rb, app/views/public/delivery_runs/show.html.erb, app/controllers/public/drivers_controller.rb, app/views/public/drivers/show.html.erb, app/services/route_sales/driver_link.rb, app/javascript/dashboard/i18n/locale/es/routeSales.json, config/kontrolya/modules.yml]
reviewed: 2026-12-09
---
## Para qué sirve
Para distribuidoras: el vendedor visita a los clientes de su ruta del día y levanta el pedido; después el camión sale con los pedidos, el chofer marca entregas y cobros desde su celular y, al regresar, se liquida.

## Dónde está
Todo es el módulo «Venta en ruta y reparto» (Ajustes › Tu empresa › Módulos, [[business_modules]]), que también trae el Control de viáticos ([[viaticos]]); al apagarlo se ocultan todas sus opciones y no se borra nada.
- Catálogos › Ventas › «Rutas y flotilla» ([[route_fleet]]), en pestañas: «Rutas» ([[sales_routes]]: cada ruta con su vendedor, días y clientes en orden), «Camiones» y «Choferes» de tu empresa.
- Ventas › «Venta en ruta»: se abre con sus tres opciones, en el orden del día:
  - «Ruta de hoy» ([[route_today]]): el día del vendedor (también el botón «Ruta de hoy» en la app de Dali).
  - «Pedidos» ([[route_orders]]): lo que se levantó, por surtir.
  - «Repartos» ([[delivery_runs]]): armar el reparto, la liga del chofer y liquidar.
- Informes › «Venta en ruta» ([[route_sales_report]]).
- Lo que queda a crédito se cobra en Ventas › «Cobranza» ([[collections]]).

## Cómo se hace
### Rutas y flotilla (primero choferes y camiones, luego las rutas)
1. Ten al menos un tipo de equipo (por ejemplo «Camión» o «Vehículo») en Catálogos › Casos y servicio › «Taller tipos equipo» ([[equipment_types]]).
2. En Catálogos › Ventas › Rutas y flotilla › pestaña «Choferes», «Agregar chofer» (nombre y WhatsApp de 10 dígitos; se acepta con espacios). No es usuario: es un contacto de tu empresa (Ajustes › Tu empresa › Uso interno, [[internal_use]]). Si ese WhatsApp ya es de un contacto sin empresa, se vuelve chofer; si es de un cliente, avisa.
3. En la pestaña «Camiones», «Agregar camión» (tipo, placas, nombre y chofer habitual): queda como equipo de tu empresa marcado de reparto. Si el equipo ya existe (por ejemplo, lo dio de alta el taller interno), «Usar un equipo que ya tengo». Solo los equipos de tu empresa (uso interno) pueden ser de reparto. «Quitar de reparto» no borra el equipo: sigue en el taller y en viáticos.
4. Cada chofer tiene su **liga fija**: «Copiar su liga» y mándasela una vez; que la guarde en la pantalla de inicio de su celular. Si pierde el celular o deja de trabajar contigo, «Cambiar liga» (la anterior deja de servir).

### Rutas
1. Catálogos › Ventas › Rutas y flotilla › pestaña «Rutas» › «Nueva ruta»: nombre, vendedor y los días que se recorre.
2. Busca y agrega a sus clientes; ordénalos con las flechas (es el orden de la visita).

### El vendedor: Ruta de hoy
1. Ventas › Venta en ruta › Ruta de hoy (o el botón en la app de Dali): sus clientes del día en orden, con dirección (abre Maps) y teléfono. Arriba dice «Te faltan N de M clientes» y cada cliente sale «Por visitar», «Con pedido» o «No compró». Con la fecha de arriba ves otro día; quien ve todo Ventas elige además el vendedor (o «La mía»). Si no sale nadie, revisa que la ruta tenga vendedor y ese día marcado.
   «Registrar gasto» (si tienes Control de viáticos) te lleva a capturar un gasto del camino.
2. «Levantar pedido»: busca productos del catálogo, pon cantidades y «Guardar pedido» (con el precio e impuestos del catálogo).
   El pedido se guarda primero en el celular y se manda solo: con mala señal o sin señal a ratos sale «Sin señal · 3 por enviar» y se envía en cuanto regresa la señal (o con «Enviar ahora»). Mientras, se ve como «sin enviar» y sin folio; nunca se duplica. Se respeta el precio con el que se levantó; si cambió en el catálogo mientras, queda anotado en el pedido.
   Sin señal busca en el catálogo guardado en el celular y muestra el día que se guardó la última vez que hubo señal (hay que abrir Ruta de hoy al menos una vez con señal).
3. Si no compró, elige el motivo en «No compró…» (cerrado, tiene producto, no estaba el encargado, sin dinero, otro).
4. Con Dali: «pedido para Abarrotes López: 10 cajas de agua y 5 de refresco» te muestra el pedido para confirmar; «López no compró, tenía producto» lo registra.

### Repartos
1. Ventas › Venta en ruta › Repartos › «Armar reparto»: día, camión (pone a su chofer habitual), chofer y los pedidos por surtir. Esos pedidos pasan a «En reparto».
2. El chofer abre su liga fija (la de siempre) y ve los repartos que le tocan; en cada entrega marca Entregado, Parcial o Devolución, quién recibió y el cobro (efectivo, transferencia o a crédito). «Mandar liga al chofer» le avisa por WhatsApp cuántas entregas tiene; si WhatsApp no deja (ventana de 24 h sin plantilla), «Copiar liga».
3. **Sin señal:** al abrir la liga con señal (por ejemplo en el almacén) el reparto queda guardado en su celular; la liga abre aunque no haya señal, lo que marca se guarda y se manda solo al regresar la señal. En el reparto se ve «Último reporte del chofer: hace N min».
4. Lo que queda a crédito pasa solo a Cobranza; cuando el cliente lo paga, se registra en Ventas › Cobranza › Clientes › «Registrar pago» ([[cobranza]]).
5. De respaldo, quien arma el reparto o el capturista pueden «Marcar» una entrega.

### Liquidar
1. Al regresar, en el reparto escribe el «Efectivo que entregó» y «Liquidar». Si hay entregas sin marcar y el chofer no reporta desde hace media hora, avisa que pudo marcarlas sin señal: espera a que tenga señal o liquida de todos modos.
   Con Control de viáticos se ven también los viáticos del chofer ese día.
2. Queda el resumen: entregados, parciales, devoluciones, efectivo y transferencias, lo a crédito y la diferencia (faltante o sobrante). Lo no entregado regresa a «Por surtir».

### Informe
- Informes › Venta en ruta: efectividad por vendedor (visitas, con pedido y su %, lo vendido, motivos de «no compró») y repartos por chofer (entregas y diferencias de efectivo); con Control de viáticos, lo gastado de cada uno.

## Reglas y límites
- El vendedor ve su ruta y sus pedidos; quien ve todo Ventas (Supervisor, Administrador) ve todo, arma repartos y liquida.
- Un pedido se cancela solo mientras está «Por surtir».
- La liga del chofer muestra solo sus repartos abiertos; deja de servir con «Cambiar liga» o si se apaga el módulo.
- Los pedidos de ruta no salen en Ventas › Cotizaciones: van en Ventas › Venta en ruta › Pedidos.
- Sin señal no funciona Dali (necesita internet): se usa la pantalla Ruta de hoy. Ruta de hoy necesita haberse abierto antes con señal; la liga del chofer abre aunque no haya señal desde la mañana.
- El pedido toma el precio del producto en el catálogo (el de su lista predeterminada, «Precio de lista»). Aún no se lleva inventario en el camión (autoventa) ni lista de precios por cliente.
- Una ruta sin vendedor no sale en ninguna Ruta de hoy.
