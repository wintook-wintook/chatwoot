# Plan — Agenda de citas (base + módulo «Agenda avanzada»)

**Origen:** `Plan-Motores-Agenda-Cotizador.md` (2026-11-27): cada agente (prospectos, clientes, campañas) configura sus
citas por su lado. **2026-12-07** el usuario pidió partirlo en **base** (para todos) y **módulo** (lo más potente, se
vende aparte) y hacerlo «todo hasta el módulo sin parar». El cotizador queda en su plan.

**Decisiones del usuario (2026-12-07):**
1. Base / módulo como se propuso.
2. **Anticipo al reservar: en el módulo.**
3. **Elegir con quién:** configurable en cada tipo de cita (que el cliente elija, o lo asigna el tipo).
4. El cotizador va en otro plan (ya existe).

## Base (todas las cuentas)
1. **Tipos de cita** (Agenda › Tipos de cita): nombre, duración (fija o según los servicios), modalidad (en sucursal,
   llamada, videollamada, a domicilio), lugar, quién atiende, cómo se reparte (cualquiera / por turnos / el cliente
   elige), recordatorio y política.
2. **Un solo motor** (`Booking::Engine`): horarios libres y agendar, para los agentes, Dali y la Agenda; con Google
   como hoy (`AvailabilitySlotService`).
3. **En cada agente:** «Agenda citas» con un tipo de cita (en vez de sus campos propios). Sin tipo, el agente sigue
   como hoy.
4. **Traer lo de hoy:** botón que crea los tipos desde la configuración de cada agente y se los asigna.

## Módulo «Agenda avanzada» (`booking_pro`)
1. Horario por persona con vacaciones y días festivos.
2. Quién hace qué servicio.
3. Reglas: tiempo entre citas, anticipación mínima, hasta cuántos días adelante, tope por día, paso de los horarios.
4. Recursos (cabina, sillón, consultorio, vehículo) que no se empalman.
5. Página pública de reservas (liga y QR).
6. Confirmación un día antes, faltas con «te ofrezco otra fecha» y lista de espera.
7. Anticipo: monto o porcentaje, liga de pago e instrucciones; la cita queda «anticipo pendiente» hasta que se marca
   pagado (y se puede cancelar sola si no paga en N horas).
8. Reportes: ocupación por persona y por servicio, citas por agente, faltas.
9. Encuesta después de la cita (módulo Encuestas).

## Hecho (2026-12-07, rama `7dic`)
- **Datos** (migración `20261211110000`): `appointment_types`, `appointment_type_hosts`, `booking_schedules`,
  `booking_resources`, `booking_waitlist_entries`; `case_meetings` + tipo, origen, recurso, anticipo, confirmación y
  falta. Módulo `booking_pro` (C-AGENDA-PRO), apagado en las cuentas que guardan sus módulos.
- **Motor** `Booking::Engine` (horarios y agendar) + `Booking::Rules` (reglas). Con Google, sus horarios
  (`AvailabilitySlotService`); sin Google, el horario de la persona o L–V 9–18 menos sus citas de Kontrolya.
- **Agentes:** `motor2['booking']['appointment_type_id']` («Agenda con un tipo de cita» en Atención a prospectos y
  Vendedor de campaña). `Motor2::Config#skill('appointments')` toma quién atiende, minutos, modalidad, lugar y «elegir con
  quién» del tipo (`Booking::AgentSettings`); las reglas filtran los horarios de Google (`Booking::SlotFilter`); la cita
  lleva su tipo, origen y anticipo. **Sin tipo, el agente queda exactamente igual.**
- **Traer lo de hoy:** `Booking::Import` («Traer las citas de mis agentes»).
- **Dali:** `booking_slots` y `propose_booking` (tarjeta «Agendar la cita»).
- **Pantalla:** Catálogos › Tipos de cita, con pestañas Horarios del equipo, Cabinas y recursos y Reportes (módulo),
  editor con reglas, anticipo, página de reservas (liga y QR) y «Probar horarios».
- **Módulo:** página pública `/reservar/:token` con lista de espera; confirmación (`Booking::ConfirmJob`), anticipo que
  se cancela solo (`Booking::DepositHoldJob`), falta → otra fecha y cancelación → lista de espera (`Booking::StatusJob`);
  reportes (`Booking::Report`) con «Por marcar» (pagó el anticipo / confirmó); encuesta «cuando la cita se marca como hecha» (Encuestas).

## Pendiente
- Selector de tipo de cita en «Atención a clientes» (tiene varias clases de cita por área: hoy se asigna con «Traer las
  citas de mis agentes»).
- Marcar «anticipo pagado» y «confirmó» desde la cita en la Agenda (hoy: Tipos de cita › Reportes › «Por marcar»).
- Cobro en línea del anticipo (pasarela de pago).
- Agendar con tipo desde el formulario de la Agenda (hoy: Dali, agentes, página pública y la API `book`).
