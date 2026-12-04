# Plan — Diseñador de formatos 2.0 (constructor tipo Elementor)

> Estado: 📝 **plan, sin empezar** (2026-11-28). Pedido por el usuario: además del diseñador de hoy (bloques
> prearmados), otra forma de personalizar la cotización con **bloques personalizados**, parecida al constructor de
> Elementor para WordPress: la hoja a la derecha, se agrega un renglón, se escoge cuántas columnas tiene y en cada
> columna se pone un bloque (imagen, texto…) con su contenido. Debe haber bloques con **datos del CRM**: artículos,
> precios, datos del cliente, atributos personalizados, etc.
>
> «Por el momento guárdalo como plan, no lo trabajaremos ahorita.» Cuando se haga: en su propia rama desde develop.

## 0. Lo que hay hoy (Formatos 1.0)

Ventas › Cotizaciones › Formatos (`/tickets/quotes/formats`). Un mismo documento para la liga del cliente, la vista
previa y el PDF.

| Capa | Archivo |
|---|---|
| Tabla | `quote_formats` (name, is_default, settings jsonb) + `quotes.quote_format_id` (nullify) |
| Modelo | `app/models/quote_format.rb` — `DEFAULTS`, 9 bloques (header, client, intro, items, totals, terms, bank, signatures, footer), `config`, `QuoteFormat.for(quote)` |
| Limpieza | `app/services/quotes/format_settings.rb` |
| Empresa | `app/services/quotes/company.rb` (`case_settings.company_profile` + logo; el formato puede cambiarlos) |
| Documento | `app/services/quotes/document.rb` + `app/views/quotes/_document.html.erb` (solo tablas: wkhtmltopdf) |
| PDF | `app/services/quotes/pdf.rb` (wkhtmltopdf, 40 s) |
| API | `app/controllers/api/v1/accounts/quote_formats_controller.rb` (CRUD, duplicar, logos, empresa, `preview`) |
| Pantalla | `app/javascript/dashboard/views/gestorTickets/quotes/QuoteFormats.vue` (opciones a la izquierda, iframe a la derecha) |
| Uso | `QuoteEditor.vue` (campo «Formato»), `Quotes::Delivery` (PDF adjunto), `public/quotes/show` |

Detalles vistos al revisar 1.0 (no arreglados): el folio, la fecha y la vigencia viven dentro del bloque Encabezado
(si se apaga, no hay folio); los impuestos siempre dicen «IVA X %» aunque la tasa tenga otro nombre; la tipografía
viene de Google Fonts (el PDF depende de internet); salir de la pantalla no avisa de cambios sin guardar; solo hay
specs de la API; las cotizaciones del CRM (`crm/quotes`) no usan formatos.

## 1. Cómo convive con lo de hoy

- Cada formato tiene un **modo**: `blocks` (el de hoy) o `builder` (personalizado).
- Todo lo que usa formatos sigue igual (`QuoteFormat.for`, Dali, agentes, liga, PDF); solo `Quotes::Document`
  decide cómo dibujarlo según el modo.
- **«Convertir a personalizado»**: de un formato de bloques arma el layout equivalente (cada bloque, un renglón con su
  widget). Nadie empieza con la hoja en blanco.

## 2. Cómo se guarda

Columna nueva `layout` jsonb (o dentro de `settings`):

```
page:  hoja (carta/A4), márgenes, tipografía, color, encabezado/pie repetidos en cada hoja
rows:  [{ id, style: {fondo, relleno, borde},
          columns: [{ width: 50, style, widgets: [{ id, type: 'text', props: {...}, style: {...} }] }] }]
```

- Columnas en combinaciones fijas (100 · 50/50 · 33×3 · 25×4 · 66/33 · 33/66), no anchos libres.
- Limpiador nuevo (como `Quotes::FormatSettings`): lista blanca de tipos de widget y de estilos, topes de renglones,
  widgets y textos, HTML del texto enriquecido saneado (lo ve el cliente en la liga pública).

## 3. Widgets

**Fijos:** título, texto enriquecido, imagen (`has_many_attached :assets` en el formato + endpoint para subir),
separador, espacio, salto de página, botón/liga.

**De datos del CRM:**

| Widget | De dónde |
|---|---|
| Campo suelto (etiqueta + valor) | cualquier dato del diccionario (§4) |
| Datos de la cotización | folio, fecha, vigencia, moneda, vendedor (nombre, correo, teléfono) |
| Cliente / organización | `contacts`, `organizations` (RFC) |
| Empresa | `Quotes::Company` |
| **Tabla de partidas** | `quote_items` + `catalog_items` (clave, foto, unidad, categoría, clave SAT, descuento, impuesto); el único que se repite por partida; columnas a escoger y ordenar |
| Totales, total con letra, condiciones, firmas | lo que ya calcula `Quotes::Document` |
| Atributos personalizados | ver §4 |

**Variables en textos:** pasar de `{{cliente}}` a **Liquid** (ya en el Gemfile; los correos lo usan con drops en
`app/drops`): `{{ contacto.nombre }}`, `{{ contacto.atributos.giro }}`, `{{ cotizacion.vigencia }}`. Seguro (solo lo
que expone cada drop) y permite **mostrar un widget solo si el dato existe**.

## 4. Diccionario de datos

- `GET /quote_formats/fields`: campos por grupo (Cotización, Vendedor, Cliente, Organización, Oportunidad, Empresa,
  Partidas, Totales) con etiqueta, tipo y valor de ejemplo.
- Contactos: los atributos personalizados tienen definición (`custom_attribute_definitions`, `contact_attribute`)
  con tipo (fecha, moneda, lista, casilla…) → se formatean bien.
- Organización y oportunidad (`case_tickets`): tienen `custom_attributes` jsonb **sin definiciones** → solo llaves
  vistas en los datos, sin tipo, o crear sus definiciones.
- La cotización **no** tiene `custom_attributes`: si se quieren campos propios (pedido del cliente, lugar de
  entrega…), columna nueva y captura en `QuoteEditor.vue`.

## 5. Dibujarlo en el servidor (liga y PDF)

- `Quotes::LayoutRenderer`: recorre el árbol, un parcial por widget (`quotes/widgets/_text.html.erb`…), reutiliza los
  cálculos de `Quotes::Document` (totales, filas, imágenes dentro del PDF).
- **wkhtmltopdf** (WebKit viejo): sin flex ni grid → renglones y columnas **como tablas**. Encabezado y pie en cada hoja
  con `--header-html` / `--footer-html`.
- Alternativa: Chrome sin ventana (`grover`/`ferrum`): CSS moderno y PDF idéntico al navegador, pero Chrome en el
  servidor. Solo si el prototipo (fase 0) muestra que las tablas no alcanzan.

## 6. El editor

`QuoteBuilder.vue`:
- Panel izquierdo: widgets para arrastrar / opciones del widget escogido (Contenido · Estilo) / selector de campos.
- Hoja a la derecha: agregar renglón → número de columnas; barra del renglón (mover, duplicar, borrar); arrastrar
  widgets con `vuedraggable` 2.24 (ya instalado, Vue 2.7).
- Texto editable en la hoja (revisar si sirve ProseMirror `@chatwoot/prosemirror-schema`; si no, uno sencillo).
- Deshacer/rehacer (copias del árbol), aviso al salir sin guardar, botón «Ver PDF real».

**Decisión clave — quién dibuja la hoja al editar:**
- **a) Vue**, con los datos reales que da el servidor: se escoge y arrastra en la hoja como en Elementor; a cambio hay
  dos renderers (Vue y ERB) que deben verse igual → misma hoja de estilos, estilos limitados, specs que comparen.
- **b) El servidor** en el iframe con `data-id` por widget: un solo renderer, pero arrastrar en la hoja queda tosco y
  cada cambio espera al servidor.

Recomendación: **(a)**, con «Ver PDF real» como red.

## 7. Fases

| Fase | Qué sale | Estimado |
|---|---|---|
| 0. Prototipo | renglones/columnas en tablas con wkhtmltopdf (tablas largas, cortes de hoja, encabezado/pie) | 2–3 días |
| 1. Backend | modo del formato, `layout` + limpiador, renderer con 6–8 widgets, Liquid + drops, diccionario de campos, imágenes, specs | 1–1.5 sem |
| 2. Editor mínimo | renglones/columnas, arrastrar, panel de opciones, selector de campos, guardar y vista previa | 2 sem |
| 3. Datos completos | tabla de partidas configurable, atributos personalizados con formato, mostrar si hay dato | 1 sem |
| 4. Terminado | convertir desde bloques, plantillas de inicio, deshacer, encabezado/pie por hoja, i18n, guía de Dali (`config/assistant/guides/cotizaciones.md`) | 1 sem |

Total: ~5–6 semanas una persona (estimado sin medir).

## 8. Decisiones pendientes (antes de empezar)

1. Quién dibuja la hoja al editar: (a) Vue o (b) servidor. Recomendado: (a).
2. Motor del PDF: seguir con wkhtmltopdf (tablas) o pasar a Chrome.
3. Fuentes de datos de la primera versión: contacto con atributos, organización, oportunidad, catálogo. ¿La
   cotización necesita sus propios campos personalizados?
4. Libertad de estilo: pocas opciones controladas o casi todo libre como Elementor.

## 9. Pendiente relacionado: catálogo de campos (`Quotes::Fields`)

Propuesto el 2026-11-28 al agregar teléfono y correo del vendedor; el usuario lo dejó **pendiente**. Hoy cada campo
está escrito a mano en 4 lugares (`QuoteFormat::*_FIELDS`, las mismas listas en `QuoteFormats.vue`,
`Quotes::Document#client_rows`/`#seller_rows` y las traducciones). La idea: un catálogo único en el servidor
(`field 'seller.phone', group: :seller, type: :phone, value: ->(q) { … }`) del que salen las casillas del diseñador
(por API), la validación del formato, el valor formateado en el documento y las `{{variables}}`; con los atributos
personalizados de contacto agregados solos (`contact.attr.<clave>`). Organización y oportunidad necesitan antes
definiciones de atributos (`organization_attribute`, `opportunity_attribute` en `custom_attribute_definitions`); la
cotización, su propia columna `custom_attributes`. Es la misma pieza que el diccionario de datos de §4.
