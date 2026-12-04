# Plan — Ruta de implementación para distribuidores

**Estado:** en pausa (guardado 2026-12-04 para retomarlo después). No hay nada construido.

## Qué es
Nuestros distribuidores (revendedores de Kontrolya) van a usar Kontrolya **para su propio negocio**:
cada uno tiene **su propia cuenta**. Van a arrancar **decenas** al mismo tiempo. Hace falta un
programa que los lleve por toda la implementación por etapas, que siempre vean dónde van y qué les falta.
Les ayudan **Dali primero** y, si no basta, un **consultor externo**.

También implementamos a **usuarios finales**, que tienen un **consultor de planta**. Son rutas
**diferentes, con ejemplos diferentes**. Se diseña y construye primero la de distribuidores.

## Decisión de diseño: un mecanismo, varias rutas
- **Un solo mecanismo de rutas.** Cada ruta es contenido en un archivo, como `config/academy/modules.yml`:
  etapas, pasos, ejemplos propios, textos y metas de la puesta en marcha.
- **El Súper administrador asigna la ruta** a cada cuenta: Distribuidor, Usuario final o ninguna.
- **Los pasos reusan las revisiones en vivo** de `Academy::Setup` (company, sector, dali_ready, whatsapp,
  team, roles, inbox_members, case_stages, close_reasons, task_outcomes, canned_responses,
  whatsapp_templates, working_hours, catalog, budget, contacts_import…). No se duplican.

| | Distribuidor | Usuario final |
|---|---|---|
| Ejemplos | Su negocio de distribuidor | El giro de cada cliente |
| Etapas | Las suyas | Las suyas, quizá más |
| Consultor | Externo; las dudas llegan a nuestra bandeja | De planta, asignado a la cuenta |
| Qué ve el cliente | Dónde va y qué le falta | Lo mismo, más qué está haciendo su consultor |

## Dónde se ve
Pestaña **«Implementación»** en Mi capacitación: Bienvenida · **Implementación** · Mi capacitación.
- **Bienvenida** conserva el gracias y «Cómo funciona».
- **Sus primeros pasos pasan a la etapa 1** de la ruta, para no repetirlos.

## Ruta Distribuidor (borrador; falta su contenido real)

| Etapa | Qué incluye | Se da por terminada cuando… |
|---|---|---|
| 1. Arranque | Empresa y logo, módulos, Dali lista (OpenAI), WhatsApp, equipo | Todo marcado solo |
| 2. Tu operación | Roles, quién atiende cada bandeja, etapas, motivos de cierre, horario | Todo marcado solo |
| 3. Tus ventas | Catálogo, importar contactos, plantillas de WhatsApp, presupuesto | Todo marcado solo |
| 4. Puesta en marcha | Primera semana de uso real: conversaciones atendidas, oportunidades, tareas | Llega a las metas |
| 5. Cierre | Revisión final con el consultor | El consultor la da por terminada |

**Cada paso trae tres botones:**
- **«Aprende»:** la lección que corresponde en Mi capacitación.
- **«Hazlo con Dali»:** Dali lo hace platicando o lleva a la pantalla.
- **«Pregúntale al consultor»:** siempre visible, pero Dali contesta primero.

Un paso que no aplica se puede marcar **«No aplica»**, con motivo.

## Alta y arranque (para decenas de cuentas)
- **Plantilla «Distribuidor»:**
  - una cuenta modelo configurada por nosotros;
  - se exporta con Ajustes › Demostraciones (kits), **sin datos de prueba**, solo configuración;
  - si cambia la plantilla, solo la usan las cuentas nuevas.
- **Alta en lote**, en Súper administrador › «Alta de distribuidores»:
  - un CSV o captura uno por uno: empresa, administrador, correo, celular, idioma;
  - por cada renglón crea la cuenta con `AccountBuilder` (idioma, módulos apagados, Bienvenida), le aplica la plantilla, la marca del programa e invita al administrador;
  - al final da un resumen: creadas, ya existían y errores.

## Dali primero
- Sabe en qué etapa va la cuenta y qué le falta, y propone el siguiente paso.
- Configura lo que ya sabe hacer «Arma tu cuenta con Dali» (`Assistant::SetupRunner`).
- Contesta con una guía nueva, «Arranque del distribuidor».
- Durante las primeras 2 semanas, después de 3 días sin avance, deja un aviso en Mi día con lo que falta.
- Si no sabe algo, o le piden hablar con alguien, **arma la duda para el consultor**.
- Las preguntas sin respuesta, que ya se guardan, sirven para mejorar las guías.

## Consultor externo
- **Las dudas llegan como conversaciones a nuestra cuenta de Kontrolya,** a una bandeja «Implementación».
  - Cada duda trae quién pregunta, de qué cuenta, en qué etapa va y qué contestó Dali.
  - La respuesta le llega al distribuidor en «Mis dudas», dentro de la pestaña Implementación.
- **No entra a la cuenta del distribuidor** salvo que este le dé permiso con «Dejar entrar al consultor», por un tiempo.
- **Su tablero** muestra a sus distribuidores con la etapa, el avance, la última entrada y el uso real de la semana, con semáforo:
  - 🟢 avanzando;
  - 🟡 7 días sin avance;
  - 🔴 14 días o nunca entró.

  Tiene el botón «Mandar recordatorio».

## Orden de construcción
1. El mecanismo de rutas y la ruta Distribuidor completa, con la pestaña, las etapas, los pasos y las metas.
2. La plantilla y el alta en lote.
3. Dali en modo implementación.
4. El consultor: dudas, respuestas, permiso para entrar y tablero.
5. Después, la ruta Usuario final con su consultor de planta.

## Preguntas abiertas (contestarlas al retomar)
1. **Su negocio:** ¿qué hacen los distribuidores? ¿Revenden Kontrolya, venden otros productos o servicios, o las dos cosas? ¿Cómo venden: WhatsApp, visitas, cotizaciones, solos o con equipo?
2. **Implementado:** ¿qué debe poder hacer al terminar la ruta para darlo por implementado?
3. **El consultor externo:** ¿una persona o varios, de nuestro equipo o de otra empresa? Si son varios, se asigna uno por distribuidor.
4. **Revisión:** ¿al terminar cada etapa o solo al final?
5. **Clave de OpenAI:** ¿se presta la nuestra al principio, con tope, o el primer paso es poner la suya?
6. **Cuenta modelo:** ¿ya existe una con la configuración deseada o se arma junto con el usuario?
7. **Lo técnico:** ¿la marca del programa y la versión de la plantilla van en los datos de la cuenta o en una tabla?
   - Preferencia: **sin tablas nuevas** si alcanza.
   - Lo de «No aplica», las dudas y el permiso del consultor sí podrían necesitar tabla.

## Fuera por ahora
Comisiones, facturación al distribuidor y marca blanca.
