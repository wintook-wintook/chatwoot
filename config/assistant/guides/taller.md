---
key: taller
title: Taller — recibir equipos, autorizar, refacciones y garantía
areas: [service]
keywords: [taller, tipos de taller, recibir equipo, recepcion, hoja de recepcion, tipos de equipo, tipo de equipo, placas, numero economico, serie, identificador, vehiculo, montacargas, maquinaria, computadora, kilometros, km, horas, horometro, lectura, medidor, fecha promesa, esperando autorizacion, esperando refaccion, refaccion, refacciones pedidas, proveedor, llego la refaccion, mano de obra, autorizar por partes, margen, garantia, retrabajo, activar taller, modulo taller, no veo el taller, no me aparece recibir equipo, falta plantilla, plantilla de equipo, sin plantillas, equipos de clientes, servicio en taller, mecanico, ya esta mi carro, mantenimiento por uso, cada 250 horas, cada 10000 km]
pages: [equipment_types, workshop_reception, equipment, case, service_cases, maintenance, quotes, business_modules]
sources: [app/javascript/dashboard/views/gestorTickets/workshop/*.vue, config/kontrolya/modules.yml, app/services/workshop/*.rb, app/controllers/api/v1/accounts/equipment_types_controller.rb, app/controllers/api/v1/accounts/workshop_receptions_controller.rb, app/controllers/api/v1/accounts/part_orders_controller.rb, app/views/public/service_portals/_workshop.html.erb]
reviewed: 2026-12-17
---
## Para qué sirve
Para un taller que recibe el equipo del cliente y se lo regresa reparado: autos, montacargas, maquinaria, computadoras… El flujo es el mismo para todos: **Recibido → En diagnóstico → Esperando autorización → Esperando refacción → En reparación → Control de calidad → Listo para entregar → Entregado**. Lo que cambia es el equipo: cómo se identifica (placas, número económico, serie), si tiene medidor (km u horas), sus datos y qué se revisa al recibirlo.

## Dónde está
- Viene con el módulo «Taller» (Ajustes › Tu empresa › Módulos, [[business_modules]]): trae Equipos del cliente, el Taller y el Taller de uso interno. Si no ves estas opciones, el Administrador apagó el módulo.
- [[equipment_types]] (Catálogos › Casos y servicio › Taller tipos equipo): activar el taller y los tipos de equipo.
- [[workshop_reception]]: recibir un equipo (sirve en celular o tableta). Sale en el menú con el módulo Taller prendido; si falta activar el taller o definir qué equipos recibes, la pantalla te dice qué falta y dónde.
- [[equipment]]: los equipos de todos los clientes, con buscador por placas, serie, modelo o cliente, su última lectura y su orden abierta.
- En la orden, la pestaña «Taller» (a la vista, junto a Actividad y Pendientes).

## Activar el taller (una sola vez)
1. Al prender el módulo «Taller» en [[business_modules]] (o con Dali · Constructor) se activa solo. Si tu cuenta ya tenía el módulo prendido desde antes, entra a [[equipment_types]] y pulsa «Activar taller». Se crea el tipo de caso «Servicio en taller» (Orden de trabajo, en el taller, sin visitas) con sus etapas y «Mano de obra (hora)» en el Catálogo para cotizar horas × tarifa.
2. En «Plantillas de equipo» pulsa «Agregar» en las que reciba tu taller: Vehículo (placas, km), Montacargas (número económico, horas) o Computadora (serie). Cada una ya trae sus datos y su hoja de recepción; la que agregas dice «Agregada» y la puedes editar. También puedes crear un tipo nuevo con «Nuevo tipo».
- El orden no importa, pero **sin al menos un tipo de equipo no se puede recibir**: «Recibir equipo» avisa «Falta definir qué equipos recibe tu taller».
- Los tipos de equipo los agrega quien edita el catálogo: el Administrador o quien tiene Ventas en «Todo». A los demás la pantalla les pide avisar a un administrador.

## Tipos de equipo
Cada tipo tiene: nombre y plural, por qué se identifica, medidor de uso (ninguno, km u horas), cómo le dicen al técnico (Mecánico, Técnico), sus **datos** (VIN, año, capacidad… de texto, número, fecha o lista) y su **hoja de recepción** (lo que se revisa al recibirlo: Sí/No, Nivel, Texto o Foto; lo obligatorio se pide antes de crear la orden). «Editar» los cambia; «Quitar» lo borra o, si ya tiene equipos, lo desactiva.

## Recibir un equipo
1. Entra a [[workshop_reception]] y escribe las placas, el número económico o la serie; pulsa «Buscar». Da igual mayúsculas, espacios o guiones (ABC-123 = abc 123).
2. Si ya existe, sale de quién es y cuántas órdenes tiene. Si es de una empresa y no tiene contacto, te pregunta «¿quién lo trae?» y eliges a uno de sus contactos. Si no, elige el cliente (o «Cliente nuevo» con nombre y WhatsApp) y el equipo: tipo (obligatorio), marca, modelo y sus datos. Si el equipo ya estaba registrado pero sin tipo, te pide elegirlo.
3. Anota la lectura (km u horas), llena la hoja de recepción, escribe la falla con las palabras del cliente, la fecha promesa, el técnico, toma fotos y pide la firma de quien entrega.
4. «Recibir y crear la orden»: se crea la orden en «Recibido» y al cliente le llega «Recibimos tu …» con su folio, la fecha promesa y la liga para ver en qué va.
- Si la lectura es menor que la anterior, avisa (revisa la captura).
- Si el equipo regresa dentro de la garantía de su última orden entregada, avisa y la orden queda como garantía (cuenta como retrabajo en el Dashboard de Órdenes).

## La orden de taller
- Pestaña «Taller»: el equipo, la fecha promesa (en rojo si ya pasó), la recepción con fotos y firma, las lecturas («Anotar lectura»), las refacciones pedidas y el margen (lo cobrado menos el costo de refacciones y del Catálogo).
- **Cotizar**: en Cotizaciones de la orden, con «Mano de obra (hora)» y las refacciones. Al mandarla, la orden pasa sola a «Esperando autorización».
- **Autorizar por partes**: en la liga de la cotización el cliente palomea lo que autoriza. Solo lo autorizado pasa a la orden. Al aceptar, la orden pasa sola a «Esperando refacción» (si hay refacciones pedidas que no han llegado) o a «En reparación».
- **Refacciones**: «Pedir refacción» con proveedor, costo y cuándo llega. «Llegó» la marca; al cliente le llega el aviso y, si era la última, la orden pasa a «En reparación».
- **Listo para entregar**: al cliente le llega «Tu … está listo», con el total y la liga.
- **Entregado**: se cierra como cualquier orden (quién recibió y horas reales) y la orden guarda su garantía (3 meses por omisión), que se ve en la pestaña «Taller» como «Garantía hasta …».
- En el tablero de Órdenes, la tarjeta de taller muestra el identificador, el técnico, la fecha promesa, los días en la etapa y la refacción que espera.
- Los avisos salen por WhatsApp si el cliente escribió en las últimas 24 horas; si no, queda una nota en la orden para avisarle a mano.

## Taller de uso interno (los equipos de tu empresa)
- «Taller de uso interno» viene con el módulo Taller (Ajustes › Tu empresa › Módulos); solo marca tu empresa en Ajustes › Tu empresa › «Uso interno».
- Recibe sus equipos igual que los de un cliente, eligiendo como cliente a un contacto de tu empresa: misma recepción, órdenes, etapas, refacciones y mantenimientos por fecha o por uso.
- No se le manda ningún aviso ni la encuesta: en la orden queda la nota «Uso interno». No necesita cotización: pásala de etapa tú.
- En Servicio › Equipos, el filtro «De clientes / Uso interno» y la columna «Gastado» (refacciones + horas de trabajo × el costo por hora de Informes › Rentabilidad; al pasar el mouse ves el detalle).
- Dali: «¿cuánto llevamos gastado en la grúa 3?».

## Lo que ve el cliente
En su liga ve la etapa, la fecha promesa, la refacción que se espera, cómo se recibió (falla, lectura, hoja, fotos y firma) y sus cotizaciones. En su portal (/cliente) puede anotar los km u horas de sus equipos.

## Mantenimiento por uso
En Servicio › Mantenimientos, con un equipo que tiene medidor, «Y/o cada» N km u horas: la orden se genera por fecha o por uso, lo que llegue primero. El uso de hoy se estima con el promedio de sus lecturas y avisa con 5 % de anticipación.

## Con la IA
- Dali: «¿qué le hicimos al ABC-123?», «¿qué equipos llevan más de 3 días esperando refacción?», «¿qué órdenes ya pasaron su fecha promesa?».
- Atención a clientes (Agentes IA › Agentes listos › Qué atiende › Taller; en la tarjeta «Taller» de esta pantalla está la liga): contesta «¿ya está mi carro?» con la etapa, la fecha promesa, la refacción que se espera y la liga de su orden; agenda su entrada al taller, anota su kilometraje y revisa la garantía si volvió a fallar. Solo ve los equipos de quien escribe y nunca aprueba una cotización por el chat. Ver [[agentes_atencion_clientes]].
- Atención a prospectos pide los datos del equipo según su tipo.
