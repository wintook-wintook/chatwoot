# Plan — Constructor de CRM con Dali («Construye tu Kontrolya con Dali»)

**Origen (2026-12-06):** que Kontrolya se venda como «tú construyes tu CRM con Dali». En lugar de giros fijos que
el cliente elige de una lista, Dali platica con él como consultor, le propone cómo quedaría su Kontrolya y lo arma
prendiendo módulos y haciendo las configuraciones de su giro. Si después tiene otra idea, regresa a la misma
pantalla, se la dice a Dali y Dali lo remodela.

**Estado (2026-12-06, rama `6dic`):** ✅ K1, K2 y K3 hechos; K4 con las piezas de hoy. El usuario pidió «no pares, si
tienes dudas tú decide»: las decisiones están en «Hecho y decidido».

## La experiencia
**Pantalla grande** (no el cuadro chico de Dali), en dos partes:
- **Izquierda, la plática.** Dali pregunta poco a poco, como consultor y sin cuestionario largo: a qué se dedica, cómo
  le llegan los clientes, qué vende, quién atiende, qué pasa después de vender.
- **Derecha, «Así va quedando tu Kontrolya».** Se llena mientras platican:
  - módulos;
  - tipos de caso con sus etapas y motivos de cierre;
  - equipo y roles;
  - bandejas y qué agente atiende cada una;
  - catálogo o tipos de unidad;
  - plantillas, horario, etc.

**Cuatro momentos:**
1. **Entrevista:** Dali pregunta.
2. **Propuesta:** «Así te propongo que quede». El cliente corrige platicando («no, la cotización la hace mi socio»).
3. **Construir:** al confirmar, se arma por bloques y se muestra cada uno ya hecho.
4. **Remodelar, cuando sea:** en la misma pantalla. Dali muestra el antes y el después y lo cambia.

## Por dentro
- **Plano de la cuenta:** la descripción de cómo debe estar su Kontrolya. **Dali solo edita el plano.** No toca la
  configuración directo.
- **Constructor:** convierte el plano en configuración real con lo que ya existe:
  - módulos y capacidades;
  - tipos de caso, etapas y motivos (hoy `Assistant::SetupRunner`, «Arma tu cuenta con Dali»);
  - roles y bandejas;
  - agentes listos (funciones del Motor 2.0);
  - catálogo;
  - tipos de equipo y tipos de unidad;
  - predefinidas y plantillas.

  Comparte formato con los kits de demostración, que ya exportan e importan una configuración.
- **Seguridad:**
  - nunca borra datos: lo que sobra se apaga o se archiva;
  - todo cambio se confirma y se puede deshacer;
  - solo lo usa el administrador.
- **Antes y después:** sale de comparar el plano actual con el nuevo.
- **Registro de piezas:** Dali **solo arma con piezas registradas**, las de `Capacidades-y-Giros.md`, cada una con
  «para quién sirve», «qué preguntar» y «qué configura». Si el cliente pide algo que no existe, Dali lo dice y lo
  anota como **solicitud**, y esa lista nos dice qué construir.
- **Giros como recetas internas.** El cliente ya no los elige; Dali arranca de la receta más parecida. Por ejemplo,
  «tecnología con asesoría» = Servicio técnico + Servicios profesionales, y de ahí ajusta. Base:
  `config/kontrolya/sectors.yml`.
- **Regla para lo nuevo:** **cada módulo nuevo nace como pieza** del constructor, con sus preguntas y su plantilla.
  El primero es Venta de unidades (tipos de unidad).

## Etapas
1. **K1 — Plano y constructor** con lo que ya existe: módulos, tipos de caso con etapas y motivos, roles, bandejas y
   agentes listos. Incluye el registro de piezas.
2. **K2 — La pantalla:** la plática, «Así va quedando», la propuesta y construir.
3. **K3 — Remodelar:** antes y después, deshacer y solicitudes de lo que no existe.
4. **K4 — Más piezas:** Venta de unidades, Taller, Venta en ruta, Contratos, etc., conforme estén listas.

## Cuidar
- **El modelo de IA.** Dali usa 4o-mini; para el constructor conviene uno mejor, porque es la venta y la primera
  impresión (ver `AiModels`).
- **Plática que se puede dejar a medias** y retomar después.
- **Se junta con:**
  - `Plan-Implementacion-Distribuidores.md` (la etapa 1, Arranque);
  - la Bienvenida de Mi capacitación;
  - las revisiones de `Academy::Setup` (qué le falta a la cuenta).

## Hecho y decidido (2026-12-06)
- **Pantalla:** Inicio › «Construye tu Kontrolya con Dali» (debajo de Mi capacitación; antes en Ajustes, se movió el 2026-12-07) (ruta `constructor`, solo el Administrador): la plática a la
  izquierda y «Así va quedando tu Kontrolya» a la derecha. Incluye:
  - etiquetas «Nuevo» / «Ya lo tienes»;
  - «Quitar» y prender o apagar módulos a mano;
  - «Al construir» con la lista exacta, «Construir», «Deshacer la última construcción» y «Empezar otra plática».
- **Plano:** tabla `account_blueprints` (migración `20261210110000`), con status draft / built / undone, la plática y el
  `result` de lo que creó. Después de construir, la plática sigue en un borrador nuevo con el mismo plano (remodelar).
- **Servicios** (`app/services/crm_builder/`):
  - `Plan`: limpia y junta; quita las etapas fijas.
  - `Snapshot`: cómo está hoy.
  - `Diff`: el antes y el después; solo agrega, prende o apaga módulos y pone horario donde no hay.
  - `Apply`: usa `Cases::QuickSetup`, `Kontrolya::Modules`, las plantillas de unidad y equipo y `Motor2::Functions::Form`.
  - `Undo`: lo usado se retira o desactiva; los agentes siempre se archivan.
  - `Chat` y `Tools`: `actualizar_plano` y `anotar_solicitud`.
- **Piezas y recetas:** `config/kontrolya/builder_pieces.yml` (los giros quedan como recetas internas).
- **Modelo:** `AiModels::BUILDER = 'gpt-4.1'` (sale en la tabla de modelos de Ajustes).
- **Decisiones tomadas en el camino:**
  - Dali **no construye**: solo el botón, después de ver «Al construir».
  - **Agentes:** se crean **apagados y sin bandeja**, para no tocar lo que ya atiende. Al deshacer se **archivan** (borrarlos
    chocaba con sus versiones).
  - **Dali nunca apaga un módulo** que la cuenta ya tiene prendido; en las pruebas apagaba Venta en ruta y Despacho
    contable de la cuenta 1. Apagar lo hace el Administrador en la pantalla.
  - **Horario:** solo en las bandejas que aún no tienen.
  - **Propuesta forzada:** después de 3 mensajes del cliente sin plano, el código obliga a proponer. En vivo seguía
    preguntando y hacía varias preguntas por mensaje.
  - **Solicitudes:** si dice «ya lo anoté» sin anotar, el código anota lo que pidió el cliente.
  - **No hace** usuarios, vendedores, bandejas ni roles nuevos (los roles son fijos).
- **Probado:**
  - 8 specs nuevos;
  - regresión de 494 (Dali, módulos, Mi capacitación, motor 2.0, inventario);
  - en vivo con OpenAI: seminuevos con taller, y empresa de TI.

## Hecho 2026-12-07 (propuesta de mejora, etapa 1)
- **Dos Dali, un nombre:** la pantalla dice «Dali · Constructor». El asistente ya no arma la cuenta (`propose_account_setup`
  se quitó de sus herramientas): con `open_builder` abre el Constructor con el pedido (`?pedir=`, se manda solo). El
  Constructor, con `pasar_a_asistente`, abre a Dali asistente con la pregunta (lo del día a día).
- **Solo agrega:** quitar o apagar lo guía a mano (dónde); `ver_guia` para explicar cómo empezar lo que ya existe.
- **Ya existe en Kontrolya:** el prompt lleva las 70 guías; lo que existe va al plano como `features`.
- **Construcción por bloques** (BuildProgress), **vista de tablero** de cada proceso (con las etapas fijas por clase,
  `CrmBuilder::Plan::FIXED_LABELS`) y **«Tus siguientes 3 pasos»** (`CrmBuilder::NextSteps`).
- **«Empezar de nuevo»** arriba a la derecha; a los 7 días sin platicar empieza otra plática (la anterior: `archived`).
- **Súper Administrador › «Constructor · lo que piden»** (`CrmBuilder::Report`): lo que piden y no tenemos junto por tema
  y por cuenta, lo que piden que ya existía y cuántas cuentas platican, construyen y en cuántos días.

## Pendiente (de la propuesta de mejora)
- Etapa 1 restante: tarjetas de giro para arrancar en un clic; hablarle por voz.
- Etapa 2: sugerencias según el uso («Revisé tu Kontrolya»); historial de construcciones con deshacer cada una.
- Etapa 3: más piezas; datos de ejemplo según el plano; modificar y quitar con confirmación.

## Pendiente (de antes)
- Probar la pantalla en el navegador.
- Medir el costo de gpt-4.1 por plática.
- ✅ Entrada desde Mi capacitación (tarjeta en Bienvenida, 2026-12-07). Falta desde la Implementación de distribuidores (etapa 1).
- **Más piezas:**
  - plantillas de seguimiento y de WhatsApp;
  - catálogo inicial;
  - presupuesto;
  - plantilla de tareas por etapa.
- Que una pieza nueva (cada módulo nuevo) se registre en `builder_pieces.yml` con su `Apply`.
