# Plan — Organizador de sectores

> Estado (2026-11-29, rama 29nov, sin commit): ✅ **Fase 0, Fase 1 (S1) y Fase 2 (S2) hechas.** Falta: Fase G
> (giros y recetas) y los pendientes de §7.
>
> 2026-11-29. Cómo Kontrolya atiende muchos giros en la misma plataforma, de manera ordenada y con una
> experiencia personalizada. Registro vivo de las capacidades: [[Capacidades-y-Giros]].

## 1. Lo acordado

### 1.1 Cuatro capas (la de arriba manda sobre la de abajo)

| Capa | Qué pone | Quién la arma |
|---|---|---|
| 4. Tu empresa | Lo que la empresa cambió: opcionales prendidas o apagadas, palabras, sus tipos | La empresa (Ajustes › Tu empresa) |
| 3. Giro | Vocabulario, receta, qué opcionales vienen prendidas, ejemplos del agente, Inicio | Kontrolya (después, ver §4 fase G) |
| 2. Sector | Capacidades recomendadas: **base** (siempre) u **opcional** | Kontrolya |
| 1. General | Núcleo: conversaciones, contactos, casos estándar, tareas, agenda, Dali… | Código |

- **Las capacidades nacen en el código** y pertenecen a Kontrolya. Cada una se clasifica **una sola vez**: en qué
  sectores es base u opcional.
- **El sector recomienda, no amarra.** Lo que no trae su sector se puede prender desde el catálogo (empresas
  mezcla: TI que vende equipo, inmobiliaria que da mantenimiento). Solo se avisa qué otras capacidades necesita.
- **El giro solo personaliza.** No agrega capacidades: palabras, receta y qué viene prendido.
- **El código pregunta «¿tiene la capacidad X?»**, nunca «¿qué sector o giro es?».
- **Prender suma, apagar oculta.** Nunca se borra nada al apagar una capacidad o al cambiar de sector o giro.

### 1.2 Nombres

- **Sector** (grupo grande) y **giro** (lo específico). No «industria»: en México suena a fábrica.
- Al usuario se le pregunta «¿A qué se dedica tu empresa?», con los giros agrupados por sector.
- En la cuenta siempre «Giro de tu empresa»: las organizaciones ya tienen su campo «Giro» (el de sus clientes).
- En el código: `sector`, `business_line`, `capability`. Nunca `industry`, que es el de las organizaciones.

### 1.3 Los sectores

| # | Sector | Giros | Eje | Estado |
|---|---|---|---|---|
| S0 | General | Genérico | Solo el núcleo | **Activo** (todas las cuentas hoy) |
| S1 | Servicio técnico | Empresa de TI, Taller (cualquier equipo), Servicio en campo | Equipos del cliente, órdenes, pólizas, visitas | **Se hace completo ahora** |
| S2 | Servicios profesionales | Contadores, Despacho legal, Consultoría | Trámites recurrentes, horas, documentos del cliente | **Sigue después de S1** |
| S3 | Comercialización | Distribuidoras, Mayoristas, fabricantes que venden a empresas | Catálogo, cotizar, pedido, cobranza | **Se da por hecho** con lo que hay |
| S4 | Venta de unidades | Inmobiliaria, Autos seminuevos, Lotes | Inventario de piezas únicas | Congelado hasta tener cliente |
| S5 | Seguros y finanzas | Brokers de seguros, Créditos | Pólizas con vencimiento, siniestros | Congelado hasta tener cliente |
| S6 | Servicios con cita | Estética, Spa, Consultorio, Gimnasio | Agenda, paquetes, recordatorios | **Se da por hecho** con lo que hay |
| S7 | Proyectos y obra | Remodelación, Construcción, Eventos | Proyecto con fases y cobro por hitos | Congelado hasta tener cliente |
| S8 | Educación | Escuelas, Cursos, Academias | Inscripción, colegiaturas, grupos | Congelado hasta tener cliente |

- **La renta** (inmuebles, maquinaria, autos) queda fuera. Si llega, será su propio sector: «Renta y administración».
- **Tope de 8 a 10 sectores.** Un giro que no cabe casi siempre es un giro de un sector que ya existe. Solo es un
  sector nuevo si su eje de trabajo es distinto.
- **«Se da por hecho»:** el sector aparece con las capacidades que ya existen. Lo que le falta se agrega conforme
  lo pidan los clientes.
- **«Congelado»:** queda en el registro como diseño (para revisar contra él cada capacidad nueva), pero no aparece
  en Ajustes hasta que tenga un cliente.

### 1.4 Para quién es Kontrolya (filtro de giros)

Un giro nos conviene si cumple las cuatro:

1. Atiende a sus clientes por conversación (WhatsApp, teléfono, en persona) y con frecuencia.
2. La relación sigue después de vender: servicio, renovación, cobranza o seguimiento.
3. Es una pyme, de unas 3 a 100 personas.
4. Su día no depende de un sistema especializado que no somos: punto de venta, expediente clínico, ERP de
   producción.

| Giros que caben en los 8 | Sector |
|---|---|
| Proveedores de internet locales, alarmas, cámaras | S1 |
| Agencias de marketing y diseño | S2 |
| Fabricantes que venden a otras empresas | S3 |
| Agencias de viajes, hoteles chicos, gimnasios, clubes | S6 |
| Paquetería y fletes («¿cómo va mi pedido?») | S1 |
| Agencias de autos nuevos | S4 + S1 |

**No atendemos:** restaurantes y tiendas de mostrador (viven del punto de venta), hospitales y clínicas grandes
(expediente y NOM-024; un consultorio sí cabe en S6), manufactura de planta y gobierno.

## 2. Cómo se trabaja

1. **Primero los sectores, después los giros.** Se programan las capacidades del sector; el giro y su receta van
   encima y son casi pura configuración.
2. **Un sector se cierra completo antes de abrir otro.** Excepción: algo que pida un cliente de un sector que se
   da por hecho.
3. **Cada capacidad nueva lleva su ficha** en [[Capacidades-y-Giros]], en el mismo commit. La ficha dice: qué
   hace, nivel, sectores (base u opcional), de qué depende y candidatos.
4. **Las pruebas son por capacidad, no por giro.**
5. **Antes de programar una capacidad, se revisa contra los sectores candidatos,** incluidos los congelados.

## 3. Qué tanto cubrimos por sector

El núcleo (S0 General) ya lo tienen todos. Son estas capacidades:

- conversaciones y contactos;
- organizaciones y embudo;
- casos con tipos y etapas;
- oportunidades y presupuesto de ventas;
- tareas, Mi día, agenda con Google y tareas que se repiten;
- roles y permisos;
- Dali;
- agentes listos y campañas;
- plantillas y respuestas predefinidas;
- base de conocimiento;
- Academia;
- reportes.

Con eso, cada sector va así (las claves C-… están en [[Capacidades-y-Giros]]):

| Sector | Cubierto | Lo que ya hay | Lo que falta | Cuándo |
|---|---|---|---|---|
| **S1 Servicio técnico** | 🟢 ~80 % | Taller con tipos de equipo (C-EQUIPOS, C-RECEP, C-MEDIDOR, C-GARANT, C-PROMESA, C-REFAC), agente del taller (C-AG-TALLER), campo (C-CAMPO: órdenes, Agendar rutas, Mi ruta, reporte con firma), mantenimientos (C-MANT), contratos con fin y renovación (C-CONTR), portal `/servicio` (C-PORT), tiempo dedicado (C-TIEMPO), proyectos (C-PROY), cotizaciones (C-COT) | C-VENCE renovaciones · C-BOLSA lo incluido · C-HORAS-COBR horas cobrables · C-COMPRAS pedido al proveedor · C-ENCUESTA-CASO calificar al cerrar · C-HITOS cobro por hitos | **Fase 1 (ahora)** |
| **S2 Servicios profesionales** | 🟠 ~50 % | Tareas con el cliente y su portal (C-TCLI), tiempo dedicado, contratos (iguala), cobranza (C-COBR), proyectos | C-OBLIG obligaciones · C-DOCS-MES documentos del mes · C-PAGO-CLI pago con comprobante · C-RENTAB rentabilidad (C-BOLSA y C-HORAS-COBR salen de S1) | **Fase 2** |
| **S6 Servicios con cita** | 🟢 ~70 % | Citas con duración del catálogo (C-CITA), cotizar en el chat (C-COT-CHAT), catálogo, campañas, demo de la estética | C-RECORDAR-VUELTA «te toca tu siguiente cita» · C-PAQUETES paquetes de sesiones (reusa C-BOLSA) | Se da por hecho; a pedido |
| **S3 Comercialización** | 🟡 ~65 % | Catálogo con impuestos y unidades (C-CAT), cotizaciones con PDF (C-COT), oportunidades, presupuesto de ventas, cobranza, campañas | C-LISTA-PRECIOS lista por cliente · C-PEDIDO-REC pedido recurrente · C-COMISION comisiones · C-TIPO-CAMBIO tipo de cambio (C-COMPRAS sale de S1) | Se da por hecho; a pedido |
| S7 Proyectos y obra | 🟡 ~65 % | Proyectos con fases, cotizaciones, fecha promesa, garantía, campo | Horas estimadas contra reales y C-HITOS (ambas salen de S1) | Congelado |
| S5 Seguros y finanzas | 🟠 ~45 % | Contratos (pólizas), cobranza, casos (siniestros) | C-COT-COMP cotización comparativa · C-DOCS-MES · C-PAGO-CLI · C-COMISION (C-VENCE sale de S1) | Congelado |
| S8 Educación | 🔴 ~35 % | Eventos, campañas, cobranza, contratos (colegiaturas) | Inscripción y grupos (sin diseñar) | Congelado |
| S4 Venta de unidades | 🔴 ~25 % | Oportunidades, cotizaciones, visitas de campo | C-UNIDADES, C-FICHA-PUB, C-APARTADO, C-VISITA-UNI, C-CORRIDA, C-PERFIL, C-COMISION, C-PLAN-PAGOS | Congelado |

Al cerrar S1, S7 queda casi completo y S5 y S6 avanzan solos. Al cerrar S2, también avanzan S5 (documentos y pagos) y S4.

## 4. Fases

### Fase 0 — Prender y apagar capacidades (el mecanismo)

Lo primero, porque todo lo nuevo de S1 nace ya clasificado.

**0.1 Catálogo en el código**

- `config/capabilities.yml`: una entrada por capacidad con estos campos:
  - `key`, `name`, `about`;
  - `level` (núcleo o compartida);
  - `depends` (de qué otras depende);
  - `flag`: la bandera de `config/features.yml` que ya la prende, si existe (por ejemplo `case_work_order`, `case_project`,
    `case_commercial`).
- `config/sectors.yml`: S0–S8 con nombre, estado (activo, por hecho, congelado) y sus capacidades `base` u `opcional`.
- `Kontrolya::Capabilities` (o `Account#capability?(:key)`):
  - junta las capas: lo de la empresa, luego lo que recomienda el sector, luego el núcleo;
  - respeta las dependencias;
  - si la capacidad tiene bandera, la bandera manda, para no duplicar la verdad.
- Una prueba que revisa que el catálogo es válido: sectores con capacidades que existen, dependencias que existen
  y sin ciclos.

**0.2 Qué guarda la cuenta**

- `accounts.custom_attributes['kontrolya'] = { 'sector' => 'S1', 'capabilities' => { 'c_bolsa' => true, … } }`.
  Sin migración.
- **Cuentas que ya existen:** quedan en **S0 General**, y lo que ya tienen prendido se respeta como «lo prendió
  la empresa». **A nadie se le apaga nada.**

**0.3 Dónde se ve**

- **Súper administrador:** en cada cuenta, su sector y la lista de capacidades (prendidas, de dónde viene cada una,
  y forzar prender o apagar).
- **Ajustes › Tu empresa** (pantalla nueva), con estas pestañas:
  - **Sector:** «¿A qué se dedica tu empresa?», con los sectores activos y los que se dan por hechos.
  - **Capacidades:** «Lo de tu sector» (base y opcionales con interruptor) y abajo «Más capacidades de
    Kontrolya». Al prender una se avisa qué otras necesita; apagar solo oculta.
  - **Datos del negocio**, **Cómo habla** y **Plantillas de seguimiento:** lo que hoy es «Cómo habla tu
    empresa», que se muda aquí. La ruta vieja manda a la nueva, y las ligas de los agentes se actualizan.
- **Menú:** oculta lo de las capacidades apagadas.
- Guías de Dali: `tu_empresa.md` nueva; se actualizan las que hablan de «Cómo habla tu empresa».

**0.4 Clasificar lo que ya existe**

- Cada capacidad ✅ del registro queda en `capabilities.yml` con su sector (S1, S3 y S6 completos con lo que hay).
- Las de los sectores congelados quedan como diseño en el registro, no en el código.

### Fase 1 — S1 Servicio técnico completo

| # | Capacidad | Qué | En S1 | También sirve a |
|---|---|---|---|---|
| 1.1 | C-VENCE Renovaciones | Plan de Contratos, fase «Automático»: aviso 60/30/7 días por tipo de contrato, tarea al responsable, oportunidad con cotización ya armada, WhatsApp con liga, al aceptar se renueva, reporte «vence este mes», Dali | Base | S2, S5, S6 |
| 1.2 | C-BOLSA Lo incluido | Plan de Contratos, fase «Lo incluido»: horas, incidentes o visitas por periodo; se descuentan solas; saldo en el contrato, el caso y el portal; aviso al 80 % y al agotarse; lo excedente queda cobrable; el agente contesta el saldo | Opcional | S2, S6 (paquetes) |
| 1.3 | C-HORAS-COBR Horas cobrables | Póliza, cobrable o interno al registrar tiempo; tarifa del catálogo y por cliente; reporte mensual → cotización o prefactura. Más horas estimadas contra reales en proyectos, con aviso al 80 % y al 100 % | Opcional | S2, S7 |
| 1.4 | C-COMPRAS Pedido al proveedor | Desde la oportunidad o la cotización ganada (generaliza las refacciones del taller): proveedor, costo, fecha; al llegar, aviso al cliente y tarea de entrega; margen | Opcional | S3 |
| 1.5 | C-ENCUESTA-CASO Calificar al cerrar | Pedirla por WhatsApp al cerrar; también en casos de soporte; una sola encuesta (caso o conversación); reporte por técnico, tipo y cliente | Base | S6, todos |
| 1.6 | C-HITOS Cobro por hitos | Anticipo, avances y finiquito en un proyecto o cotización ganada; aviso de cobro con liga, entra a cobranza; opción de no avanzar sin anticipo | Opcional | S7, S4 |

Las ya hechas del S1 se clasifican en la Fase 0:
- **base:** equipos, órdenes, portal de servicio;
- **opcional:** taller (recepción, medidor, garantía, fecha promesa, refacciones, agente del taller), campo,
  mantenimientos, contratos.

Orden: 1.1 → 1.2 → 1.3 → 1.4 → 1.5 → 1.6. Cada una lleva su propio plan corto cuando toque.

### Fase 2 — S2 Servicios profesionales

Lo de la Fase 1 ya deja hecho lo incluido y las horas cobrables. Falta:

| # | Capacidad | Qué |
|---|---|---|
| 2.1 | C-OBLIG | Calendario de obligaciones por régimen + tablero cliente × obligación |
| 2.2 | C-DOCS-MES | Documentos que el cliente debe mandar (por mes o por trámite) con recordatorios |
| 2.3 | C-PAGO-CLI | Pago del cliente con fecha límite y comprobante («ya pagué») |
| 2.4 | C-RENTAB | Rentabilidad por cliente (iguala contra horas) |

Antes de programarla, se hace la ficha de Contadores: lo que hay, lo que falta y a qué otros sectores sirve.

### S3 Comercialización y S6 Servicios con cita — se dan por hechos

- Aparecen en Ajustes desde la Fase 0, con lo que ya existe.
- Sus faltantes (§3) quedan en el registro y se hacen **cuando un cliente los pida**.

### Fase G — Giros y recetas (después de S1 y S2)

- **Primeros giros:** Genérico, Empresa de TI, Taller y Contadores.
- **Cada giro lleva:**
  - vocabulario (unas 15 palabras clave);
  - receta: tipos de caso, equipo y contrato; catálogo base; preguntas del agente;
  - qué opcionales vienen prendidas;
  - tablero de Inicio;
  - lista de primeros pasos.
- **Las recetas tienen versión** y marcan el origen de lo que siembran, como el `preset` de los tipos de equipo.
  Si mejoramos una receta, la cuenta ve «Novedades para tu giro» y decide si las agrega. Nunca se le pisa lo que
  ya editó.
- **Armado de giros en el súper administrador**, validado contra el catálogo de capacidades.
- Más adelante: preguntar el giro al crear la cuenta (Primeros pasos).

## 5. Fuera por ahora

- Cobrar por capacidad (el catálogo ya lo permite cuando se decida).
- Varios giros por cuenta. Con prender capacidades casi no hace falta.
- Sectores congelados: S4, S5, S7 y S8.

## 6. Decisiones

- «Cómo habla tu empresa» **se queda en el menú de Agentes IA** como atajo a Ajustes › Tu empresa (2026-11-29).
- **Selector de sector** (propuesta, por confirmar):
  - se eligen S0 General, S1, S3 y S6;
  - S2 aparece como «En preparación», visible pero sin poder elegirse hasta cerrar la Fase 2;
  - los congelados no aparecen. Al final va «¿No encuentras tu tipo de negocio? Cuéntanos a qué se dedica», y
    lo que escriban queda en el súper administrador: así sabemos qué sector descongelar.
  - Lo que se ve lo decide `config/sectors.yml` (`visible`, `selectable`); cambiarlo no requiere programar.
  - Como S2 quedó hecho, se eligen S0, S1, S2, S3 y S6.
- **Generales y del sector** (2026-11-30). Es general, para todos y sin interruptor, todo lo de cotización,
  agenda, chat, cobranza, clientes/contactos, agentes, informes y campañas, y el catálogo de productos:
  - Catálogo, Cotizaciones, Cotizar en el chat, Pedido al proveedor, Cobro por hitos;
  - Cobranza, Pagos del cliente (pasa de Servicio a Ventas);
  - Citas de servicio, Tiempo dedicado;
  - Tareas con el cliente, Contratos, Renovaciones;
  - Rentabilidad, Calificar al cerrar, Eventos.

  Del sector, con interruptor:
  - Servicio: Taller, Equipos, Trabajo en campo, Mantenimientos, Obligaciones;
  - Portal de servicio, Horas cobrables, Lo incluido en la póliza, Documentos del cliente, Proyectos.

  En el código: `general: true` en `capabilities.yml`. Pantalla: grupo «Incluidas para todos».
- **Al elegir sector solo se dice lo que suma** (2026-11-30). Arriba de las tarjetas: «Con X tienes: …», con
  «Se suma» en lo nuevo y las opcionales para desmarcar. No se lista lo que se oculta, porque confunde.
  - De un sector a otro nada se apaga: lo que traía queda como decisión de la empresa
    (`Kontrolya::Capabilities#carried_over`).
  - Desde General (todo prendido) se acomoda a lo del sector, sin avisar qué se oculta.

## 7. Lo hecho y lo que quedó pendiente (2026-11-29)

| Pieza | Dónde | Pendiente |
|---|---|---|
| F0 Capacidades | `config/kontrolya/{capabilities,sectors}.yml`, `Kontrolya::Capabilities`, `Account#capability?`, Ajustes › Tu empresa, súper admin (solo ver), menú con `capability:` | Forzar capacidades desde el súper admin |
| 1.1 Renovaciones | `Contracts::Renewals`, `Contracts::DailyJob`, tipo de contrato (días de aviso), «Vence este mes» | Herramienta de Dali; portal |
| 1.2 Lo incluido | `Contracts::Included`, saldo en contrato y caso, habilidad `saldo_poliza` del agente de clientes | Saldo en el portal; descontar «Reportar actividad» sin caso |
| 1.3 Horas cobrables | `BillableHours::*`, Ventas › Horas por cobrar, tarifa en la organización, horas del proyecto con aviso 80/100 % | Ligar la cotización a una oportunidad y marcar horas ya cotizadas |
| 1.4 Pedido al proveedor | `Purchases::Orders`, pestaña en la oportunidad, margen, `CustomerNotice` | Verlos en la cotización |
| 1.5 Calificar al cerrar | `CaseSurvey`, ajuste por tipo de caso, una sola encuesta (24 h), Informes › Calificaciones | CSV; probar con WhatsApp real |
| 1.6 Cobro por hitos | `Quotes::Milestones`, «Esquema de cobro» en la cotización, liga pública, cuentas por cobrar fuente `kontrolya`, `Quotes::MilestonesJob` | Comprobante desde la liga |
| 2.1 Obligaciones | Catálogos › Tipos de obligación (9 de México), Servicio › Obligaciones, avisos 3 días antes, Dali `obligations_due` | Recorrer al día hábil; asignar contactos sueltos en pantalla |
| 2.2 Documentos del cliente | Ficha de la organización, caso «Documentos de <mes>» con tareas del cliente, pestaña «Documentos del mes» | Ficha del contacto |
| 2.3 Pagos del cliente | Ficha de la organización, portal «Tus pagos» con comprobante, Servicio › Pagos de clientes, recordatorios | Dali; «crear pago» desde Obligaciones |
| 2.4 Rentabilidad | Informes › Rentabilidad, costo por hora de la cuenta | Restar horas de póliza; Dali |

Migración única del día: `20261204100000_add_sector_capabilities.rb`. Procesos diarios nuevos en `config/schedule.yml`
(contratos, proyectos, hitos, obligaciones, pagos): reiniciar Sidekiq al desplegar y correr `rake assistant:guides:publish`.
