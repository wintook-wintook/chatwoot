---
key: distribuidores
title: Distribuidores (rol y su lista de precios)
areas: [sales, clients, settings]
keywords: [distribuidor, distribuidores, rol distribuidor, revendedor, mayorista, precio distribuidor, lista de precios del distribuidor, para distribuidores, que puede hacer un distribuidor, que ve un distribuidor, cotizacion del distribuidor, descuento distribuidor, no puede cambiar precio, distribuidor no encuentra productos, no le salen productos, no busca productos]
pages: [roles, users, quotes, organizations, product_catalogs, my_summary]
sources: [app/services/distributors.rb, app/models/access_role.rb, app/controllers/concerns/distributor_organization_rules.rb, app/controllers/api/v1/accounts/quotes_controller.rb, app/javascript/dashboard/helper/accessHelper.js, app/javascript/dashboard/routes/dashboard/settings/agents/EditAgent.vue, app/javascript/dashboard/views/gestorTickets/quotes/QuoteEditor.vue, app/javascript/dashboard/views/crmZeus/Catalogs.vue]
reviewed: 2026-12-15
---
## Para qué sirve
- Dar acceso a quien vende tus productos por fuera (un distribuidor): como un vendedor, pero más cerrado y cotizando con **su** lista de precios.
- Solo puede lo que está en esta guía; todo lo demás no.

## Dónde está
- El rol: Ajustes › Roles › «Distribuidor» ([[roles]]). Se asigna al usuario en Ajustes › Usuarios › Editar › «Rol» ([[users]]).
- Su lista de precios: en el mismo usuario, «Lista de precios del distribuidor». Si la dejas en «La primera marcada «Para distribuidores»», toma esa.
- Marcar una lista: Catálogos › Catálogos para productos y servicios › Listas de precios ([[product_catalogs]]) › editar la lista › casilla «Para distribuidores (cotizan con esta lista)». En la lista sale con la etiqueta «Distribuidores».

## Cómo se hace
### Dar de alta a un distribuidor
1. Marca la lista «Precio distribuidor» como «Para distribuidores» (y dale precio a los productos que va a vender).
2. Invita al usuario en Ajustes › Usuarios.
3. Edítalo: en «Rol» elige «Distribuidor» y, si tienes varias listas para distribuidores, elige la suya en «Lista de precios del distribuidor». Guarda.

## Qué puede hacer (lista completa)
- **Inicio:** Mi resumen (Mi día, sus Tareas, Notificaciones y Cómo voy: su semana y leer Reglas de uso), Agenda (su calendario; agendar con sus clientes), Mis visitas, Mi presupuesto (ver su meta) y Mi capacitación. Arriba: Buscar (solo lo suyo), Calendario, Tarea, Reportar actividad y Nuevo contacto (queda suyo).
- **Conversaciones:** solo las suyas; responder (también con plantillas de WhatsApp y archivos), notas internas, resolver y reabrir, y ligarlas a su cliente u oportunidad. No toma las sin asignar ni reasigna.
- **Ventas › Oportunidades:** solo las suyas; crear para sus clientes, moverlas de etapa con tareas y notas, y marcarlas ganada o perdida.
- **Ventas › Cotizaciones:** solo las suyas; crear para sus clientes, agregar productos del catálogo (los busca dentro de la cotización: salen todos; con el precio de su lista o, si el producto no está en su lista, con el precio de venta del catálogo, o $0 si no tiene), cambiar cantidades, **descuento libre**, verla con «Vista previa» o «PDF» (arriba), enviarla directo («Enviar al cliente»: PDF, liga para aceptar en línea o WhatsApp) y marcarla ganada o perdida en «Resultado ▾». Si un producto tiene su precio en otra moneda, entra convertido con el tipo de cambio. «Aplicar retenciones» se marca sola si la organización del cliente «Retiene impuestos». Detalle en [[cotizaciones]]. La «Lista de precios» de su cotización siempre es la de su cuenta y no la puede cambiar: también al abrir una cotización que traía otra (o ninguna), se pone la suya y las partidas toman sus precios.
- **Clientes:** solo sus organizaciones y contactos (tampoco ve otros en los filtros ni abriendo una liga); crear prospectos (el contacto que crea queda con él como responsable fijo, así le llegan sus conversaciones si está en esa bandeja; si el teléfono o correo ya es de un cliente de otra persona le sale «Ese cliente ya está registrado con otra persona. Pídele a tu Administrador que te lo asigne.») y editar nombre, teléfonos, correo y dirección; ver su historial.

## Reglas y límites
- **En la cotización no puede:** cambiar el responsable (la que crea queda suya; el campo sale bloqueado), cambiar el precio (es el de su lista; salvo en productos con «Precio variable» o si su rol tiene «Cambiar precios»), agregar conceptos libres ni «No catalogado» (no le sale el ⋮ junto a la búsqueda), cambiar la condición de pago ni la condición general, ni ver el costo o las otras listas. Si un producto no tiene precio en su lista, lo cotiza al precio de venta del catálogo.
- **El formato sí lo elige:** en «Formato» escoge con cuál sale su cotización (el PDF y el enlace). Si el formato tiene una columna calculada con el costo (p. ej. un margen), en sus cotizaciones esa columna sale «—».
- **No entra a Catálogos**, ni a Servicio, Campañas, Agentes IA, Informes o Ajustes. En Ventas no ve el embudo de contactos, Ruta de hoy, viáticos, cobranza, horas por cobrar ni el presupuesto de todos. En Inicio no ve Mi negocio, Reportes ni Probar agentes.
- **En Clientes no puede:** convertir un prospecto en cliente, importar o exportar, ni cambiar la condición de pago, el límite de crédito, la moneda, la tarifa por hora o el vendedor responsable. No ve contratos ni obligaciones.
- No ve lo de otros vendedores o distribuidores. Tú (Administrador) ves todo lo suyo.
- Dali le contesta y hace solo esto; si le pide una cotización a Dali, sale con su lista y su precio.

## Preguntas frecuentes
- ¿Puedo tener varios distribuidores con precios distintos? Sí: marca varias listas «Para distribuidores» y a cada uno elígele la suya en su usuario.
- ¿Por qué no le sale un producto al cotizar? Le salen todos los del catálogo; si no le sale ninguno, el buscador de la cotización le dice por qué:
  - «No tienes lista de precios asignada»: no le eligieron lista en su usuario y ninguna lista está marcada «Para distribuidores». Elígele una en Ajustes › Usuarios › Editar, o marca una lista.
- ¿Puede dar descuento? Sí, libre, por renglón.
- ¿Quién convierte a cliente a sus prospectos? Tú o un Supervisor, desde la organización («Convertir a cliente»).
