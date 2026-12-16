# Plan — Vencimiento de licencias de los módulos

**Origen (2026-12-11):** el usuario pidió revisar «licencias y vencimientos». Se revisó lo que hay y pidió dejar en un plan lo que falta, para retomarlo después.

**Estado:** solo el plan; nada empezado. Cada punto espera el «sí» del usuario.

## Planes de licencia (decidido 2026-12-16)
- **Catálogo de planes** en Súper Administrador › Planes (`LicensePlan`, tabla `license_plans` + bitácora `license_plan_events`). **Etapa P1 hecha** (rama 15dic_2): crear, editar, «Duplicar como nuevo plan», descontinuar y volver a la venta; **no se borra**. Cada cambio queda en la bitácora.
- Un plan trae: módulos (la base siempre), usuarios incluidos (+ extra), límites (bandejas, GB, MB por archivo), días de prueba (16), «al terminar la prueba pasa a», «plan para cuentas nuevas» (solo uno), precio o «Sin costo (cortesía)», vigencia de la oferta y notas.
- Ejemplos en la base dev: **Max** (todos los módulos, 5 usuarios, plan para cuentas nuevas, al terminar pasa a Humano N1) y **Humano N1** (Tablero, Venta de unidades, Taller y Despacho contable; 2 usuarios).
- **Siguiente (P2): planes en las cuentas.** La cuenta guarda solo su plan (desde, hasta, prueba o activa, a qué pasa), usuarios extra, módulos extra (con fecha) y límites propios; lo que incluye se lee del catálogo, así que editar un plan aplica a todas sus cuentas. Tener acceso no prende: los módulos nacen apagados y el Administrador los prende. Al bajar de plan, lo que no cubre se apaga con candado sin borrar datos. Si rebasa usuarios no se bloquea a nadie: solo no puede invitar más. Las cuentas de hoy van a «Base (antes de licencias)». En la cuenta del Súper Administrador, la sección «Licencia» (acceso: del plan / extra / no incluido) con «+7 días» y «Dar como extra», y su bitácora.
- La IA de cortesía y la prueba duran 16 días (`KONTROLYA_AI_TRIAL_DAYS`).

## Lo que ya existe
- **7 módulos** en `config/kontrolya/modules.yml`, todos con `trial_days: 30`:
  - Taller;
  - Venta en ruta y reparto;
  - Despacho contable;
  - Venta de unidades;
  - Encuestas;
  - Agenda avanzada;
  - Tablero de control.
- **`Kontrolya::Modules`** (`app/services/kontrolya/modules.rb`). Guarda en `accounts.custom_attributes['kontrolya']['modules']`, por módulo, `status` (trial / active), `until` y `enabled`. Métodos:
  - `start_trial!`: el cliente lo activa una vez por módulo y dura 30 días.
  - `generate_code!` / `redeem!`: códigos `KYA-…` de un solo uso, solo para esa cuenta, sin fecha o hasta una fecha.
  - `set!`: lo usa el Súper Administrador; da licencia sin fecha, hasta una fecha o de prueba.
  - `start_off!`: la cuenta nueva nace con los módulos apagados.
  - `expiring?`: marca un módulo con 7 días o menos para vencer. Hoy solo la usa `BusinessProfile.vue`.
- **Al vencer**, `state` devuelve `expired` y el módulo se cierra, sin ningún aviso.
- **El cobro está apagado** (`KONTROLYA_MODULE_LICENSING=false`):
  - todos los módulos cuentan con licencia;
  - solo el Administrador de la cuenta los prende o los apaga;
  - en dev ninguna cuenta tiene prueba ni fecha.

## Reglas
- **Funciona igual con el cobro apagado:** si no hay fecha, no hay aviso. Nada cambia para las cuentas de hoy.
- **Capacidades, no banderas:** nada nuevo en `features.yml`.
- **Sin nombres de clientes** en el código.
- **Lo nuevo va a los dos Dali:**
  - la guía de módulos;
  - Dali contesta «¿cuándo se me vence el Taller?».
- **Los avisos al cliente van al Administrador de la cuenta.** Los avisos internos van a Kontrolya (ventas).

## Etapas

| # | Qué | Dónde | Notas |
|---|---|---|---|
| L1 | **Aviso antes de que venza**: a los 7 y 3 días y el día del vencimiento. Va a la campanita y al correo de los Administradores, con «Activar con código» y «Me interesa» | Job diario nuevo (`Kontrolya::ModuleExpiryJob`) en `schedule.yml` + notificación + correo | No se repite: guardar en la entrada del módulo qué avisos ya se mandaron (`notified: [7, 3, 0]`) |
| L2 | **Al vencer**: el módulo se cierra, como hoy, y además: | Pantalla del módulo + menú | Los datos no se borran; al activarlo vuelve todo |
| | • el menú muestra la opción con un candado; | | |
| | • al abrirla, sale una pantalla que dice «Tu prueba del Taller terminó el 10 de enero» con «Activar con código» y «Me interesa». | | |
| L3 | **«Me interesa»**: el cliente pide el módulo. Le llega a ventas de Kontrolya un aviso con la cuenta, el módulo y quién lo pidió, y el cliente ve «Ya le avisamos a tu asesor» | Botón en Módulos (`BusinessProfile.vue`) y en la pantalla de L2 | ¿A dónde le llega a ventas: correo, una conversación en la cuenta de Kontrolya o un caso? **Lo decide el usuario** |
| L4 | **Lista en el Súper Administrador**: qué cuentas tienen qué módulo, en qué estado y cuándo se les vence, con filtros «vence en 30 días», «vencidos» y «en prueba». Desde ahí se extiende la fecha o se da la licencia | Súper Administrador › nueva pantalla «Licencias» | Hoy solo se ve cuenta por cuenta |
| L5 | **Dali incluido**: el mismo aviso antes de que terminen los 15 días de la IA de Kontrolya y al llegar al tope diario | `Kontrolya::AiTrial` | Solo si ya hay llave; hoy está en blanco |
| L6 | **Cobro automático** (fase 3): pago con tarjeta, renovación y factura | Por definir | Es aparte y grande; se planea cuando se decida la pasarela |

## Antes de empezar, el usuario decide
1. Los días de aviso: ¿7, 3 y el día, o también 15?
2. A dónde le llega «Me interesa» a ventas (L3).
3. Si al vencer hay unos días de gracia en los que el módulo sigue abierto con el aviso, o si se cierra el mismo día.
4. Cuándo se prende `KONTROLYA_MODULE_LICENSING` en productivo: sin eso, L1–L3 no se ven.

## Pruebas
- **Specs del job:**
  - manda cada aviso una sola vez;
  - con el cobro apagado o sin fecha no manda nada.
- **Spec de `state`:** al vencer devuelve `expired` y no se pierden los datos.
- **En el navegador:** una cuenta de prueba a la que se le pone `until` mañana. Ahí se ve el aviso, el candado y «Me interesa».
