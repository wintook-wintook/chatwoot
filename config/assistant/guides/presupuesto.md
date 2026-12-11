---
key: presupuesto
title: Presupuesto de ventas
areas: [sales]
keywords: [presupuesto, mi presupuesto, mis metas, mi meta, presupuesto de ventas, meta, metas, cuota, avance, logrado, diferencia, por vendedor, por cliente, vendedor y cliente, capturar metas, copiar ano anterior, ajuste, ajuste en porcentaje, quitar cliente, otros clientes, sin vendedor, sin repartir, sin iva, vendido, como voy, meta del mes]
pages: [budget, my_budget, opportunities, quotes]
sources:
  - app/javascript/dashboard/views/gestorTickets/salesBudgets/*.vue
  - app/javascript/dashboard/views/gestorTickets/salesBudgets/budgetHelpers.js
  - app/controllers/api/v1/accounts/sales_budgets_controller.rb
  - app/javascript/dashboard/helper/accessHelper.js
reviewed: 2026-12-09
---
## Para qué sirve
El presupuesto de ventas son las metas de venta de cada vendedor (y, si quieres, de cada cliente), mes por mes. Sirve para comparar lo que se lleva vendido contra lo que se esperaba.

## Dónde está
- Administrador y Supervisor: Ventas › Presupuesto ([[budget]]; la pantalla se llama «Presupuesto de ventas»); ven el de todos y capturan.
- Vendedor, Distribuidor, Técnico y Consulta: Inicio › Mi presupuesto ([[my_budget]]); ven solo sus metas y su avance, sin capturar.
- Tiene tres pestañas: Avance, Por vendedor y Por vendedor y cliente. Quien no captura metas solo ve Avance.
- Arriba eliges la «Moneda» y, en las pestañas de captura, el «Año» (el pasado, el actual o el siguiente).

## Cómo se hace
### Ver el avance
1. Entra a Ventas › Presupuesto (o Inicio › Mi presupuesto), pestaña Avance.
2. Elige el rango: Este mes, Trimestre o Año, o fechas en Desde y Hasta.
3. Arriba ves Presupuesto, Logrado, Avance y Diferencia; luego «Por mes» (pasa el mouse por una barra para ver su detalle) y la tabla con Vendedor, Presupuesto, Logrado, Avance y Diferencia. Lo ganado sin responsable sale como «Sin vendedor».
4. Pulsa un vendedor para ver sus clientes con meta y «Otros clientes (sin meta)».
5. Si no hay nada, sale «No hay presupuesto ni ventas ganadas en este periodo.».

### Capturar la meta de cada vendedor
1. Ve a la pestaña Por vendedor y elige el año.
2. Escribe la meta de cada vendedor en la celda de cada mes (sin IVA). Vacío o 0 la borra.
3. Pulsa «Guardar» (solo se activa si cambiaste algo; manda solo lo cambiado). Abajo ves el Total de cada mes y del año.
4. Para no empezar de cero: pon el «Ajuste en %» y pulsa el botón «Copiar» con el año anterior (por ejemplo «Copiar 2025»). Trae las metas de ese año con el ajuste y no pisa lo ya capturado.

### Capturar metas por cliente
1. Ve a la pestaña Por vendedor y cliente y elige el vendedor en «Elige un vendedor».
2. Elige la «Organización (opcional)» o el Contacto y pulsa «Agregar cliente».
3. Escribe la meta de cada mes y pulsa «Guardar».
4. Abajo compara «Meta global del vendedor» contra «Suma de clientes». «Sin repartir» es la meta global menos lo asignado a clientes; sale en ámbar si los clientes suman más que la meta.
5. Para quitar un cliente usa «Quitar cliente» y confirma: se borran todas sus metas de ese año.
6. Esta pestaña no tiene «Copiar»: las metas por cliente se capturan a mano.

## Dudas frecuentes
- ¿Cómo se calcula lo logrado? Son las ventas ganadas sin IVA, contadas una vez por trato: una oportunidad ganada cuenta con su cotización aceptada (subtotal menos descuento) si la tiene; si no, con su monto. Las cotizaciones ganadas sin oportunidad cuentan solas.
- ¿Con qué fecha cuenta? La oportunidad, el día en que se ganó; la cotización suelta, el día en que se decidió. El vendedor y el cliente son los de la oportunidad (o los de la cotización suelta).
- ¿Por qué no me suma una venta? Revisa que esté marcada como Ganada y que la moneda elegida arriba sea la de esa venta: las monedas nunca se suman entre sí.
- ¿Cuál cotización cuenta si había varias? La que se eligió en «¿Cuál cotización aceptó el cliente?» al ganar la oportunidad.
- No veo Ventas › Presupuesto: tu rol solo ve lo suyo; tus metas y tu avance están en Inicio › Mi presupuesto. Si no tienes metas ni ventas ganadas en el periodo, sale vacío.
- Dali contesta «¿cómo vamos contra la meta?» o «¿quién va atrás de su meta?» con estas mismas cifras.

## Quién puede
- Ver el avance: todos los usuarios. El Administrador y quien tiene Ventas en «Todo» o «Ver» (como el Supervisor) ven el de todos en Ventas › Presupuesto ([[budget]]); los demás (Vendedor, Distribuidor, Técnico, Consulta) ven solo sus metas y su avance en Inicio › Mi presupuesto ([[my_budget]]).
- Capturar metas (pestañas Por vendedor y Por vendedor y cliente): solo el Administrador y quien tiene Ventas en «Todo», como el Supervisor. Con Ventas en «Ver» se ve todo, pero sin capturar.
