---
key: pagos_clientes
title: Pagos del cliente con comprobante
areas: [service]
keywords: [pagos del cliente, pago de impuestos, linea de captura, comprobante, ya pague, subir comprobante, confirmar pago, regresar comprobante, pago vencido, fecha limite, recordatorio de pago, pagos de clientes, por revisar, contador, despacho, cuotas, derechos]
pages: [client_payments, organizations]
sources: [app/javascript/dashboard/views/clientPayments/*.vue, app/models/client_payment.rb, app/services/client_payments/*.rb, app/controllers/api/v1/accounts/client_payments_controller.rb, app/jobs/client_payments/daily_job.rb, app/views/public/client_portals/show.html.erb, app/javascript/dashboard/views/organizations/OrganizationDetail.vue, app/javascript/dashboard/i18n/locale/es/clientPayments.json]
reviewed: 2026-12-09
---
## Para qué sirve
- Avisarle al cliente qué tiene que pagar (sus impuestos, cuotas, derechos) con su fecha límite y lo que necesita para pagarlo (línea de captura o un archivo).
- Que el cliente lo pague y te suba su comprobante desde su portal, y tú lo confirmes o se lo regreses.
- Va siempre junto con las obligaciones: viene con el módulo «Despacho contable» (Ajustes › Tu empresa › Módulos, ver [[obligaciones]]).
- No es tu cobranza: es lo que el cliente le paga a un tercero (SAT, IMSS, municipio). Lo que te pagan a ti va en [[cobranza]].

## Dónde está
- En la página de la organización (Clientes › Organizaciones, [[organizations]]), pestaña «Obligaciones» › «Pagos del cliente»: registrar y ver los suyos (los confirmados y cancelados se ven con «Ver confirmados y cancelados»).
- Clientes › Obligaciones › pestaña «Pagos del cliente» ([[client_payments]]): los de todos, por «Por revisar», «Vencidos», «Pendientes» y «Confirmados».
- El cliente los ve en su portal (/cliente/…), en «Tus pagos».

## Cómo se hace
### Registrar un pago
1. Abre la página de la organización, pestaña «Obligaciones» › «Pagos del cliente», y pulsa «Nuevo pago».
2. Escribe el «Concepto» (p. ej. Pago de impuestos de noviembre), el «Monto (opcional)» y la «Fecha límite» (concepto y fecha son obligatorios).
3. En «Indicaciones para el cliente» pon la línea de captura o cómo pagar; si tienes el formato, súbelo en «Archivo para el cliente (opcional)».
4. En «¿A quién se le pide?» elige un contacto o «A la organización (su primer contacto)», el «Responsable» («Yo» o alguien más) y pulsa «Guardar»: ya lo ve en su portal.

### Confirmar o regresar el comprobante
1. Cuando el cliente pulsa «Ya pagué» con su comprobante, el pago queda «Por revisar» y al responsable le llega una tarea.
2. En Clientes › Obligaciones › «Pagos del cliente» › «Por revisar» (o en la página de la organización) abre «Su comprobante».
3. Pulsa «Confirmar pago» o «Regresar comprobante» con el motivo (se le muestra en su portal y vuelve a pendiente).

## Reglas y límites
- Al cliente se le recuerda por su conversación 3 días antes y el día de la fecha límite, con la liga de su portal (en WhatsApp solo si la ventana de 24 h está abierta).
- «Vencido» es un pago pendiente con la fecha límite pasada.
- «Cancelar» lo deja fuera sin borrarlo; «Quitar» lo borra.

## Preguntas frecuentes
- ¿El cliente necesita usuario? No: entra con la liga de su portal.
- ¿Puedo pedirlo a un contacto sin organización? Sí por la API; en la pantalla se registran desde la página de la organización.
- No veo «Pagos del cliente»: prende el módulo «Despacho contable» en Ajustes › Tu empresa › Módulos ([[business_modules]], Administrador).
