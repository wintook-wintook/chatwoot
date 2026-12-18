---
key: venta_de_unidades
title: Venta de unidades (inventario de autos, lotes, casas o maquinaria)
areas: [sales]
keywords: [donde quedaron los tipos de unidad, donde estan los tipos de unidad, tambien le dicen, sinonimos, troca, agente de unidades, venta de unidades, inventario de unidades, inventario, unidades, unidad, autos, auto, seminuevos, carros, camionetas, lotes, lote, terrenos, terreno, casas, casa, departamentos, propiedades, propiedad, inmobiliaria, lotificadora, desarrollo, maquinaria, tipos de unidad, tipo de unidad, plantilla, disponible, apartado, apartada, vendido, vendida, no disponible, fotos, portada, consignacion, dueño, kilometraje, prueba de manejo, recorrido, importar inventario, exportar inventario, csv, excel, xlsx, mi inventario en excel, subir mi excel, agregar inventario de autos, inventario de autos, configurar inventario, cargar inventario, columnas del archivo, unidades en blanco, dias en inventario]
pages: [unit_inventory, unit_types, business_modules]
sources: [app/javascript/dashboard/views/unitSales/*.vue, app/controllers/api/v1/accounts/unit_types_controller.rb, app/controllers/api/v1/accounts/inventory_units_controller.rb, app/services/unit_sales/*.rb, app/models/inventory_unit.rb, app/models/unit_type.rb, app/javascript/dashboard/i18n/locale/es/unitSales.json, config/kontrolya/modules.yml]
reviewed: 2026-12-17
---
## Para qué sirve
Para las empresas que venden piezas únicas: un auto seminuevo, un lote, una casa o una máquina se vende **una sola vez** y luego deja de ofrecerse. Aquí está el inventario de lo que tienes a la venta, con sus datos, fotos y estado. Es distinto del Catálogo de productos (lo que se vende muchas veces).

## Dónde está
Es el módulo «Venta de unidades» (Ajustes › Tu empresa › Módulos, [[business_modules]]). En las cuentas que ya existían viene apagado; el Administrador lo prende. Al apagarlo se ocultan sus opciones y no se borra nada.
- Catálogos › Casos y servicio › «Tipos de unidad» ([[unit_types]]): qué vendes y sus campos.
- Ventas › «Inventario de unidades» ([[unit_inventory]]): las unidades. Si solo tienes un tipo, la pantalla dice su nombre (por ejemplo «Autos»).

## Cómo se hace
### Tengo mi inventario en un Excel: los 4 pasos
1. Prende el módulo «Venta de unidades» en Ajustes › Tu empresa › Módulos ([[business_modules]]); lo hace el Administrador.
2. Agrega tu tipo de unidad (por ejemplo la plantilla **Autos**) en Catálogos › Casos y servicio › Tipos de unidad ([[unit_types]]).
3. Ventas › Inventario de unidades ([[unit_inventory]]) › «Importar / exportar»: sube tu Excel tal cual, revisa qué es cada columna y pulsa «Importar».
4. Si quieres que un agente de IA las ofrezca, en tu agente de Atención a prospectos marca «Inventario de unidades» en «Qué sabe».
No se usa el Centro de ayuda: ese es para artículos.

### 1. Tipos de unidad (primero)
1. Catálogos › Casos y servicio › Tipos de unidad ([[unit_types]]) › en «Plantillas», «Agregar» la que vendas: **Autos** (seminuevos), **Lotes**, **Propiedades** (casas, departamentos, locales) o **Equipos** (maquinaria). Puedes agregar varias.
2. Cada tipo tiene sus palabras: cómo se llama (Auto / Autos), su clave (Núm. de inventario, Manzana y lote), la visita (Prueba de manejo, Recorrido) y dónde está (Sucursal, Ubicación). Con «Editar» las cambias.
3. Sus **campos** (Marca, Año, Kilometraje, m², Recámaras…) tienen tipo: **Número** (permite buscar por rangos: del 2020 para arriba, de 100 a 200 m²), **Lista** (opciones fijas, como Automática / Manual), **Texto** o **Fecha**. «Agregar campo» para los tuyos.
4. «En el título»: los campos marcados arman solos el nombre de la unidad («Kia Forte 2021 Gris plata Automática», «Los Encinos Mz 3 Lote 14 160 m²»). «Antes» y «Después» ponen el texto que acompaña al valor («Mz», «m²»).
5. «También le dicen»: cómo le puede decir el cliente al tipo (carros, coches) y, en cada campo de texto o lista, a sus valores («Pick up = troca, picop; SUV = camioneta»). El agente de Atención a prospectos los entiende. Las plantillas ya traen los más comunes.
6. Un campo no puede llamarse igual que las columnas de siempre (Clave, Título, Estado, Precio, Moneda, Liga mapa, Descripción ni el «dónde está» del tipo).

### 2. Dar de alta unidades
1. Ventas › Inventario de unidades › «Nueva unidad». Con varios tipos, eliges cuál.
2. Llena su clave, estado, precio (MXN o USD), sus campos, dónde está, la liga de Google Maps, la fecha de alta y, si la vendes a consignación, el **dueño** (un contacto).
3. El título se arma solo; si escribes uno, ese gana.
4. Al guardar se queda abierta para agregar **fotos** (PNG, JPG o WEBP, hasta 10 MB, máximo 30). «Hacer portada» elige la que se ve en el inventario; si no eliges, es la primera.

### 3. Muchas a la vez: Importar / exportar (Excel o CSV)
1. Inventario de unidades › «Importar / exportar» › elige el tipo. Si ya tienes tu inventario en Excel (.xlsx), súbelo tal cual. Si no, «Descargar Excel» trae tus unidades o, si no tienes, las columnas de ese tipo para llenarlas.
2. Al elegir el archivo, **antes de guardar** ves cada columna, un ejemplo de sus datos y dónde se guarda. Reconoce los títulos aunque cambien un poco (NO. = Clave, «Transimisión» = Transmisión, MODELO con años = Año). Si una no es la correcta o dice «No importar», elige dónde va. En amarillo avisa cuando los datos no cuadran (por ejemplo, TIPO con Escape o Journey: elige Submarca).
3. Abajo dice cuántas entrarían nuevas, cuántas se actualizarían y los renglones con error. Pulsa «Importar … unidades».
- Puedes quitar las columnas que no uses. Los renglones vacíos o con solo la clave no se importan: no crean unidades en blanco.
- Con **Clave**, si ya existe se actualiza (lo vacío no cambia lo que tenía); sin clave se crea una nueva. Estado: disponible, apartado, vendido o no disponible; vacío = disponible.
- También lee CSV, separado con coma, punto y coma o tabulador. Los Excel de antes (.xls) hay que guardarlos como .xlsx. Hasta 5,000 renglones por archivo; de un Excel con varias hojas lee la primera.

### 4. El día a día
- Pestañas por estado con cuántas hay: **Disponibles** (las únicas que se ofrecen), **Apartados**, **Vendidos**, **No disponibles** y Todos.
- Busca por título, clave o ubicación; filtra por precio y, con un tipo elegido, «Más filtros» por sus campos (año desde/hasta, color que contiene «gris», transmisión…).
- Ordena por más recientes, más días en inventario, más baratos o más caros. Cada tarjeta dice sus **días en inventario**.
- Al marcarla **Vendido**, guarda la fecha de venta; si la regresas a otro estado, se quita.
- «Borrar unidad» solo para errores: si se vendió, márcala como vendida.

## El agente de Atención a prospectos
En el agente, paso «Qué sabe» (con «Ver todos los ajustes» si lo estás creando), marca «Inventario de unidades»: dice cuántas tienes disponibles y queda también en «Precios y cotización». Si además vende productos del Catálogo o de una hoja, ofrece los dos. Los Agentes a medida no lo usan. Busca solo las disponibles como un vendedor: rangos, «el más barato», «ver más», sinónimos, lo más parecido si no hay lo exacto, y avisa si una ya se vendió. En «Precios y cotización» › «Cómo ofrece» decides cuántas opciones da, si da el precio, las fotos y qué hace si no hay. La cita puede ser «Ver la unidad» (la prueba de manejo o el recorrido). Detalle en [[agentes_atencion_prospectos]].

## Quién puede
Ve el inventario quien tiene acceso a Ventas; da de alta, edita, importa y cambia tipos quien tiene Ventas en «Todo» (el Administrador siempre). Los distribuidores no lo ven.

## Lo que todavía no hace
- Ligar la unidad a la oportunidad o a la visita, el apartado con depósito y vigencia, la ficha para mandar por WhatsApp, financiamiento y comisiones vienen después.
- Las fotos no se cargan desde el Excel; se suben en cada unidad.

## Preguntas frecuentes
- **No veo Inventario de unidades:** el módulo «Venta de unidades» está apagado; el Administrador lo prende en Ajustes › Tu empresa › Módulos.
- **¿Dónde quedaron los tipos de unidad?** Desde 2026-12-09 están en Catálogos › Casos y servicio › «Tipos de unidad» ([[unit_types]]); antes estaban en Catálogos › Ventas. No son los «Tipos de caso».
- **Me dice «Primero agrega un tipo de unidad»:** ve a Catálogos › Casos y servicio › Tipos de unidad ([[unit_types]]) y agrega una plantilla.
- **Un renglón no entró:** revisa el error de ese renglón (estado mal escrito, precio que no es número o una clave que es de otro tipo).
- **Me quedaron unidades en blanco de una importación de antes:** bórralas con «Borrar unidad» y vuelve a subir el archivo; desde 2026-12-17 ya no se crean.
- **Mi agente no encuentra mis autos:** revisa que en «Qué sabe» tenga marcado «Inventario de unidades» y que las unidades estén en Disponible.
