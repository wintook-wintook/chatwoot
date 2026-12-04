---
key: horas_cobrables
title: Horas cobrables (Horas por cobrar)
areas: [sales, service, agenda]
keywords: [horas cobrables, horas por cobrar, cobrar horas, consultoria por hora, tarifa, tarifa por hora, tarifa del cliente, hora de soporte, hora de consultoria, cobrable, interno, entra en la poliza, poliza, cotizar horas, cotizacion de horas, prefactura, horas del mes, horas estimadas, horas reales, presupuesto de horas, proyecto pasado de horas, aviso 80, tiempo dedicado cobrable]
pages: [billable_hours, organizations, task_reports, case]
sources: [app/services/billable_hours.rb, app/services/billable_hours/*.rb, app/controllers/api/v1/accounts/billable_hours_controller.rb, app/javascript/dashboard/views/billableHours/BillableHours.vue, app/javascript/dashboard/views/gestorTickets/tasks/BillingChoice.vue, app/jobs/billable_hours/projects_job.rb, app/javascript/dashboard/views/gestorTickets/tasks/ActivityReportModal.vue, app/javascript/dashboard/i18n/locale/es/billableHours.json]
reviewed: 2026-12-03
---
## Para qué sirve
- Saber qué tiempo dedicado se le cobra a cada cliente, con su tarifa, y convertirlo en cotización.
- Ver en los proyectos las horas reales contra las estimadas y el presupuesto, con aviso antes de pasarse.
- Viene para todas las cuentas, pero solo aparece donde hay qué cobrar: cuando el cliente tiene tarifa por hora (en su organización), la cuenta eligió un producto de tarifa o el cliente tiene una póliza con horas incluidas.
- Mientras tanto no estorba: al reportar tiempo no se pregunta cómo se cobra y «Horas por cobrar» no sale en el menú. Ponle tarifa por hora a un cliente (Clientes › Organizaciones › editar) y aparece.

## Dónde está
- Ventas › «Horas por cobrar» ([[billable_hours]]).
- Al reportar tiempo (reporte de cierre, «Reportar actividad», «Reportar avance») sale «¿Cómo se cobra este tiempo?».
- En el reporte de servicio de una orden de trabajo, cada tiempo tiene su lista para cambiarlo.
- La tarifa propia de un cliente: en su organización ([[organizations]]) › Editar › pestaña «Administración» › «Tarifa por hora».

## Cómo se hace
### Marcar cómo se cobra un tiempo
1. Al poner el tiempo dedicado, en «¿Cómo se cobra este tiempo?» elige «Entra en la póliza», «Cobrable» o «Interno». Solo sale si a ese cliente se le cobra por hora (tiene tarifa, la cuenta eligió producto de tarifa o tiene póliza con horas); en «Reportar actividad» aparece al elegir el cliente.
2. Si no eliges: entra en la póliza si el cliente tiene un contrato con horas incluidas; si no, es cobrable; sin cliente, interno.
3. Para cambiarlo en una orden de trabajo: reporte de servicio › tiempo › la lista de al lado.

### Cobrar las horas del mes
1. Entra a Ventas › Horas por cobrar y elige el mes.
2. Arriba ves las «Horas cobrables» y lo «Por cobrar» del mes. Cada cliente sale con sus horas, su tarifa («(del cliente)» si es la suya) y el monto. Pulsa su nombre para ver el desglose por caso y las «Actividades sin caso».
3. Pulsa «Crear cotización»: se abre una cotización borrador con la partida de horas y el desglose en notas. Revísala y mándala.

### Poner la tarifa
1. La «Tarifa por omisión» es el precio de un producto del Catálogo (por ejemplo «Hora de soporte»). El Administrador la elige arriba en Horas por cobrar y pulsa «Guardar». «Sin producto (tarifa 0)» la deja sin tarifa.
2. Si un cliente tiene otra tarifa, ponla en su organización › «Tarifa por hora». Vacía usa la de la cuenta.

### Horas de un proyecto
1. En el proyecto, «Horas reales / presupuesto» suma todo el tiempo del proyecto y de sus casos, y «Horas estimadas» lo estimado de sus casos.
2. Al llegar al 80 % y al 100 % del presupuesto de horas le llega una tarea al responsable del proyecto (una sola vez por presupuesto; si lo cambias, vuelve a avisar).

## Reglas y límites
- Lo «Entra en la póliza» lo descuenta el saldo del contrato (ver [[contratos]]); lo «Cobrable» y lo «Interno» no.
- La cotización se arma con un contacto: el de la fila o el primero de la organización.
- Solo ven Horas por cobrar quienes ven Ventas completo (sin «solo lo suyo») y el Administrador; la tarifa de la cuenta solo la cambia el Administrador.

## Dudas frecuentes
- ¿Por qué un cliente no sale en Horas por cobrar? No tiene tarifa por hora, su tiempo está como póliza o interno, o es de otro mes.
- ¿Por qué no me pregunta si las horas son cobrables? Ese cliente no tiene tarifa por hora ni póliza con horas.
- ¿Puedo cobrar horas pasadas? Sí: cambia su cobro a «Cobrable» y elige ese mes.
