---
key: obligaciones
title: Obligaciones de los clientes y documentos que mandan
areas: [service]
keywords: [obligaciones, calendario de obligaciones, declaraciones, declaracion mensual, isr, iva, diot, imss, infonavit, impuesto sobre nomina, contabilidad electronica, declaracion anual, contador, contadores, despacho contable, que vence esta semana, que me falta presentar, marcar hecha, no aplica, vencida, documentos del cliente, estados de cuenta, facturas, pedir documentos, documentos del mes, que documentos faltan, tipos de obligacion]
pages: [obligations_board, obligation_types, organizations]
sources: [app/javascript/dashboard/views/obligations/*.vue, app/javascript/dashboard/views/clientDeadlines/*.vue, app/services/client_deadlines/*.rb, app/controllers/api/v1/accounts/client_deadlines_controller.rb, app/jobs/client_deadlines/daily_job.rb, app/services/obligations/*.rb, app/services/document_requests/*.rb, app/controllers/api/v1/accounts/obligations_controller.rb, app/controllers/api/v1/accounts/document_requests_controller.rb, app/jobs/obligations/daily_job.rb]
reviewed: 2026-12-03
---
## Para qué sirve
- Llevar el calendario de lo que presentas por cada cliente (declaraciones, DIOT, IMSS…) y ver de un vistazo qué está hecho, qué falta y qué ya venció.
- Pedirle al cliente cada mes los documentos que te manda (estados de cuenta, facturas, nómina) en su portal, con recordatorios.
- Pensado para despachos contables y de servicios profesionales. Viene con el módulo «Despacho contable» (Ajustes › Tu empresa › Módulos): obligaciones, pagos del cliente y vencimientos, y pedir documentos al cliente.
- Junto con cada obligación, lo que el cliente tiene que pagar (su línea de captura) en la pestaña «Pagos del cliente» ([[pagos_clientes]]).
- Y lo que se le vence (e.firma, sello digital CSD, poder notarial, licencias) en la pestaña «Vencimientos», con avisos antes de que venza.

## Dónde está
- Clientes › «Obligaciones» ([[obligations_board]]): pestañas «Obligaciones» (el tablero del mes), «Documentos del mes», «Pagos del cliente» y «Vencimientos».
- En la ficha de cada organización, pestaña «Obligaciones», con sus partes «Obligaciones y documentos», «Pagos del cliente» y «Vencimientos».
- Catálogos › Casos y servicio › «Tipos de obligación» ([[obligation_types]]): qué obligaciones atiendes y cuándo vencen.

## Cómo se hace
### Dar de alta tus obligaciones
1. Entra a Catálogos › Casos y servicio › Tipos de obligación.
2. En «Las comunes en México» palomea las que atiendes y pulsa «Agregar las elegidas» (o «Agregar todas»).
3. Revisa el día de cada una con el lápiz; por ejemplo, el impuesto sobre nómina cambia por estado.
4. Para una propia: «Nueva obligación», con cada cuánto vence (cada mes, cada 2 meses, cada 3 meses o cada año) y el día.

### Asignarlas a tus clientes
- En bloque: Clientes › Obligaciones › «Asignar a clientes»: elige obligaciones, clientes y responsable.
- Uno por uno: en la ficha de la organización, pestaña «Obligaciones» › «Obligaciones y documentos», «Agregar obligación…» y su responsable.
- Si no eliges responsable, la atiende el responsable de la organización.

### Trabajar el mes
1. Clientes › Obligaciones, pestaña «Obligaciones», muestra cada cliente con sus obligaciones del mes: Pendiente (amarillo), Vencida (rojo), Hecha (verde) y No aplica (gris).
2. Un clic en la celda la marca «Hecha» (otro clic la regresa a pendiente). Con «⋯» la dejas en «No aplica este mes».
3. Filtra por responsable arriba; cambia de mes con el selector.
4. Tres días antes de que venza algo pendiente, a su responsable le llega una tarea «Presentar …». Al marcar la obligación como hecha, esa tarea se cierra sola.

### Pedir documentos al cliente
1. En la ficha de la organización, pestaña «Obligaciones» › «Obligaciones y documentos», en «Documentos que nos manda» pulsa «Agregar documento»: nombre, qué debe mandar, cada mes o una sola vez, a más tardar qué día y a qué contacto se le pide.
2. Cada mes Kontrolya abre un caso «Documentos de <mes>» con una tarea del cliente por documento; el cliente lo sube en su portal y le llegan los recordatorios de siempre.
3. En Clientes › Obligaciones › «Documentos del mes» ves qué mandó cada cliente y qué falta. «Pedir los del mes ahora» los pide sin esperar al proceso diario.

### Vencimientos: e.firma, CSD y lo demás
1. En la ficha de la organización, pestaña «Obligaciones › Vencimientos», pulsa «Agregar vencimiento».
2. Sube su certificado (.cer): se llenan solos la fecha en que vence, el RFC, el número de certificado y si es e.firma o sello digital (CSD). Solo el .cer: nunca subas el .key ni la contraseña (con eso se puede firmar a nombre del cliente).
3. Sin .cer (un poder notarial, una licencia): elige «Otro», ponle nombre y la fecha en que vence.
4. «Responsable»: a quién le llegan los avisos; vacío, al responsable de la organización.
5. Avisos: al responsable, una tarea 60, 30 y 7 días antes y el día; al cliente, por su conversación con la liga de su portal, 30 y 7 días antes y el día. En su portal lo ve en «Tus vencimientos».
6. Cuando lo renueve, «Renovar» y sube el .cer nuevo: la fecha se actualiza y los avisos vuelven a empezar.
7. Clientes › Obligaciones › «Vencimientos»: los de todos los clientes, lo que vence primero arriba («Por vencer (60 días) y vencidos» o «Todos»); pulsa el cliente para abrir su ficha.

## Reglas y límites
- Las fechas de las obligaciones comunes son las generales; revísalas con tu despacho.
- Quien solo ve lo suyo, solo ve y marca las obligaciones que tiene a su cargo.
- Los tipos de obligación solo los cambia el Administrador.
- El aviso al cliente sale por su conversación si la ventana de WhatsApp está abierta; si no, mándale la liga de su portal.

## Preguntas frecuentes
- ¿Puedo preguntarle a Dali? Sí: «¿qué obligaciones vencen esta semana?» o «¿qué me falta presentar?».
- ¿Por qué no veo Obligaciones en el menú? Prende el módulo «Despacho contable» en Ajustes › Tu empresa › Módulos.
- ¿Y los pagos del cliente? Van siempre con las obligaciones: son la pestaña «Pagos del cliente».
