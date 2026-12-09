---
key: venta_de_unidades
title: Venta de unidades (inventario de autos, lotes, casas o maquinaria)
areas: [sales]
keywords: [donde quedaron los tipos de unidad, donde estan los tipos de unidad, tambien le dicen, sinonimos, troca, agente de unidades, venta de unidades, inventario de unidades, inventario, unidades, unidad, autos, auto, seminuevos, carros, camionetas, lotes, lote, terrenos, terreno, casas, casa, departamentos, propiedades, propiedad, inmobiliaria, lotificadora, desarrollo, maquinaria, tipos de unidad, tipo de unidad, plantilla, disponible, apartado, apartada, vendido, vendida, no disponible, fotos, portada, consignacion, dueño, kilometraje, prueba de manejo, recorrido, importar inventario, exportar inventario, csv, excel, dias en inventario]
pages: [unit_inventory, unit_types, business_modules]
sources: [app/javascript/dashboard/views/unitSales/*.vue, app/controllers/api/v1/accounts/unit_types_controller.rb, app/controllers/api/v1/accounts/inventory_units_controller.rb, app/services/unit_sales/*.rb, app/models/inventory_unit.rb, app/models/unit_type.rb, app/javascript/dashboard/i18n/locale/es/unitSales.json, config/kontrolya/modules.yml]
reviewed: 2026-12-09
---
## Para qué sirve
Para las empresas que venden piezas únicas: un auto seminuevo, un lote, una casa o una máquina se vende **una sola vez** y luego deja de ofrecerse. Aquí está el inventario de lo que tienes a la venta, con sus datos, fotos y estado. Es distinto del Catálogo de productos (lo que se vende muchas veces).

## Dónde está
Es el módulo «Venta de unidades» (Ajustes › Tu empresa › Módulos, [[business_modules]]). En las cuentas que ya existían viene apagado; el Administrador lo prende. Al apagarlo se ocultan sus opciones y no se borra nada.
- Catálogos › Casos y servicio › «Tipos de unidad» ([[unit_types]]): qué vendes y sus campos.
- Ventas › «Inventario de unidades» ([[unit_inventory]]): las unidades. Si solo tienes un tipo, la pantalla dice su nombre (por ejemplo «Autos»).

## Cómo se hace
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

### 3. Muchas a la vez: Importar / exportar (CSV)
1. Inventario de unidades › «Importar / exportar» › elige el tipo › «Descargar CSV»: trae tus unidades o, si no tienes, la plantilla con las columnas de ese tipo.
2. Llénalo en Excel y guárdalo como CSV. Las columnas son Clave, Título, Estado, Precio, Moneda, el «dónde está» del tipo, Liga mapa, Descripción y una por cada campo.
3. «Importar»: con **Clave**, si ya existe se actualiza; sin clave se crea una nueva. Lo vacío no cambia lo que tenía. Estado: disponible, apartado, vendido o no disponible.
4. Te dice cuántas nuevas y actualizadas, y el renglón de cada error (los buenos sí se guardan).

### 4. El día a día
- Pestañas por estado con cuántas hay: **Disponibles** (las únicas que se ofrecen), **Apartados**, **Vendidos**, **No disponibles** y Todos.
- Busca por título, clave o ubicación; filtra por precio y, con un tipo elegido, «Más filtros» por sus campos (año desde/hasta, color que contiene «gris», transmisión…).
- Ordena por más recientes, más días en inventario, más baratos o más caros. Cada tarjeta dice sus **días en inventario**.
- Al marcarla **Vendido**, guarda la fecha de venta; si la regresas a otro estado, se quita.
- «Borrar unidad» solo para errores: si se vendió, márcala como vendida.

## El agente de Atención a prospectos
En el agente, paso «Qué sabe», elige «En mi Inventario de unidades» (o «También ofrece mi Inventario de unidades» si vendes además productos del Catálogo). Busca solo las disponibles como un vendedor: rangos, «el más barato», «ver más», sinónimos, lo más parecido si no hay lo exacto, y avisa si una ya se vendió. En «Cómo ofrece» decides cuántas opciones da, si da el precio, las fotos y qué hace si no hay. La cita puede ser «Ver la unidad» (la prueba de manejo o el recorrido). Detalle en [[agentes_atencion_prospectos]].

## Quién puede
Ve el inventario quien tiene acceso a Ventas; da de alta, edita, importa y cambia tipos quien tiene Ventas en «Todo» (el Administrador siempre). Los distribuidores no lo ven.

## Lo que todavía no hace
- Ligar la unidad a la oportunidad o a la visita, el apartado con depósito y vigencia, la ficha para mandar por WhatsApp, financiamiento y comisiones vienen después.
- Las fotos no se cargan desde el CSV; se suben en cada unidad.

## Preguntas frecuentes
- **No veo Inventario de unidades:** el módulo «Venta de unidades» está apagado; el Administrador lo prende en Ajustes › Tu empresa › Módulos.
- **¿Dónde quedaron los tipos de unidad?** Desde 2026-12-09 están en Catálogos › Casos y servicio › «Tipos de unidad» ([[unit_types]]); antes estaban en Catálogos › Ventas. No son los «Tipos de caso».
- **Me dice «Primero agrega un tipo de unidad»:** ve a Catálogos › Casos y servicio › Tipos de unidad ([[unit_types]]) y agrega una plantilla.
- **Un renglón del CSV no entró:** revisa el error de ese renglón (estado mal escrito, precio que no es número o una clave que es de otro tipo).
