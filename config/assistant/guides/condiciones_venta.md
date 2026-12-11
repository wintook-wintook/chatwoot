---
key: condiciones_venta
title: Condiciones de venta (condiciones de pago y condiciones generales)
areas: [sales, settings]
keywords: [condiciones de venta, condiciones de pago, condicion de pago, contado, credito, credito 30 dias, anticipo, pronto pago, descuento por pronto pago, parcialidades, pagos en parcialidades, predeterminada, hacer predeterminada, condiciones generales, condicion general, garantia, entrega, terminos y condiciones, texto de condiciones, variables, condiciones adicionales, desactivar condicion, borrar condicion]
pages: [sales_conditions, quotes, quote_formats, organizations]
sources: [app/javascript/dashboard/views/gestorTickets/catalog/SalesConditions.vue, app/javascript/dashboard/views/gestorTickets/catalog/PaymentTerms.vue, app/javascript/dashboard/views/gestorTickets/catalog/GeneralConditions.vue, app/javascript/dashboard/views/gestorTickets/quotes/VariableChips.vue, app/controllers/api/v1/accounts/payment_terms_controller.rb, app/controllers/api/v1/accounts/general_conditions_controller.rb, app/models/payment_term.rb, app/models/general_condition.rb, app/javascript/dashboard/i18n/locale/es/gestorTickets.json]
reviewed: 2026-12-09
---
## Para qué sirve
- Son las condiciones que se eligen en las cotizaciones, dadas de alta una vez:
  - «Condiciones de pago»: «Contado», «Crédito 30 días»… con su descuento por pronto pago y sus parcialidades. También se eligen en cada cliente: sus cotizaciones nuevas la toman.
  - «Condiciones generales»: textos de condiciones (garantía, entrega e instalación, forma de pago…) que se imprimen en la cotización.

## Dónde está
- Catálogos › Ventas › «Condiciones de venta» ([[sales_conditions]]), con dos pestañas: «Condiciones de pago» (la primera) y «Condiciones generales» ([[general_conditions]]).
- La lista de condiciones de pago muestra «Nombre», cuántas «Cotizaciones» y cuántos «Clientes» la usan; la predeterminada dice «Predeterminada» y la que está apagada, «desactivada». Debajo del nombre salen el pronto pago y las parcialidades.
- La lista de condiciones generales muestra el título, el principio del texto y cuántas «Cotizaciones» la usan.

## Cómo se hace
### Agregar las condiciones de pago comunes
1. En la pestaña «Condiciones de pago», en «Las comunes», marca las que quieras: «Contado», «Crédito 15 días», «Crédito 30 días», «Crédito 60 días» y «Anticipo 50 % y resto contra entrega».
2. Pulsa «Agregar las marcadas» o «Agregar todas». Después las puedes renombrar o desactivar. Solo salen las que todavía no tienes.

### Crear o cambiar una condición de pago
1. Pulsa «Nueva condición» (o el lápiz de una para «Editar condición»).
2. Escribe el «Nombre» (por ejemplo «Crédito 30 días»).
3. Si das descuento por pagar pronto, llena «Descuento por pronto pago (%)» y «Si paga dentro de (días)».
4. Si se paga en partes, en «Parcialidades» pulsa «Agregar parcialidad» y escribe el % y a cuántos días (por ejemplo 50 % a 0 días y 50 % a 30). Deben sumar 100 % («Suman … %»); sin parcialidades es un solo pago.
5. Marca «Predeterminada» si quieres que la tomen las cotizaciones de clientes sin condición propia, y deja «Activa (se ofrece en cotizaciones y clientes)».
6. Pulsa «Guardar». Si la renombras, los borradores toman el nombre nuevo; las cotizaciones ya enviadas conservan el que vio el cliente.
También puedes pulsar «Hacer predeterminada» en el renglón de otra.

### Crear o cambiar una condición general
1. En la pestaña «Condiciones generales» pulsa «Nueva condición general» (o el lápiz de una).
2. Escribe el «Título» (por ejemplo «Garantía y entrega»): solo sirve para identificarla en la lista, no se imprime.
3. Escribe el «Contenido» (hasta 20,000 caracteres; abajo va la cuenta). Con los botones de variables insertas datos que se llenan solos al imprimir: cliente, empresa del cliente, folio, vigencia, condición de pago, total, total con letra, moneda, vendedor con su teléfono y correo, y tu empresa.
4. La ventana es grande y tiene «Pantalla completa» para textos largos. Si la cierras con cambios sin guardar, pregunta si los descartas.
5. Deja «Activa (se ofrece en las cotizaciones)» y pulsa «Guardar». Si cambias el contenido, los borradores toman el nuevo; las cotizaciones ya enviadas conservan el que vio el cliente.

### Desactivar o borrar
- Una condición que ya usan cotizaciones (o clientes, en las de pago) no se borra: pulsa «Desactivar» para que ya no se ofrezca; «Activar» la regresa.
- Una que nadie usa se borra con el bote («¿Borrar «…»?»).
- La predeterminada no se desactiva ni se borra: primero haz predeterminada otra.

### Usarlas en una cotización
1. En la cotización elige la «Condición de pago» (o «Sin condición de pago») y la «Condición general» (o «Sin condición general»). Una cotización nueva toma la condición de pago del cliente o, si no tiene, la predeterminada.
2. En «Condiciones adicionales (después de la condición general)» puedes escribir texto libre para esa cotización: se imprime después de la condición general.
3. Si el formato de cotización trae sus propias condiciones, mandan esas: la lista y el texto libre se bloquean («Este formato trae sus propias condiciones…»). Si el formato tiene apagado el bloque «Condiciones», no se imprime ninguna. Detalle en la guía [[cotizaciones]].

## Reglas y límites
- Las parcialidades deben sumar 100 %.
- El título de una condición general no se repite y no se imprime; el contenido es obligatorio.
- Solo se ofrecen en las cotizaciones y en los clientes las condiciones activas.
- La condición de pago sale en el encabezado de la cotización si el formato la pide ([[quote_formats]]).

## Preguntas frecuentes
- ¿Dónde pongo la condición de pago de un cliente? En su organización ([[organizations]]), en «Condición de pago»; sus cotizaciones nuevas la toman.
- ¿Por qué no puedo borrar una condición? Ya la usa alguna cotización o algún cliente: desactívala.
- ¿Por qué en mi cotización no puedo elegir la condición general? El formato que usa trae sus propias condiciones o tiene apagado el bloque «Condiciones».
- Cambié el texto de una condición y una cotización enviada no cambió: es a propósito; las enviadas conservan lo que vio el cliente.

## Quién puede
Las consulta quien entra a Catálogos › Condiciones de venta. Crearlas, cambiarlas, desactivarlas y hacer predeterminada lo hace quien tiene Ventas en «Todo» (por ejemplo el Administrador y el Supervisor); los demás no ven esos botones.
