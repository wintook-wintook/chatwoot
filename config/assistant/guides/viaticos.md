---
key: viaticos
title: Control de viáticos (gastos de vendedores y choferes)
areas: [sales]
keywords: [viaticos, gastos, gasto, gasolina, casetas, comida, hospedaje, estacionamiento, ticket, factura, comprobante, anticipo, anticipo de viaticos, reembolso, reembolsar, aprobar gasto, rechazar gasto, chofer, choferes, capturista, capturar gastos, vendedor, gastos del equipo, cerrar viaje, saldo del anticipo, regresa, se le debe]
pages: [travel_expenses]
sources: [app/javascript/dashboard/views/travelExpenses/*.vue, app/controllers/api/v1/accounts/travel_expenses_controller.rb, app/services/travel_expenses/*.rb, app/models/travel_expense.rb, app/models/travel_advance.rb, app/javascript/dashboard/i18n/locale/es/travelExpenses.json, config/kontrolya/modules.yml]
reviewed: 2026-12-09
---
## Para qué sirve
Llevar los gastos de quienes salen (vendedores y choferes): gasolina, casetas, comida, hospedaje, estacionamiento, refacciones en ruta. Cada gasto con su ticket se revisa, se aprueba o rechaza y se reembolsa; también se dan anticipos de viaje que se comprueban con los gastos.

## Dónde está
- Ventas › «Control de viáticos» ([[travel_expenses]]). Sale si el módulo «Venta en ruta y reparto» está prendido en Ajustes › Tu empresa › Módulos ([[business_modules]]).
- Arriba eliges el periodo («Desde» y «Hasta») y ves el «Total del periodo». Las pestañas: «Registro», «Por revisar», «Reembolsos y anticipos» y «Reportes».
- El vendedor también llega con «Registrar gasto» desde su Ruta de hoy ([[venta_en_ruta]]).
- Los choferes no son usuarios: son contactos de tu empresa (la organización marcada en Ajustes › Tu empresa › «Uso interno», [[internal_use]]). Ver [[tu_empresa]].

## Quién hace qué
- El vendedor registra sus propios gastos y ve solo los suyos.
- El capturista registra a nombre de cualquiera (usuarios y choferes): es el permiso «Capturar viáticos a nombre de otros» de su rol (Ajustes › Roles, [[roles]]).
- Quien aprueba (permiso «Aprobar y reembolsar viáticos»; Supervisor y Administrador ya lo traen) revisa, reembolsa y da anticipos.

## Cómo se hace
### Registrar un gasto
1. Pestaña «Registro» › «Registrar gasto».
2. Elige «A nombre de», la «Fecha», el «Tipo de gasto» (Gasolina, Casetas, Comida, Hospedaje, Estacionamiento, Refacción en ruta u Otro), el «Monto» y sube la «Foto o PDF del ticket». Palomea «Tiene factura» si la hay (basta el ticket). Una nota opcional.
3. «Registrar»: queda «Por revisar». Mientras esté así se puede borrar.

### Aprobar o rechazar
1. Pestaña «Por revisar»: palomea uno o varios.
2. «Aprobar (N)» o «Rechazar» (pide «¿Por qué se rechaza?», que ve quien lo registró).

### Reembolsar
- Pestaña «Reembolsos y anticipos» › «Por reembolsar»: lo aprobado de cada persona que no va contra un anticipo. «Pagar» lo marca como reembolsado.

### Anticipos
1. «Dar anticipo»: a quién, cuánto, para qué y las fechas del viaje.
2. Los gastos de esa persona en esas fechas se descuentan del anticipo («contra anticipo»).
3. En la lista ves el anticipo, lo gastado y el saldo: «Regresa $…» (le sobró) o «Se le debe $…» (gastó más).
4. «Cerrar viaje» lo da por comprobado: sus gastos aprobados quedan reembolsados.

### Reportes
- Pestaña «Reportes» (con las fechas de arriba): total gastado, por persona (y lo que vendió cada vendedor en el periodo: oportunidades ganadas y, con Venta en ruta, sus pedidos), por tipo de gasto y por camión o equipo.
- Al registrar un gasto puedes elegir el «Camión o vehículo» (los equipos de tu empresa); al elegir un chofer se pone su camión habitual de Catálogos › Ventas › Rutas y flotilla ([[route_fleet]]).

## Preguntas frecuentes
- ¿Necesito factura? No: basta el ticket; la factura es opcional.
- ¿Por qué no veo «Control de viáticos»? Prende el módulo «Venta en ruta y reparto» en Ajustes › Tu empresa › Módulos.
- ¿Por qué no aparece un chofer en «A nombre de»? Debe ser contacto de una organización de uso interno, y solo el capturista lo ve.
