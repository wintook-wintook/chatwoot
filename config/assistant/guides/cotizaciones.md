---
key: cotizaciones
title: Cotizaciones
areas: [sales]
keywords: [vista previa, pdf, resultado, ganada, perdida, tipo de cambio, dolares, otra moneda, convertir moneda, no catalogado, nuevo no catalogado, convertir a catalogado, partida libre, concepto libre, producto que no existe, precio fijo, precio variable, cambiar precios, no puedo cambiar el precio, candado en el precio, lista de precios, mayoreo, kit, kits, desglose, componentes, por catalogar, dar de alta en el catalogo, ieps, impuestos adicionales, cotizacion, cotizaciones, retomar cotizacion, cotizar, nueva cotizacion, partida, partidas, producto, descuento, iva, impuesto, vigencia, vigente hasta, retencion, retenciones, retencion de iva, retencion de isr, persona moral, formato, formatos, diseño de cotizacion, logo, plantilla de cotizacion, pdf de la cotizacion, datos de la empresa, razon social, total con letra, datos bancarios, enviar cotizacion, enlace, copiar enlace, ver como cliente, pdf, firma, aceptar, rechazar, nueva version, borrar borrador, reabrir cotizacion, enviada, vencida, ganada, perdida, pospuesta, cancelada, reemplazada, trabajo adicional, condiciones, notas internas, monto en juego, cotizar con dali, pedirle a dali una cotizacion, dali no encuentra al cliente, dali quiere dar de alta al contacto, cotizar a una empresa, cotizar a una organizacion, varios contactos con el mismo nombre, cobro por hitos, hitos, anticipo, finiquito, avance, pago por partes, esquema de cobro, esquema de pago, 50 50, cobrar ahora, pago del anticipo, condicion de pago, condiciones de pago, credito 30 dias, condicion general, condiciones generales, condiciones adicionales, precio de lista, total con letra, variables, insertar dato, hojas del pdf, encabezado en cada hoja, pie de pagina, numero de hoja, columnas calculadas, formula, firmas, espacio para firmar, exportar formato, importar formato, ver pdf]
pages: [quotes, quote_formats, opportunities, case, contact, catalog, commercial_settings, sales_conditions, product_catalogs, organization_catalogs, users]
sources:
  - app/javascript/dashboard/views/gestorTickets/quotes/*.vue
  - app/javascript/dashboard/views/gestorTickets/catalog/CatalogPicker.vue
  - app/javascript/dashboard/routes/dashboard/contacts/components/ContactQuotesTab.vue
  - app/views/public/quotes/show.html.erb
  - app/controllers/api/v1/accounts/quotes_controller.rb
  - app/services/quotes/*.rb
  - app/models/quote_item.rb
  - app/models/quote.rb
  - app/models/quote_format.rb
  - app/views/quotes/_document.html.erb
  - app/controllers/api/v1/accounts/quote_formats_controller.rb
  - app/services/quotes/milestones.rb
  - app/services/quotes/milestone_receivable.rb
  - app/controllers/api/v1/accounts/quote_milestones_controller.rb
  - app/views/public/quotes/_milestones.html.erb
  - app/javascript/dashboard/views/gestorTickets/catalog/GeneralConditions.vue
  - app/services/catalog_price_lists.rb
  - app/services/assistant/quote_tools.rb
  - app/services/assistant/client_search.rb
reviewed: 2026-12-15
---
## Para qué sirve
Una cotización es la propuesta con precios que le mandas al cliente. Puede ir sola o ligada a una oportunidad; el cliente la ve por un enlace, la acepta o la rechaza, y su resultado se refleja en la oportunidad.

## Dónde está
- Ventas › Cotizaciones: arriba, el resumen (Enviadas, Aceptación (90 días), Monto en juego, Vencidas, Respuesta del cliente) y las pestañas Abiertas, Borrador, Enviadas, Ganadas, Perdidas, Pospuestas, Canceladas, Vencidas y Todas. «Abiertas» junta Borrador, Enviadas y Pospuestas.
- Puedes buscar en «Buscar por folio o cliente». La lista muestra Folio, Cliente, Ligada a (la oportunidad o el caso), Estado, Total, Vigencia y Responsable; haz clic en una fila para abrirla.
- En la oportunidad o el caso: «Más ▾» › Cotizaciones.
- En la ficha del contacto: pestaña Cotizaciones.

## Cómo se hace
### Crear una cotización
1. En Ventas › Cotizaciones pulsa «Cotización». También sirve «+ Cotización» en la oportunidad o en la ficha del contacto (llega con el cliente puesto); en un caso de servicio el botón es «Cotizar trabajo adicional».
2. En Cliente elige la «Organización (opcional)» y el Contacto. Luego el Responsable, «Vigente hasta» y la Moneda: se elige de la lista de Catálogos › Catálogos para organización › Monedas («Por omisión (MXN)» usa la de tu empresa); si ese catálogo no tiene monedas, se escribe la clave de 3 letras, como MXN. Si no pones vigencia, queda a 15 días; si dejas el responsable en «—», quedas tú; el Responsable solo lo cambia quien tiene «Asignar a otra persona» en su rol (a los demás, como Vendedor o Distribuidor, les sale bloqueado con su nombre y la cotización queda suya); si no pones moneda, toma la del primer producto o la de tu empresa. Tipo de cambio: si la cotización va en otra moneda que la local, o agregas un producto cuyo precio está en otra moneda, aparece «Tipo de cambio USD (en MXN)». Viene del catálogo de Monedas («tipo de cambio fijo», capturado a mano) y se puede ajustar en cada cotización solo con «Cambiar precios» en tu rol (a los demás se les muestra sin poder cambiarlo); al cambiarlo, o al cambiar la moneda o la lista, las partidas se vuelven a convertir. La partida convertida dice «Convertido de $1,000.00 MXN · T.C. 17.5». Si falta el tipo de cambio de una moneda, no deja agregar el producto hasta capturarlo. La cotización guarda su tipo de cambio: si después cambia en el catálogo, no se mueve.
   - «Condición de pago» (por ejemplo Crédito 30 días): llega con la del cliente (su organización › Editar › Administración) o, si no tiene, con la predeterminada de la cuenta; «Sin condición de pago» la deja vacía. Las condiciones se dan de alta en Catálogos › Condiciones de venta ([[sales_conditions]]).
3. En Oportunidad elige una abierta del cliente, «— Sin oportunidad —» o «+ Crear oportunidad nueva». Si tu empresa pide que toda cotización tenga oportunidad, no sale «— Sin oportunidad —».
4. Si tu empresa tiene listas de precios, elige la «Lista de precios»: las partidas del catálogo toman el precio de esa lista, y si la cambias después se vuelven a poner con el de la nueva. «Precio de venta (sin lista)» usa el precio del producto, que es el de la lista predeterminada («Precio de lista», en Catálogos › Catálogos para productos y servicios › Listas de precios). Si la lista elegida no tiene precio para un producto, usa ese mismo.
   - Precio fijo y precio variable: quien tiene «Cambiar precios» en su rol (Administrador; el Supervisor de inicio) cambia el precio de cualquier partida. Los demás (Vendedor, Distribuidor…) solo pueden cambiar el de los productos con «Precio variable» (Catálogo); en los demás el precio sale fijo con «🔒 Precio fijo» y no se puede escribir otro. Las partidas libres (sin producto) siempre se pueden. Una cotización con un precio que puso un supervisor se puede volver a guardar tal cual. Dali sigue la misma regla. El descuento no cambia: se puede dar en cualquier partida.
5. Agrega partidas:
   - Producto del catálogo: escribe en «Buscar en el catálogo…» y elígelo (no salen los que tienen las ventas suspendidas o están de baja). También salen los «No catalogado» que ya se capturaron antes.
   - Algo que no está en el catálogo: pulsa ⋮ junto a la búsqueda › «Nuevo no catalogado». El campo cambia a «Escribe lo que vas a cotizar (no está en el catálogo)…»; escribe y pulsa «Agregar» (o Enter; «Cancelar» o Esc para volver). Se graba en el catálogo como «No catalogado» y entra como partida resaltada con la marca «No catalogado»; el campo regresa a la búsqueda. Ponle cantidad y precio: el de un no catalogado siempre se puede cambiar.
   - Pasarlo a catalogado: ⋮ › «Convertir a catalogado» (solo quien edita el catálogo) y eliges la partida; queda en el catálogo con el precio de la partida. También se hace en Catálogo › «No catalogados» (guía catalogo_productos).
6. En cada partida ajusta Concepto, Cant., Unidad, Precio, Desc. % e Imp. (se elige de la lista de impuestos y llega con el del producto). El Importe y los totales (Subtotal, Descuento, Impuestos, Retenciones, Total) se calculan solos. La ✕ quita una partida.
7. Si quieres, elige la «Condición general» (textos de Catálogos › Condiciones de venta › Condiciones generales; ves su contenido abajo) y escribe «Condiciones adicionales (después de la condición general)»; si la cuenta no tiene condiciones generales, el campo se llama «Condiciones». Las ve el cliente (forma de pago, tiempo de entrega, garantía…). Las «Notas internas» solo las ve tu equipo.
   - Si el formato elegido trae sus propias condiciones, o tiene apagado el bloque Condiciones, la lista y el texto se bloquean y lo dice abajo: se imprimen las del formato (o ninguna). Lo que escribiste se conserva.
   - La cotización guarda copia de la condición de pago y de la general: si después se cambian en el catálogo, los borradores toman lo nuevo y las enviadas conservan lo suyo.
8. Pulsa «Guardar». Nace como Borrador y recibe su folio (COT-0001). Sin cliente sale «Elige el cliente» y sin partidas «Agrega al menos una partida».

### Pedírsela a Dali
1. En la caja «Pregúntale a …» escribe qué y a quién, por ejemplo «cotízale a Mario 3 mantenimientos de minisplit y una instalación de 3500».
2. Dali busca al cliente y cada producto en el Catálogo y toma su precio sin IVA (si el precio del Catálogo ya incluye el IVA, se lo separa: el total queda igual al de lista). Lo que no esté en el catálogo lo pone como partida libre; si no le dijiste el precio, te lo pregunta.
   - La cotización siempre es para un contacto (un cliente), nunca para un usuario del equipo, aunque se llamen igual.
   - Al cliente lo encuentra por su nombre y apellidos en cualquier orden («Salinas Roberto»), solo el apellido, nombre y empresa («Ana de Ferretería Norte»), su correo o su teléfono (con espacios o sin lada).
   - Si le dices solo la empresa, cotiza a su contacto principal (o al único que tenga); si tiene varios y ninguno es el principal, te pregunta a cuál.
   - Si no le dices para quién es, te lo pregunta (no escoge un cliente por su cuenta). Si el nombre les queda a varios («Laura») te los enlista y le contestas «la de Ortiz» o «la primera». Si estás viendo un contacto, un caso, una conversación o una organización, cotiza a ese cliente.
   - Solo si de verdad no existe te ofrece darlo de alta; si ya hay un contacto con ese correo o teléfono, usa el que existe.
   - Si lo que pediste encaja con varios productos («2 cortes» → de dama y de caballero), te pregunta cuál o cuántos de cada uno.
   - Si le pides la cotización en otra moneda («cotízale en dólares…»), los productos del catálogo con precio en otra moneda entran convertidos con el tipo de cambio del catálogo de Monedas (y la cotización lo guarda). Un precio que tú le des lo toma ya en la moneda de la cotización. Si falta el tipo de cambio, te dice cuál falta para que lo capturen en Catálogo › Monedas.
3. Te muestra la tarjeta «Nueva cotización»: cliente, oportunidad a la que se liga (la abierta más reciente del cliente, o una nueva si la empresa exige oportunidad), cada partida con Cantidad y Precio sin IVA que puedes cambiar o quitar, y Subtotal sin IVA, IVA y Total.
4. Pulsa «Confirmar»: se crea en Borrador con el impuesto, la vigencia y el folio de la empresa. «Ver» la abre.
5. Después te pregunta «¿Se la mando?». Si dices que sí, sale la tarjeta «Enviar cotización»; al confirmar se manda como con «Enviar al cliente».
También puedes preguntarle «¿qué cotizaciones tiene abiertas Mario?». Lo demás (editarla, nueva versión, marcar el resultado) se hace en la cotización.

### Enviarla al cliente
1. Abre la cotización (en Borrador o Enviada) y pulsa «Enviar al cliente»: se manda un mensaje con el enlace por la conversación abierta más reciente del cliente (o la última que tenga) y, si era borrador, pasa a Enviada.
2. Si el cliente no tiene conversaciones, usa ⋮ (arriba a la derecha) › «Copiar enlace» y mándaselo por otro medio; luego ⋮ › «Marcar como enviada» (solo en Borrador).
3. Arriba, «Vista previa» abre lo que verá el cliente (con el formato elegido) y «PDF» lo descarga. Si la cotización se puede editar, primero la guarda (en una nueva, la crea en borrador). Arriba también están «Guardar» y «Enviar al cliente»; el encabezado se queda fijo al bajar.

### Lo que hace el cliente con el enlace
1. Ve las partidas, los totales, las condiciones y quién lo atiende. La cotización se marca «Vista».
2. Puede aceptarla con «Aceptar cotización»: escribe su nombre (obligatorio) y, si quiere, firma con el dedo. O rechazarla con «Rechazar» y un comentario opcional.
3. Si la cotización ya venció, no puede aceptarla: ve «Esta cotización ya venció. Pide a tu asesor una versión actualizada.».
4. En esa página está el botón «Descargar PDF».

### Marcar el resultado
1. Arriba, en «Resultado ▾», elige «Ganada», «Perdida», «Pospuesta» o «Cancelada» (en una pospuesta también «Retomar»; en una perdida o cancelada, «Reabrir»). Ganada, Perdida y Cancelada salen en Borrador, Enviada o Pospuesta; Pospuesta, solo en Borrador o Enviada.
2. Elige el Motivo (sale solo si el catálogo tiene motivos para ese resultado; puedes dejar «Sin motivo») y un Comentario; en Pospuesta, la fecha en «Retomar el» (propone dentro de 14 días).
3. Pulsa «Guardar». Una perdida o cancelada se puede «Reabrir»: vuelve a Enviada. Una pospuesta tiene «Retomar (vuelve a Enviada)»; si la oportunidad estaba pospuesta, también se retoma.

### Diseñar el formato (cómo se ve)
1. Entra a Ajustes › Formatos de cotización. A la izquierda se arma el formato y a la derecha se ve la vista previa con tu cotización más reciente (o una de ejemplo), al momento.
2. «Marca»: color principal, tipografía, hoja (Carta o A4), posición y tamaño del logo, y si quieres un logo solo para ese formato. El tamaño va por alto (Chico, Mediano, Grande) o por ancho de la hoja (un tercio, la mitad, dos tercios o todo el ancho como banda): crece en proporción sin deformarse y con un tope de alto, así que un logo cuadrado no llena todo el ancho; para una banda conviene una imagen horizontal como de 2400 × 400 px. Si la imagen es chica para el tamaño escogido, el diseñador avisa.
3. «Bloques»: prende los que quieres ver (Encabezado, Cliente, Texto de entrada, Partidas, Totales, Condiciones, Datos para pago, Firmas, Pie de página) y acomódalos con las flechas. Clic en el nombre abre sus opciones: qué datos de la empresa y del cliente salen, qué columnas llevan las partidas (clave, foto, unidad, descuento, IVA) y si los precios van con IVA, IVA desglosado, retenciones una por una, total con letra, firmas del vendedor y del cliente, y los textos. En el Encabezado se puede quitar el nombre de la empresa (si el logo o la banda ya lo trae). También ahí se escoge qué datos del vendedor salen junto al folio: nombre, teléfono y correo. El teléfono es el «Teléfono de trabajo» que el administrador captura en Ajustes › Usuarios (Editar usuario); si el vendedor no tiene, esa línea no sale. «Datos de la cotización» pone bajo el folio la vigencia y la condición de pago. Cliente, Texto de entrada, Condiciones, Datos para pago y Pie de página se alinean a la izquierda, al centro, a la derecha o justificado.
   - Partidas: prende, renombra y ordena todas las columnas (Clave, Concepto, Cantidad, Unidad, Precio, Descuento, IVA, Importe (cantidad × precio), Categoría, Foto del producto, Total); de arriba abajo es de izquierda a derecha. Con «Columna calculada» agregas hasta 5 con tu propia fórmula (por ejemplo «cantidad * precio»; hay «Ejemplos:» como Precio con IVA o Ahorro), su formato (Moneda, Número o Porcentaje) y decimales. Solo se muestran: no cambian el subtotal, el IVA ni el total. Una fórmula mal escrita no se guarda.
   - Totales: en «Nombres de los renglones» les pones otro nombre (vacío = el de siempre).
   - Firmas: alineación (separadas a los lados o juntas a la izquierda, al centro o a la derecha), «Espacio para firmar» (Normal o de 1.5 a 5 cm), qué datos van debajo de la línea (del vendedor: nombre, celular, correo, empresa; del cliente: su «Nombre principal», RFC, teléfono, correo) y un texto propio de hasta 3 renglones. Si el cliente aceptó en línea, sale su firma, el nombre que escribió y la fecha.
4. En los textos puedes usar {{cliente}}, {{empresa_cliente}} (el nombre de su organización), {{folio}}, {{vigencia}}, {{condicion_pago}}, {{total}} (con IVA y menos retenciones), {{total_letra}}, {{moneda}} (la clave, como MXN), {{moneda_nombre}} (su nombre del catálogo de Monedas), {{vendedor}}, {{vendedor_telefono}}, {{vendedor_correo}} y {{empresa}}. Debajo de cada texto, los botones de «Insertar un dato» (Cliente, Cotización, Importes, Vendedor, Empresa) ponen la variable donde está el cursor.
5. «Datos de la empresa» (razón social, RFC, dirección, teléfono, correo, web y logo) se capturan una vez y salen en todos los formatos; en el bloque Encabezado de un formato se pueden cambiar solo para ese (por ejemplo, otra razón social).
6. «Hojas del PDF»: qué sale arriba y abajo de cada hoja, como en un reporteador. Encabezado: «Solo en la primera hoja», «El mismo en todas las hojas» o «Completo en la primera y reducido en las demás» (eliges qué lleva el reducido); su alto. Pie: al final, al pie de la última hoja, en todas, o «Un renglón corto en cada hoja y el bloque Pie al final». «Número de hoja («Hoja 1 de 3»)», «Repetir los títulos de la tabla en cada hoja» y dónde van las Firmas (en su lugar, al pie de la última o de cada hoja). La vista previa es continua: «Ver PDF» abre el PDF por hojas de lo que tienes en pantalla, sin guardar. Si el servidor no tiene el generador de PDF por hojas, avisa y el PDF sale continuo.
7. Pulsa «Guardar formato». «Nuevo» y «Duplicar» crean otro («Duplicar» pide el nombre y copia lo que está en pantalla, aunque no lo hayas guardado); «Exportar» baja el diseño en un archivo .json (si quieres, con el logo y los datos de la empresa propios del formato) e «Importar» crea un formato nuevo con ese archivo, en esta u otra cuenta; la casilla «Es el formato por omisión» marca el que se usa si la cotización no escoge (también Dali y los agentes). El bote lo borra (debe quedar uno; sus cotizaciones pasan al de por omisión).
8. En cada cotización, el campo «Formato» escoge cuál usar (sale si hay más de uno): aparece cada formato una vez y el predeterminado dice «(predeterminado)» y viene elegido. Si el formato trae condiciones en su bloque Condiciones, mandan esas (la cotización ya no elige las suyas); vacío, cada cotización usa las suyas.
9. El cliente ve su liga con ese formato, y «Descargar PDF» baja el PDF; al mandarla por su conversación el PDF va adjunto.

### Cambiar una cotización ya enviada
1. Solo se editan las cotizaciones en Borrador o Enviada. Las demás dicen «Esta cotización ya no se edita. Para cambiarla, haz una nueva versión.».
2. Para otra propuesta: ⋮ › «Nueva versión». Se crea la v2 con las mismas partidas y 15 días de vigencia; si la anterior seguía abierta (borrador, enviada o pospuesta), queda cancelada como «Reemplazada por la versión 2».
3. La oportunidad se cambia en el mismo campo Oportunidad y se aplica al momento. Ya ganada, perdida o cancelada, la cotización ya no cambia de oportunidad.
4. Un borrador que no sirve se quita con ⋮ › «Borrar borrador» (pide confirmar).

### Cobrar por hitos (anticipo, avances y finiquito)
Por ahora está oculto: la cotización no muestra «Esquema de cobro» (no se usa todavía). Si preguntan por él, di que por el momento no está disponible.

Cuando se vuelva a mostrar:
1. Abre la cotización ya guardada: abajo está «Esquema de cobro».
2. Usa una plantilla («50 / 50» o «Anticipo 30 / avance 40 / finiquito 30») o «Agregar pago»: nombre del pago, % (sale del total) o monto, y cuándo vence: «Al aceptar», «En una fecha» o «Según avance». Pulsa «Guardar esquema». Si no suma el total, te dice cuánto falta.
3. Cuando el cliente acepta, los de «Al aceptar» pasan a «Por cobrar»; los de fecha, ese día por la mañana; los de «Según avance», cuando pulses «Cobrar ahora».
4. Al pasar a «Por cobrar» le mandamos al cliente un mensaje con el pago y la liga de su cotización (ahí ve el «Esquema de pago» y cuál toca) y el pago entra a Cobranza ([[cobranza]]). Si no se le pudo avisar (sin conversación o con la ventana de WhatsApp cerrada), te deja una tarea para avisarle tú.
5. Cuando pague, pulsa «Pagado» (o si se marca pagado en Cobranza, aquí se ve solo). Los pagos ya por cobrar o pagados no se cambian.

## Dudas frecuentes
- ¿Lleva IVA? La cotización sí suma impuestos para el cliente, pero lo vendido se cuenta sin IVA: subtotal menos descuento.
- ¿Qué pasa con la oportunidad? Si la cotización se gana, la oportunidad se gana con ese monto sin IVA y las demás cotizaciones abiertas se cancelan. Si es la única, la oportunidad también se pierde, cancela o pospone con ella. Si tiene varias y ya no queda ninguna abierta, sale «Ya no queda ninguna cotización abierta en la oportunidad …»: elige «Marcar oportunidad perdida» o «Dejarla abierta».
- ¿Qué es «Vencida»? Una enviada cuya vigencia ya pasó.
- ¿Qué cuenta «Monto en juego»? El total de los borradores y las enviadas, por moneda. «Aceptación (90 días)» y «Respuesta del cliente» se calculan con las ganadas y perdidas de los últimos 90 días.
- Si la cotización salió de una orden de trabajo, al ganarse sus partidas pasan a la orden; si salió de un proyecto, se crea una orden dentro del proyecto.
- ¿De dónde sale el Imp. %? Una partida del catálogo trae el impuesto de su producto; si el producto no tiene uno propio, o la partida no es del catálogo, usa el impuesto por omisión. Los impuestos y cuál es el de por omisión se cambian en Catálogos › Catálogos para productos y servicios. Si el producto tiene marcado «El precio ya incluye el impuesto», la partida llega con el precio sin impuesto y el total de la partida queda exacto en el precio publicado (2 × $350 = $700, sin centavos de redondeo).
- ¿Y las retenciones? Arriba, debajo de «Moneda» y junto a «Oportunidad», está «Aplicar retenciones»: se marca sola si la organización del cliente tiene «Retiene impuestos» en su ficha, y se puede cambiar. Marcada, cada partida muestra sus retenciones (las de su producto) con una ✕ para quitarlas y «+ Agregar retención»; el total resta las retenciones y la liga del cliente las muestra una por una. Las retenciones se dan de alta en Catálogos › Catálogos para productos y servicios.
- ¿De dónde sale el precio de cada producto? Del Catálogo: es el de su lista predeterminada («Precio de lista»); con otra «Lista de precios» elegida, el de esa lista.
- Si toda cotización debe tener oportunidad se configura en Ajustes › Casos y etapas › Parámetros de ventas (administrador).
- Los productos salen de Catálogos › Productos y servicios. Ver la guía Catálogo de productos y servicios.

## Quién puede
Con Ventas en «Todo» o «Ve todo (sin cambiar)» ves todas las cotizaciones; si no, las tuyas y las que salieron de casos que puedes ver. Para crear necesitas Ventas en «Todo» o «Solo lo suyo» (desde un caso de servicio basta con poder trabajar ese caso). Los precios de una cotización ajena solo se ven con el permiso «Ver montos»; sin él salen como «—».

## Preguntas frecuentes
- ¿Cómo dejo que un vendedor cambie precios? En [[roles]], en su rol, marca «Cambiar precios en la cotización» (guía usuarios_roles). O, si solo es para ciertos productos, márcalos con «Precio variable» en [[catalog]].
