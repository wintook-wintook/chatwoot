---
key: catalogo_productos
title: Catálogo de productos y servicios
areas: [sales, service]
keywords: [subir productos, importar productos, mis productos en un excel, excel, csv, subir catalogo, no catalogado, no catalogados, convertir a catalogado, catalogados, precio variable, precio fijo, precio_variable, moneda, monedas, catalogo de monedas, dolares, usd, kit, kits, componentes, juego, paquete de productos, lista de precios, listas de precios, mayoreo, precio por lista, por catalogar, catalogar, ieps, impuestos adicionales, estatus, de baja, suspendido, ventas suspendidas, compras suspendidas, inventariable, unidad de compra, contenido, peso, notas internas, nombre repetido, catalogo, productos, producto, servicios, servicio, refaccion, refacciones, precio, precio de venta, costo, margen, clave, sku, categoria, subcategoria, categorias, unidad, unidades de medida, impuesto, impuestos, iva, iva 16, iva 8, frontera, iva 0, exento, impuesto por omision, precio con iva, precio incluye iva, duracion, duracion del servicio, minutos, retencion, retenciones, retencion de iva, retencion de isr, isr, resico, fletes, persona moral, clave sat, parametros, moneda, importar, exportar, csv, lista de precios, desactivar, inactivo, alta de producto, borrar producto, eliminar producto, catalogos para productos y servicios, precio de lista, lista predeterminada, el precio ya incluye el impuesto, compra y peso, contenido de la unidad de compra, peso por unidad, componentes del kit]
pages: [catalog, product_catalogs, quotes, contracts]
sources: [app/services/catalog_items/csv_fields.rb, app/services/catalog_items/csv_row.rb, app/services/catalog_items/csv_import.rb, app/javascript/dashboard/views/gestorTickets/catalog/ProductCatalogs.vue, app/services/catalog_currencies.rb, app/services/catalog_price_lists.rb, app/models/concerns/catalog_item_zeus.rb, app/models/catalog_item_component.rb, app/models/catalog_item_price.rb, app/services/catalog_items/zeus_parts.rb, app/javascript/dashboard/views/gestorTickets/catalog/*.vue, app/javascript/dashboard/api/catalogItems.js, app/controllers/api/v1/accounts/catalog_items_controller.rb, app/controllers/api/v1/accounts/catalog_parameters_controller.rb, app/models/catalog_item.rb, app/models/concerns/catalog_item_parameters.rb, app/models/catalog_category.rb, app/models/catalog_unit.rb, app/models/tax_rate.rb, app/services/catalog_parameters.rb, app/services/quotes/withholdings.rb]
reviewed: 2026-12-09
---
## Para qué sirve
El catálogo es la lista de lo que vende tu empresa (productos y servicios) y de las refacciones que usa el técnico, con su precio. Se da de alta una vez y se usa en las cotizaciones, las órdenes de trabajo y los contratos.

## Dónde está
- Catálogos › Productos y servicios ([[catalog]]; la pantalla se llama «Catálogo de productos y servicios»): la lista de productos. Sus subcatálogos están aparte, en Catálogos › Ventas › Catálogos para productos y servicios ([[product_catalogs]]): a la izquierda «Categorías», «Unidades de medida», «Impuestos», «Retenciones», «Listas de precios» (Mayoreo, Distribuidor…) y «Monedas» (el mismo catálogo de CRM Zeus y de la organización); a la derecha el elegido.
- Arriba hay una búsqueda («Buscar por nombre o clave») y tres filtros: «Inventariable» («Inventariables y no», «Inventariables» o «No inventariables»), categoría («Todas las categorías» o una de la lista; una categoría incluye sus subcategorías) y estado («Activos», «Inactivos» o «Todos»). Por omisión se ven solo los activos. Junto a la búsqueda están las pestañas «Catalogados» y «No catalogados (N)»: en la segunda, los que se dieron de alta desde una cotización y nadie ha convertido.
- La lista tiene las columnas «Clave», «Nombre», «Inventariable», «Categoría», «Unidad», «Precio», «Costo» y «Activo», ordenada por nombre y de 50 en 50 (flechas abajo para cambiar de página). En «Activo» sale una palomita si está activo y, si no, su estatus («De baja», «Ventas suspendidas»…). Junto al nombre sale la marca «Kit» y, en «No catalogados», el botón «Convertir a catalogado». Los inactivos se ven más tenues.

## Cómo se hace
### Dar de alta un producto o servicio
1. Entra a Catálogos › Productos y servicios.
2. Pulsa «Producto o servicio».
3. El formulario tiene cuatro pestañas, de lo más usado a lo menos: «General», «Impuestos», «Compra y peso» y «Kit». En «General» escribe el «Nombre» (obligatorio; no se puede repetir, sin importar mayúsculas). La «Clave» es opcional, sirve para buscar e importar y no se puede repetir. Debajo va la «Descripción» (la ve el cliente).
4. Marca «Inventariable» si es un producto o refacción que se guarda en almacén; sin marcar es un servicio (como en CRM Zeus, ya no se elige «Tipo»: Kontrolya lo pone solo). Elige la «Unidad» y la «Categoría» de sus listas (se dan de alta en Catálogos › Catálogos para productos y servicios).
5. En «Precio por lista», el primer renglón es la lista predeterminada («Precio de lista»): su precio y su moneda son el precio del producto (el que usan cotizaciones, contratos y Dali) y es obligatorio. Con «Agregar precio» le das precio en otras listas. Marca «El precio ya incluye el impuesto» solo si tu precio es con IVA (viene sin marcar): al cotizar se separa el impuesto para que el total sea ese precio. Marca «Precio variable» si el vendedor puede cambiarle el precio en la cotización (viene sin marcar: precio fijo; solo quien tiene «Cambiar precios» en su rol, como el Administrador o el Supervisor, puede cambiarlo). En Importar/Exportar CSV va en la columna «precio_variable» (si/no), para cambiar muchos a la vez.
6. Junto a «Inventariable», si no está marcado, sale «Duración (min)» (si «Atención a clientes» agenda citas de servicio, la cita ocupa ese tiempo). Abajo, en «General»: la «Foto», el «Estatus» (viene en «Activo») y al final «Notas internas» (solo las ve el equipo).
7. En «Impuestos»: el «Impuesto» (deja «Por omisión (…)» o elige otro, por ejemplo IVA 0 % o Exento), los «Impuestos adicionales» (como IEPS), las «Retenciones» (se restan en la cotización cuando está marcado «Aplicar retenciones»: viene marcado si la organización del cliente tiene «Retiene impuestos») y la «Clave SAT». En «Compra y peso»: el «Costo» (opcional, para ver el margen), la unidad de compra, su contenido y el peso.
8. Pulsa «Guardar».

### Cambiar un precio o un dato
1. Haz clic en el renglón del producto: se abre «Editar producto o servicio».
2. Cambia el precio de la lista predeterminada en «General» (o lo que necesites) y pulsa «Guardar».
3. Los contratos que tienen marcado «Usar el precio del producto» se actualizan solos. Las cotizaciones ya hechas no cambian: guardan el precio con el que se cotizó.

### Categorías, unidades, impuestos y retenciones (Catálogos › Catálogos para productos y servicios)
1. Entra a Catálogos › Catálogos para productos y servicios y elige a la izquierda «Categorías», «Unidades de medida», «Impuestos» o «Retenciones»; cada renglón dice cuántos productos lo usan.
2. «Agregar» da de alta uno nuevo en el mismo bloque. En una categoría, «+ Subcategoría» agrega una debajo (solo un nivel: Refacciones › Frenos).
3. El lápiz lo cambia en el mismo renglón; «Guardar» o «Cancelar». Si cambias el nombre de una categoría o la abreviatura de una unidad, los productos que la usan se actualizan solos.
4. El bote lo borra, y solo aparece si nadie lo usa. Lo que está en uso tiene «Desactivar»: ya no se ofrece al elegir, pero los productos que lo tienen lo conservan. «Activar» lo regresa.
5. En «Impuestos», el círculo marca el de por omisión (solo hay uno): lo usan los productos sin impuesto propio y las partidas que no son del catálogo. Al principio vienen IVA 16 %, IVA 8 % (frontera), IVA 0 % y Exento; el marcado es el que tu cuenta ya usaba. El de por omisión no se puede desactivar ni borrar: primero marca otro.
6. En «Retenciones» vienen Ret. IVA 10.67 % (dos terceras partes del IVA, para servicios profesionales y arrendamiento), Ret. ISR 10 %, Ret. ISR RESICO 1.25 % y Ret. IVA fletes 4 %. Se agregan otras con «Agregar» (nombre y porcentaje, hasta 4 decimales). Una retención no puede ser el impuesto por omisión.
7. En «Unidades de medida» cada una tiene nombre, abreviatura (la que sale en cotizaciones y órdenes) y clave SAT opcional. Vienen Pieza, Servicio, Hora, Día, Kilogramo, Metro, Litro, Caja, Juego y Paquete.
8. Las categorías y unidades que ya estaban escritas en tus productos pasaron solas a estas listas la primera vez que se abrió el catálogo.

### Estatus: suspender o dar de baja
1. Abre el producto y, en «General», cambia el «Estatus»: «Activo», «Compras suspendidas», «Ventas suspendidas», «Suspendido» o «De baja».
2. Si no es «Activo» salen «Suspendido desde» y «Motivo» (opcionales). Al regresarlo a «Activo» se borran.
3. Se cotiza lo «Activo» y lo que tiene solo las compras suspendidas. Con ventas suspendidas, suspendido o de baja ya no sale al buscar en las partidas de una cotización ni lo ofrecen Dali ni los agentes. «De baja» además lo pasa a los inactivos.

### Precios por lista (Catálogos › Catálogos para productos y servicios › «Listas de precios»)
1. En Catálogos › Catálogos para productos y servicios › «Listas de precios» da de alta las listas (por ejemplo Mayoreo, Distribuidor). Las cambia el Administrador. Son las mismas listas de CRM Zeus.
2. Abre un producto y, en «General» › «Precio por lista», agrega un renglón por lista con «Agregar precio»: elige la lista, escribe su precio y su moneda; la ✕ lo quita (la predeterminada no se quita). Puede tener varias listas, un precio por lista. Sin precio en una lista usa el de la predeterminada. Cada cuenta tiene su lista predeterminada; si no tenía, se creó «Precio de lista» con el precio que ya tenía cada producto. Si ya usa todas, «Dar de alta otra lista» te lleva a Catálogos › Catálogos para productos y servicios › «Listas de precios».
3. En la cotización se elige la «Lista de precios»: las partidas del catálogo toman el precio de esa lista (o el de venta si el producto no tiene precio en ella). Si cambias la lista, las partidas del catálogo se vuelven a poner con el precio de la nueva.
4. Si el producto tiene marcado «El precio ya incluye el impuesto», el precio de la lista también se toma con impuesto incluido.
5. Junto a cada precio de lista hay una moneda: «Igual» usa la del producto, o elige otra (por ejemplo la lista de exportación en USD).

### Monedas (Catálogos › Catálogos para productos y servicios › «Monedas»)
1. Es el catálogo de monedas de CRM Zeus: nombre, clave ISO (MXN, USD…), símbolo, importe con letra, si es la local, tipo de cambio fijo y cuál es la predeterminada. Lo cambia el Administrador; también está en Catálogos › Catálogos para organización.
2. Una cuenta sin monedas recibe sola la suya (Peso mexicano · MXN, local y predeterminada).
3. En el producto solo se pueden elegir las que tienen clave ISO: sin ella la cotización no sabe en qué moneda va.
4. El «tipo de cambio fijo» (cuántos de la moneda local vale una de esa moneda, por ejemplo USD 17.50) se captura a mano aquí. Las cotizaciones nuevas lo toman para convertir los productos que están en otra moneda; en cada cotización se puede ajustar (guía cotizaciones).

### Impuestos adicionales (IEPS…)
1. En la pestaña «Impuestos», debajo del «Impuesto», está «Impuestos adicionales»: marca los que se suman al principal (por ejemplo IEPS 8 %). Primero dalos de alta en Catálogos › Catálogos para productos y servicios › «Impuestos».
2. Todos se calculan sobre el importe neto de la partida, igual que en CRM Zeus. En la cotización la columna «Imp.» muestra el principal y debajo «+ IEPS 8 %»; en el PDF y la liga del cliente cada impuesto sale en su propio renglón de totales.

### Kits (productos que se venden juntos)
1. Abre el producto y, en la pestaña «Kit», marca «Es un kit».
2. Busca cada producto que lleva en «Buscar un producto para agregarlo al kit…» y pon su «Cantidad por kit». «Se puede cambiar» deja cambiar ese componente por otro al cotizar; «Cantidad editable» deja cambiar sus unidades.
3. Pulsa «Guardar». Un kit no puede llevar otro kit, ni un producto que ya es componente puede volverse kit.
4. Al cotizarlo sale una sola partida con el precio del kit y, debajo, «Incluye:» con sus componentes (sin precio) multiplicados por la cantidad del kit. En el PDF y la liga del cliente también sale desglosado.

### Compra y peso
En la pestaña «Compra y peso»: el «Costo» (opcional; solo con «Ver montos»), la «Unidad de compra» (cómo lo compras: caja, rollo…), su «Contenido de la unidad de compra» (una caja con 12 piezas = 12) y el «Peso por unidad (kg)». Son datos de referencia que también usa la sincronización con el sistema administrativo. «Inventariable» ya no está aquí: va en «General», junto a «Duración (min)».

### No catalogados
1. Lo que se cotiza y no está en el catálogo se graba en el mismo catálogo como «No catalogado»: en la cotización, ⋮ junto a «Buscar en el catálogo…» › «Nuevo no catalogado» (guía cotizaciones). Se crea con ese nombre (si ya había uno con ese nombre, se usa ese) y ya se puede encontrar en la búsqueda de otras cotizaciones, con la marca «No catalogado». Su precio siempre se puede cambiar en la cotización.
2. En el catálogo, arriba están las pestañas «Catalogados» y «No catalogados (N)». En «No catalogados», quien edita el catálogo pulsa «Convertir a catalogado» en el renglón (o abre el producto, revisa sus datos y pulsa «Convertir a catalogado»). Es el mismo producto: pasa a «Catalogados» (y de ahí, cuando se conecte, al sistema administrativo).
3. También se convierte desde la cotización: ⋮ › «Convertir a catalogado» y eliges la partida (toma el precio de la partida).
### Importar o exportar la lista
1. «Exportar» descarga el catálogo completo (activos e inactivos) en un archivo CSV, con las mismas columnas que acepta «Importar»: exporta, corrige en Excel y vuelve a importar.
2. Columnas (sin acentos, en el orden del formulario): clave, nombre, descripcion, inventariable (si/no), unidad, categoria, duracion_min, estatus (activo, baja, compras_suspendidas, ventas_suspendidas, suspendido), fecha_suspension, motivo_suspension, notas, precio y moneda (los de la lista predeterminada), precio_con_impuesto (si/no), una columna «precio <lista>» por cada otra lista de precios (por ejemplo «precio Mayoreo»), impuesto, impuestos_adicionales y retenciones (por nombre o %, separados por «;»), clave_sat, costo (solo con «Ver montos»), unidad_compra, contenido_unidad_compra, peso_unidad y componentes («FIL-01 x2; ACE-5 x1»: lo deja como kit).
3. Si el renglón ya existe (por clave o, si no tiene clave, por nombre) se actualiza; si no, se crea. Lo vacío (o la columna que no viene) deja lo que tenía. Al terminar dice cuántos nuevos y actualizados y cada renglón con error y por qué; los buenos se guardan.
4. Los archivos viejos siguen sirviendo: «tipo» (producto, servicio, refaccion) se toma como inventariable o no, y «activo» (si/no) como estatus activo o baja.
5. En «categoria» escribe «Categoría › Subcategoría» (o con >). La categoría o unidad que no exista en Catálogos › Catálogos para productos y servicios se crea. Un impuesto adicional o un componente que no exista marca error en ese renglón.

### Dejar de usar un producto
1. Abre el producto y en «Estatus» elige «De baja».
2. Pulsa «Guardar». Los productos no se borran (no hay botón de borrar): se dan de baja, para conservar la historia. Para volver a verlos usa el filtro «Inactivos».

## Límites
- No se pueden borrar productos, solo desactivar.
- Al importar, una celda vacía no borra el dato: para quitar algo, hazlo desde el formulario.
- El nombre no se puede repetir: si en el CSV pones una clave nueva con un nombre que ya existe, esa fila marca error.
- En el CSV la «moneda» va con su clave (MXN, USD); si esa moneda no está en el catálogo, se crea.
- En el CSV los componentes de un kit van en «componentes»; el componente debe existir en el catálogo (por clave o nombre) y un kit no puede llevar otro kit.
- La columna «precio <lista>» lleva el nombre de la lista de precios (sin importar mayúsculas) y su precio toma la moneda del producto. Una columna de una lista que no existe se ignora: las listas se dan de alta en Catálogos › Catálogos para productos y servicios › «Listas de precios», no desde el CSV.
- Al importar «componentes» se reemplazan los que tenía el kit.
- Un kit no puede llevar otro kit.

## Dudas frecuentes
- ¿Cómo lo uso en una cotización? En las partidas escribe en «Buscar en el catálogo…» y elige el producto: llega con su nombre, unidad, precio e impuesto. El precio solo se cambia si el producto tiene «Precio variable» o tu rol tiene «Cambiar precios»; si el producto está en otra moneda, entra convertido con el tipo de cambio. Ver [[cotizaciones]].
- ¿Dónde cambio el IVA de las cotizaciones? En Catálogos › Catálogos para productos y servicios › «Impuestos»: el marcado es el de por omisión. Ya no está en Parámetros de ventas.
- ¿Cuándo se aplican las retenciones? Cuando la organización del cliente tiene marcado «Retiene impuestos» en su ficha. En la cotización se puede cambiar con «Aplicar retenciones».
- Las cotizaciones y contratos que ya existen no cambian al mover una lista: guardan su propio impuesto y unidad.
- ¿Y en un contrato? En el contrato elige el producto en «Del catálogo (opcional)» y marca «Usar el precio del producto». Desmárcala para darle a ese cliente un precio especial.
- ¿Puedo cotizar algo que no está en el catálogo? Sí: en la cotización, ⋮ junto a la búsqueda › «Nuevo no catalogado». Queda en el catálogo como «No catalogado» y después se convierte a catalogado.
- ¿Por qué no veo la columna Costo? Solo la ve quien tiene el permiso «Ver montos» (tampoco sale en el formulario ni en el archivo exportado).
- Solo los productos activos y sin ventas suspendidas salen al buscar en las cotizaciones.
- ¿El kit descuenta sus componentes del almacén? Todavía no hay inventario: el desglose sirve para que el cliente vea qué incluye.
- No hay productos: sale «Todavía no hay productos ni servicios. Agrega el primero o importa tu lista.»

## Quién puede
Lo consulta y lo exporta cualquiera con acceso a Ventas o a Servicio (el técnico busca refacciones). Dar de alta, editar e importar solo lo hace quien tiene Ventas en «Todo» (por ejemplo el Administrador y el Supervisor); los demás no ven los botones «Producto o servicio» ni «Importar» y al hacer clic en un renglón no se abre nada. «Convertir a catalogado» también es de quien edita el catálogo, pero dar de alta un «No catalogado» desde una cotización lo hace quien puede cotizar. Las listas de precios las da de alta el Administrador. El costo solo lo ve y lo cambia quien tiene «Ver montos».
