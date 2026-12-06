# Plan — Constructor de CRM con Dali («Construye tu Kontrolya con Dali»)

**Origen (2026-12-06):** que Kontrolya se venda como «tú construyes tu CRM con Dali». En lugar de giros fijos que
el cliente elige de una lista, Dali platica con él como consultor, le propone cómo quedaría su Kontrolya y lo arma
prendiendo módulos y haciendo las configuraciones de su giro. Si después tiene otra idea, regresa a la misma
pantalla, se la dice a Dali y Dali lo remodela.

**Estado:** plan, sin empezar. Va **después de la U1 de Venta de unidades** (decisión del usuario, 2026-12-06), que
se hace ya pensada como pieza del constructor.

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
