# Plan · Vendedor de pedidos (traer Daiko a Kontrolya)

> Estado: **EN PAUSA**, solo plan (2026-12-16). Nada hecho. Cada etapa espera el sí del usuario.
> Nombre propuesto del agente listo: **«Vendedor de pedidos»** (otras opciones: «Levanta pedidos», «Toma de pedidos»). Falta que el usuario lo elija.

## 1. Qué es Daiko hoy

- **Dónde vive:**
  - código en `/home/chatwoot/daikov2/backend`; la versión vieja está en `/home/chatwoot/daiko`;
  - proceso pm2 `DaikoV2`, en el puerto 3031, servido como `daiko_dev_v2.wintook.com`;
  - scripts en `/root/daikoDR*.sh`.

  **Es de otros: no tocarlo ni reiniciarlo.**
- **Tecnología:** Node, Express, OpenAI, Redis (la memoria dura 24 h) y PostgreSQL (tabla `wintook.palabras_sinonimos`). Habla con CRM Zeus por su API.
- **Cómo se conecta:** con hooks de Chatwoot por bandeja. Sus settings son `api_url_base`, `api_access_token`, `almacen_id` y `contact_id`. Hoy atiende al menos una bandeja de una cuenta de producción.
- **Flujo, en `tools/chatwoot.js` › `procesarMensajeWebhook`:**
  1. Pasa audio a texto y lee la imagen o el Excel.
  2. Atiende sus comandos `/`.
  3. Atiende los asistentes de varios pasos: prospecto e imagen.
  4. Clasifica el mensaje con el clasificador (`services/clasificador_service.js` y `prompts/clasificador_prompt.js`).
  5. El ruteador (`services/router_service.js`) elige un prompt y sus herramientas para cada acción.
  6. Pasa a OpenAI con herramientas (`tools/openai_tools.js`); las llamadas a Zeus están en `utils/crm.js`.

### Capacidades (lo que vale la pena)

| # | Capacidad | Archivo de Daiko |
|---|---|---|
| 1 | Clasificador de 19 acciones con pre-clasificación por palabras y respaldo | `clasificador_service.js` |
| 2 | Limpieza del texto: unidades («1 kilo» → «1 KG»), singular y acentos | `utils/canonicalizacion_service.js` (paso 8) |
| 3 | Sinónimos por cuenta | `canonicalizacion_service.js` (paso 9) |
| 4 | Orden por parecido: el producto pesa 100, si arranca con él suma 50, y cada filtro pesa 10. Zeus los devuelve en orden alfabético | `utils/relevancia.js` |
| 5 | Búsqueda por clave (`=ABC123`) o por SKU con guiones | clasificador y `buscarProductos` |
| 6 | **Búsqueda guiada en código.** Con 2 a 5 candidatos pregunta por uso, calidad, estado y presentación hasta dejar uno. La IA solo interpreta respuestas que no vienen tal cual, sin ver claves ni precios. Hace como máximo 2 aclaraciones | `utils/busqueda_guiada.js` |
| 7 | Nota por partida: la elección del cliente más sus instrucciones | `utils/notas_partida.js` |
| 8 | Referencias: «el segundo», «ponme 3 del primero», «ese» | `services/referencia_service.js` |
| 9 | Varios carritos: crear, ver, asignar, cancelar, copiar entre carritos y observaciones | `crm.js` |
| 10 | PDF, crear orden, factura y seguimiento por folio | `crm.js` y `utils/pdf-make.js` |
| 11 | Lista de productos desde foto, Excel o audio, con encontrados y no encontrados | `utils/imagen_service.js` |
| 12 | Saldo, existencias y filtro «solo con existencia» | `consulta_directa_prompt.js` |
| 13 | Necesidad o asesoría: «qué necesito para pintar mi cuarto» | `prompts/necesidad_prompt.js` |
| 14 | Valores de un atributo: «qué marcas o tamaños tienes» | `prompts/atributo_prompt.js` |
| 15 | Modo vendedor: con `/cotizar`, el vendedor cotiza a nombre de un cliente y puede cambiarlo | `prompts/vendedor_prompt.js`, `utils/cambio_cliente.js` |
| 16 | Modo refacciones: vehículo, falla, sistema o número de parte. Busca en fuentes autorizadas y solo acepta lo que trae la liga real de dónde salió | `prompts/refacciones_prompt.js`, `utils/fuentes_externas_service.js` |
| 17 | Respuestas predefinidas redactadas con IA, horario, asesor y reiniciar | `chatwoot.js` |

### Problemas vistos (2026-12-16)

- **Seguridad:** el registro de pm2 (`/root/.pm2/logs/DaikoV2-out.log`) imprime los hooks con `api_access_token` en claro. Hay que avisar a quien lo mantiene.
- **Errores en el registro:**
  - «No hay productos normalizados válidos después del segundo filtro» se repite mucho: búsquedas que se quedan sin resultados;
  - errores 524, cuando Zeus tarda demasiado.
- **Mantenimiento:**
  - sin pruebas, salvo `test/tools/chatwoot.buscarPredefinidas.test.js`;
  - muchas reglas son listas fijas de palabras;
  - depende al 100 % de la API de Zeus, que se está absorbiendo en Kontrolya.

## 2. Qué ya tiene Kontrolya

- **Motor 2.0 (`app/services/motor2`):**
  - `Skills::QuoteCart`: la cuenta en el chat, con totales que calcula el código;
  - `Skills::Recommend`: 2 o 3 opciones;
  - `Skills::Quote`;
  - `MediaReader`: audio e imagen;
  - `Guided`: plática guiada;
  - handoff y respuestas predefinidas;
  - probador.
- **`Motor2::CatalogSearch`:** compara palabras, revisa hasta 2,000 productos y devuelve 5. **No sirve para catálogos grandes.**
- **Catálogo:**
  - `catalog_items` con listas de precios (`catalog_item_prices.price_list_id`, más el precio del Distribuidor);
  - impuestos y unidades;
  - sin existencias ni características.
- **Ventas:**
  - `quotes` con `order_status`: los Pedidos de Venta en ruta;
  - Repartos (`delivery_runs` y `delivery_stops`);
  - Cobranza (cartera y saldo);
  - Organizaciones.
- **Dali** cotiza a nombre de un cliente: equivale al modo vendedor de Daiko.
- **Zeus (`crm_*`)** tiene `crm_characteristics`, `crm_characteristic_values` y `crm_warehouses`: sirven de referencia para las características y las existencias.

## 3. Qué se queda, qué se mejora y qué se va

**Se queda, como capacidad general del motor y sin nombres de clientes ni de giros:**
- las capacidades 2 a 8, 11, 12, 13 y 14;
- la 16 como habilidad opcional de «fuentes externas autorizadas»: la empresa da de alta sus dominios, nada fijo en el código.

**Se mejora con Kontrolya:**
- **Precio:** el de la lista de precios del cliente, de su organización o del Distribuidor.
- **Crédito:** se revisan saldo vencido y límite antes de confirmar. La empresa elige si el agente solo avisa, si el pedido pasa a revisión o si lo manda a Cobranza.
- **Confirmación:** resumen con totales hechos por el código. Al confirmar se crea el pedido en Pedidos, se le avisa al responsable y se puede mandar a Repartos.
- **Recompra:** «lo mismo de la vez pasada».
- **Complementos:** como máximo uno por pedido.
- **Faltantes:** se ofrece un sustituto o queda como pendiente.
- **Reglas de la empresa:** pedido mínimo, envío, horario de corte y zonas.
- **Seguimiento:** «¿dónde va mi pedido?» se contesta con el estado del pedido o del reparto.
- **Pedido del vendedor:** se levanta con Dali, no con comandos `/`.
- **Informes:** pedidos, ticket promedio, conversión y **productos buscados que no se tienen**, que sirven para compras.
- **Lo de siempre:** guía y herramientas en Dali, pieza en el Constructor, lección en Mi capacitación y su `news:`.

**Se va:**
- Telegram;
- los comandos `/`;
- el servidor aparte y Redis;
- el clasificador de 19 acciones, porque el Motor 2.0 ya entiende la intención;
- el asistente de prospecto (lo hace Atención a prospectos);
- el prompt fijo de refaccionaria (pasa a ser un giro o una configuración).

## 4. Etapas

| Etapa | Contenido | Tamaño |
|---|---|---|
| **V1 Buscador** | Tabla de sinónimos por cuenta con su pantalla en Catálogos, limpieza del texto, orden por parecido, clave/SKU y paginación. Reemplaza a `Motor2::CatalogSearch` y lo usan Dali, Recomendar y Cotizar. Necesita índice (trigram o búsqueda de texto en PostgreSQL) para 50 mil productos | Grande |
| **V2 Agente** | Función `orders` en `motor2/functions`, con carrito, notas por partida, referencias en código, precio de su lista, resumen, confirmación y pedido en Pedidos. Agente listo nuevo, **apagado por omisión** | Grande |
| **V3 Guiada** | Características por producto en el Catálogo (tabla y pantalla), búsqueda guiada en código y «qué marcas o tamaños tienes» | Mediano |
| **V4 Listas** | Pedido desde foto, Excel o audio, con encontrados y no encontrados | Mediano |
| **V5 Crédito y existencias** | Saldo y límite desde Cobranza. Las existencias según la decisión 2 | Mediano |
| **V6 Extras** | Recompra, complementos, faltantes, seguimiento, fuentes externas de números de parte e informes | Mediano |

**En todas las etapas:**
- specs antes y después;
- probador;
- respaldos `_AAAAMMDD`;
- `eager_load!`;
- guía de Dali y pieza del Constructor;
- lección y `news:` en `config/academy/modules.yml`;
- registro en `Capacidades-y-Giros.md`;
- una rama por día.

## 5. Decisiones pendientes del usuario

1. Nombre del agente.
2. Existencias: ¿tabla propia en Kontrolya (almacén × producto × cantidad) o un conector al sistema de cada empresa?
3. Cuentas que hoy usan Daiko con Zeus: ¿pasan al agente nuevo o Daiko sigue hasta que se retire Zeus? Hay que verlo con Luis.
4. Avisar de la llave de Zeus que aparece en el registro de Daiko.
5. ¿La V1 empieza antes o después del P2 de licencias y de las tablas de módulos del análisis de la base?
