---
key: agenda_citas
title: Tipos de cita y Agenda avanzada (reservas)
areas: [agenda, settings]
keywords: [tipo de cita, tipos de cita, citas, agendar, agenda, reservas, reservar, pagina de reservas, liga de reservas, qr de reservas, quien atiende, por turnos, elegir con quien, duracion de la cita, horario del equipo, horario por persona, vacaciones, dias festivos, cabina, sillon, consultorio, recursos, tiempo entre citas, anticipacion, tope de citas, confirmar cita, falta, no llego, lista de espera, anticipo, deposito, ocupacion, agenda avanzada, traer las citas de mis agentes]
pages: [appointment_types, ready_agents]
sources: [app/models/appointment_type*.rb, app/models/booking_*.rb, app/services/booking/*.rb, app/controllers/api/v1/accounts/appointment_types_controller.rb, app/controllers/public/bookings_controller.rb, app/javascript/dashboard/views/appointmentTypes/*.vue, app/javascript/dashboard/views/readyAgents/AppointmentTypePicker.vue, app/javascript/dashboard/i18n/locale/es/appointmentTypes.json]
reviewed: 2026-12-09
---
## Para qué sirve
Configurar **una sola vez** cómo se agenda cada cita de tu empresa (consulta, limpieza facial, visita de valuación, demo…): cuánto dura, si es en tu sucursal, por llamada, videollamada o a domicilio, quién atiende y cómo se reparte. Tus agentes de IA, Dali y la Agenda usan las mismas reglas. Con el módulo **«Agenda avanzada»** además: horario de cada persona con vacaciones, quién hace qué servicio, reglas, cabinas o consultorios, página pública de reservas, confirmación, faltas, lista de espera, anticipo y reportes.

## Dónde está
Catálogos › Ventas › «Tipos de cita» ([[appointment_types]]). Lo cambia el Administrador o quien tiene la Agenda en «Todo».

## Cómo se hace
1. «Nuevo tipo de cita»: nombre, duración (fija o según los servicios que elija el cliente), modalidad, lugar o liga, color y los servicios del catálogo que entran: en «Servicios del catálogo» escribe parte del nombre, elige el servicio de la lista y queda agregado (con su duración; la ✕ lo quita). Solo salen servicios, no productos. En la página de reservas, si el tipo tiene más de 8 servicios, el cliente tiene un buscador.
2. «Quién atiende»: marca a las personas. «Si hay varias personas»: el primero que esté libre, por turnos (al que lleva menos citas) o siempre la misma. «El cliente puede elegir con quién»: si lo marcas, el agente y la página de reservas le dejan escoger.
3. La pantalla va en bloques: «La cita» (descripción, modalidad, lugar o liga, color; «Activo» arriba junto al nombre), «Duración y servicios», «Quién atiende», «Cuándo se puede reservar», «Antes y después de la cita» (confirmar un día antes, si falta ofrecerle otra fecha, recordatorio y política), «Anticipo» y «Página de reservas». Los que dicen «Agenda avanzada» son del módulo. Cada regla de «Cuándo se puede reservar» trae una línea que explica qué hace.
4. Guarda y usa «Probar horarios» para ver los horarios libres con esas reglas.
5. Los horarios salen del Google Calendar de cada persona si lo tiene conectado; si no, de su horario (Agenda avanzada) o de lunes a viernes de 9 a 18, sin empalmar con sus citas de Kontrolya.

También te los arma Dali · Constructor (Inicio › Construye tu Kontrolya con Dali): dile qué citas das, cuánto duran, quién las atiende y si quieres que reserven solos; al presionar «Construir» quedan creados ([[constructor_crm]]).

### En tus agentes
En el agente ([[ready_agents]]), en la parte de citas, elige «Agenda con un tipo de cita» (en Atención a prospectos, en la parte de citas; en Atención a clientes, en «Qué atiende» hay uno solo para todo el agente: demo o visita, citas de servicio, visita técnica y entrada al taller). Debajo, «Cómo le ofrece la cita»: «Le da horarios en el chat» (como siempre), «Le manda la liga de reservas» (el cliente elige día y hora en la página) o «Ambas» (horarios y la liga, por si prefiere ver el calendario). La liga solo se puede elegir si el tipo de cita es público y está guardado; si no, el agente da horarios. Si el cliente ya reservó por la liga, el agente lo sabe y se lo confirma en vez de ofrecerle más. Un solo dueño de los avisos al cliente: si el agente agenda con un tipo de cita y tienes Agenda avanzada, la confirmación y el «si falta, otra fecha» los manda el tipo (bloque «Antes y después de la cita») y el agente no manda los suyos, para que no le lleguen dos; en el agente sale «Los avisos al cliente… los define el tipo de cita elegido». Con un tipo, quién atiende, la duración, la modalidad y las reglas salen del tipo: en el agente solo quedan el tipo y «Cómo le ofrece la cita» (ya no salen las personas, los minutos, el lugar ni «Citas de servicio»); sin tipo, el agente agenda como siempre. Con «Le manda la liga de reservas», que el cliente reserve por la liga cuenta como objetivo logrado del agente. «Traer las citas de mis agentes» (arriba de Tipos de cita) crea un tipo por cada agente que agenda, con lo que ya tenía, y se lo asigna.

### Con Dali
Pídele «agéndale a Mario una limpieza facial»: busca los horarios de ese tipo y te deja la tarjeta para confirmar.

## Agenda avanzada (módulo)
- **Horarios del equipo:** los tramos de cada día por persona y sus vacaciones o días especiales.
- **En cada tipo:** cuántos minutos libres antes y después, anticipación mínima, hasta cuántos días adelante, tope de citas por persona al día, cada cuántos minutos salen los horarios, pedir que confirme un día antes y, si falta, ofrecerle otra fecha.
- **Quién hace qué:** en «Quién atiende», los servicios que hace cada persona y su peso en el reparto.
- **Cabinas y recursos:** cabinas, sillones o consultorios; si el tipo los necesita, dos citas no se empalman en el mismo.
- **Anticipo:** monto fijo o porcentaje, liga de pago e instrucciones; la cita queda con «anticipo pendiente» y, si pones horas, se cancela sola si no se paga.
- **Página de reservas:** marca «Sale en la página pública de reservas», pulsa «Guardar» (la liga y el QR aparecen ya guardado; antes dice «Pulsa «Guardar» para que la liga y el QR funcionen») y comparte su liga o su QR. Para que haya horarios, el tipo necesita a alguien que atienda con su horario en «Horarios del equipo». Si la liga ya no sirve (desmarcado o inactivo), la página dice «Esta página de reservas no está disponible por ahora». La página es como Calendly: a la izquierda la cita (duración, modalidad, con quién; y si aplica, servicios y «¿Con quién?»), al centro el calendario del mes (los días con lugar salen resaltados y se pueden elegir; las flechas cambian de mes hasta «Hasta cuántos días adelante») y a la derecha las horas libres del día elegido. Al pulsar una hora deja su nombre y teléfono en «Tus datos» y «Confirmar cita». De quien tiene Google Calendar se toma su horario menos lo ocupado en Google. Si no hay lugar, puede anotarse en la **lista de espera**: cuando alguien cancela, se le avisa.
- **Reportes:** citas, faltas, canceladas, anticipos pendientes; por persona (citas, horas y ocupación contra su horario), por tipo y de dónde salieron (agente, página, Dali, Agenda).
- Con el módulo Encuestas puedes mandar una encuesta «Cuando una cita de un tipo se marca como hecha» ([[encuestas]]).
