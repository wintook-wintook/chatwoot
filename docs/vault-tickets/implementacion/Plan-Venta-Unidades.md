# Plan — Módulo «Venta de unidades» (Inventario de unidades)

**Origen (2026-12-06):** pasar el agente a medida de **Seminuevos Valera** (Motor 1.0, José Luis, 20–21/11/2026;
inventario en una hoja de Google con `{{hoja_buscar}}`) a **Atención a prospectos**. Su pieza principal es el
catálogo, y una unidad no es un producto: se vende **una sola vez** y deja de ofrecerse. Es el sector S4 de
`Plan-Organizador-Sectores.md` y la capacidad C-UNIDADES de `Capacidades-y-Giros.md` (estaban congelados hasta tener
cliente).

**Para quién:**
- seminuevos y agencias;
- lotificadoras y desarrolladoras;
- inmobiliarias;
- venta de maquinaria.

## Decisiones
- **Un catálogo aparte,** no el Catálogo de productos: Catálogos › **Inventario de unidades**.
- **Es un módulo:** «Venta de unidades», que se prende por cuenta igual que Taller o Venta en ruta. No va en
  `config/features.yml`.
- **Mismo patrón que los tipos de equipo del Taller** (`EquipmentType` + `Workshop::Presets`): **tipos de unidad**
  que arrancan de una plantilla y que el administrador ajusta.
- **La terminología vive en el tipo de unidad, no en el giro.** Una empresa puede tener varios tipos (casas y
  terrenos, autos y motos). Cuando existan los giros, el giro solo decide qué plantillas se proponen al arrancar.
- **Campos:**
  - **comunes** a todas las unidades (los usa el sistema);
  - **propios de cada tipo,** con tipo de dato (número, lista, texto) para que el agente busque por rangos sin
    programar nada por giro.
- **No hay agente nuevo.** Es una opción más de Atención a prospectos (ver «El agente»).
- **El inventario no se da de alta en Bases de conocimiento.** Entra solo, igual que hoy el Catálogo.

## Tipos de unidad (plantillas)
| Plantilla | Se llama / plural | Clave | La visita se llama | Ubicación | Campos propios |
|---|---|---|---|---|---|
| Auto | Auto / Autos | Núm. de inventario o VIN | Prueba de manejo | Sucursal | Marca, submarca, versión, año, km, color (familia), transmisión, combustible, dueños anteriores |
| Lote | Lote / Lotes | Desarrollo · manzana · lote | Recorrido | Desarrollo | m², frente, fondo, uso de suelo, servicios (agua, luz, drenaje), precio por m² |
| Casa / Depto. | Propiedad / Propiedades | Clave interna | Visita | Colonia | Recámaras, baños, m² construidos, m² de terreno, niveles, estacionamientos, amenidades |
| Maquinaria | Equipo / Equipos | Serie | Demostración | Patio | Marca, modelo, año, horas de uso, capacidad |

**Campos comunes:**
- clave;
- título (se arma solo: «Kia Forte 2021 gris automático», «Lote 14, manzana 3, Los Encinos, 160 m²»);
- precio y moneda;
- **estado:** disponible, apartado, vendido o no disponible;
- varias fotos en orden;
- descripción;
- ubicación con liga de Maps;
- dueño (consignación);
- fecha de alta, para los días en inventario.

## El agente
- **Atención a prospectos, sin «Qué atiende».** Quien escribe siempre viene a comprar; las áreas son de Atención a
  clientes.
- **«Qué sabe» › «¿Dónde están tus productos y precios?»** gana la opción **«En mi Inventario de unidades»** (solo con
  el módulo). La pregunta pasa a **dejar marcar más de una** fuente: una agencia vende autos y también accesorios o
  servicios del Catálogo.
- **Con esa opción:**
  - busca y recomienda **solo unidades disponibles**: rangos de precio, año y m²; «el más barato»; «ver más» sin
    repetir ni inventar; color por familia; manda las fotos;
  - habla con las palabras del tipo («autos», «prueba de manejo», «lote», «recorrido»);
  - agenda la visita del tipo, **ligada a la unidad** que le interesó;
  - las preguntas para calificar vienen de ejemplo por tipo. Para autos: «¿Qué auto buscas?», «¿Cuál es tu
    presupuesto?», «¿De contado o con crédito?», «¿Tienes un auto para dejar a cuenta?».
- **Bases de conocimiento siguen sirviendo** para lo demás: requisitos de crédito, garantía, ubicación, horarios y
  preguntas frecuentes.
- **La búsqueda copia lo que el 1.0 ya probó con Valera, sin tocar el 1.0** (es de Agentes a medida):
  - `ContactTrackings::SheetNumbers` (año y dinero);
  - `SheetRanges` («entre X y Y»);
  - `SheetLookup` orden («el más barato»);
  - `SheetLookup::Pages` («ver más»);
  - `SheetLookup::Contains` (familia de color).
- **También aprendido con Valera** en el 1.0, para revisar que el 2.0 lo cumpla:
  - archivo por tema (la imagen de financiamiento de Caja Popular Atemajac al hablar de crédito);
  - no quitar las ligas de fotos ni de Maps;
  - si hay filas que cumplen, «no digas que no hay».
- **Otros agentes, solo cuando el usuario lo autorice** (regla de cambios por agente):
  - **Vendedor de campaña:** «llegó una unidad que te puede interesar» o «bajó de precio», hacia los que tienen ese
    perfil;
  - **Atención a clientes:** plan de pagos, documentos, entrega y trámites del que ya compró.

## Contenido del módulo
**Siempre con el módulo:**
- inventario con tipos, plantillas, fotos, estado y carga por Excel o CSV;
- días en inventario, con aviso de unidades estancadas;
- historial de precio;
- el agente;
- ficha pública de la unidad para WhatsApp (fotos, datos, precio y «me interesa»);
- visita ligada con su resultado;
- **apartado** con depósito y vigencia: deja de ofrecerse y, si vence, se libera solo y avisa al vendedor;
- oportunidad ligada a la unidad: al ganarla, la unidad queda **vendida**.

**Opciones que prende el administrador:**
| Opción | Para | Qué hace | Reutiliza |
|---|---|---|---|
| Financiamiento | Todos | Corrida: enganche, plazo y tasa → mensualidad; banco, caja o propio | — |
| Toma a cuenta | Autos | El auto del cliente como parte del pago, con avalúo; al cerrar entra al inventario | — |
| Comisiones | Inmobiliarias, autos | Vendedor interno, externo (broker) o compartida | — (C-COMISION) |
| Desarrollos | Lotes, desarrolladoras | Proyecto → etapa → manzana → lote, con plano de disponibilidad en colores | — (C-PROYECTO-UNI) |
| Plan de pagos | Lotes, desarrollos | Plan propio → contrato con cobranza | Contratos, Cobranza |
| Captación | Inmobiliarias | Alta de la propiedad del dueño, exclusiva con vigencia, reporte al dueño de visitas e interesados | — |
| Costo y utilidad | Seminuevos | Compra más reacondicionamiento contra precio de venta | — |

**Va en cualquier caso:**
- expediente del comprador (INE, comprobante, estados de cuenta), con «Pedir documentos al cliente»;
- «avísame si llega uno así» (perfil de búsqueda);
- comparar 2 o 3 unidades;
- entrega con acta, lista y firma (la recepción del Taller), y trámites como tareas;
- agencias: se junta con el módulo Taller.

**Reportes y Dali:**
- inventario por estado;
- días promedio para vender;
- utilidad por unidad;
- ventas por vendedor;
- unidades con más interesados y sin movimiento.

Dali contesta, por ejemplo, «¿qué autos llevan más de 60 días?».

## Orden
1. ✅ **U1 — Inventario** (hecho 2026-12-06, rama `6dic`; migración `20261210100000_create_unit_inventory`; el
   modelo es `InventoryUnit`, tabla `inventory_units`, para no chocar con un nombre tan genérico como `Unit`; el
   módulo nace apagado en las cuentas que ya existían):
   - tipos de unidad con plantillas, terminología y campos con tipo;
   - pantalla con filtros por los campos del tipo;
   - fotos, estado y carga por Excel o CSV;
   - el módulo «Venta de unidades».
2. ✅ **U2 — El agente** (hecho 2026-12-06, rama `6dic`): habilidad `Motor2::Skills::Units` (buscar_unidades,
   ver_mas_unidades, ver_unidad) con `UnitSales::AgentSearch`; en Atención a prospectos «En mi Inventario de unidades» o
   «También ofrece…», tipos que ofrece, «Cómo ofrece» (cuántas, precio, fotos, si no hay; también para el Catálogo),
   cita «Ver la unidad», archivo «cuando se hable de…» y «también le dicen» en Tipos de unidad. Probado en vivo con
   OpenAI; se corrigió que la revisión «contestó sin buscar» borraba lo que sí encontró (también con `recomendar`).
   Lo que decía antes el plan para la U2:

   - opción «En mi Inventario de unidades» en Atención a prospectos, con fuentes múltiples;
   - búsqueda con rangos, orden, «ver más» y familia;
   - recomendar con fotos;
   - preguntas de ejemplo por tipo.

   Con esto Valera pasa a Atención a prospectos.
3. **U3 — Cerrar:**
   - oportunidad y visita ligadas a la unidad, con el estado que cambia solo;
   - apartado;
   - ficha pública;
   - días en inventario.
4. **Después, según el cliente que llegue:**
   - financiamiento y toma a cuenta (seminuevos);
   - desarrollos y plan de pagos (lotes);
   - captación y comisiones (inmobiliarias).

## Pendiente de confirmar
- El prompt real de Valera, exportado de producción, para no dejar fuera nada de lo que hace.
