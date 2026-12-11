---
key: clientes
title: Clientes, panorama general
areas: [clients]
keywords: [tambien trabaja con, varias organizaciones, varias empresas, clientes, cliente, menu de clientes, obligaciones, segmentos, buscar, busqueda, lupa, ctrl k, encontrar, contacto, contactos, organizacion, organizaciones, empresa, prospecto, prospectos, publico en general, contrato, contratos, dashboard de clientes, responsable fijo, ficha del cliente]
pages: [organizations, contacts, contracts, organization, contact, clients_dashboard, contract_types, obligations_board, business_modules]
sources:
  - app/javascript/dashboard/components/layout/config/sidebarItems/v2/index.js
  - app/javascript/dashboard/routes/dashboard/contacts/routes.js
  - app/javascript/dashboard/routes/dashboard/organizations/routes.js
  - app/javascript/dashboard/routes/dashboard/contracts/routes.js
  - app/services/access/grant.rb
reviewed: 2026-12-09
---
## Para qué sirve
El área Clientes junta a la gente y a las empresas con las que trabajas:
- Contacto: una persona con quien se habla (por WhatsApp, correo, etc.).
- Organización: la empresa o el público en general detrás de uno o varios contactos. Tiene etapa: Prospecto o Cliente. Es «la empresa» del contacto: el contacto ya no tiene un campo «Empresa» aparte.
- Contrato: un servicio que el cliente paga cada cierto tiempo (monitoreo, iguala, licencia, póliza…).

## Dónde está
En el menú Clientes, en este orden (al entrar abre Organizaciones):
- Clientes › Organizaciones ([[organizations]]): prospectos y clientes (guía «Organizaciones»).
- Clientes › Contactos ([[contacts]]): las personas, con su ficha completa (guía «Contactos»). Debajo salen sus «Segmentos» (filtros guardados) y «Etiquetas».
- Clientes › Contratos ([[contracts]]): los servicios recurrentes (guía «Contratos»).
- Clientes › Obligaciones ([[obligations_board]]): solo con el módulo «Despacho contable» (Ajustes › Tu empresa › Módulos): las obligaciones del mes por cliente, los documentos que manda y la pestaña «Pagos del cliente». Ver [[obligaciones]] y [[pagos_clientes]].
- Clientes › Opinión de clientes ([[survey_results]]): solo con el módulo «Encuestas»: cómo te califican tus clientes (guía [[encuestas]]).
- Informes › Dashboard de clientes ([[clients_dashboard]]): cuántos prospectos y clientes hay y cuánto tardan en comprar (guía «Dashboard de clientes»).
- Los tipos de contrato están en Catálogos › Ventas › Tipos de contrato ([[contract_types]]).

## Cómo se hace
### Encontrar a un cliente rápido
1. Pulsa la lupa «Buscar» en la barra de arriba o usa Ctrl + K (Cmd + K en Mac).
2. Escribe al menos 3 letras: nombre, folio, RFC o algo de la descripción.
3. Busca en contactos, organizaciones y casos, en todos sus datos (correo, teléfono, RFC, notas, atributos…), y te dice dónde apareció.
4. Usa las pestañas Contactos, Organizaciones o Casos para ver solo ese tipo; muévete con ↑ ↓ y abre con Enter. Lo último que abriste queda en «Abiertos hace poco».
El detalle completo está en la guía de la barra de arriba.

### Dar de alta un contacto rápido
1. Pulsa «Nuevo contacto» en la barra de arriba (o en Clientes › Contactos).
2. Llena al menos el «Nombre completo» y pulsa «Crear contacto». Lo demás está en la guía «Contactos».

## Dudas frecuentes
- ¿Un contacto puede ser de varias empresas? Sí: su organización principal y, en su página, «También trabaja con» (ver [[organizations]]).
- ¿Dónde veo todo lo de un cliente? En la ficha del contacto (pestañas Resumen, Pendientes —sus tareas por urgencia—, Conversaciones, Ventas —Cotizaciones, Contratos, Eventos—, Servicio —Casos, Equipos—, Notas y, con el módulo «Encuestas», Encuestas) o en la página de su organización, que junta lo de todos sus contactos.
- ¿Qué es el responsable fijo? La persona a la que le llegan siempre las conversaciones y los casos nuevos de un contacto. Ver la guía «Responsable fijo».
- ¿Cómo paso un contacto a otra empresa? En su ficha, bloque «Organización» › «Cambiar de organización». Ver la guía «Organizaciones».

## Quién puede
Depende del nivel de tu rol en el área Clientes: «Todo» ve y cambia todo; «Solo lo suyo» ve y cambia solo sus clientes (los contactos con una conversación o un caso suyo, de los que es responsable fijo o de las organizaciones a su cargo); «Ve todo (sin cambiar)» solo consulta; «No entra» no ve el área. Por omisión Supervisor tiene «Todo», Vendedor y Técnico / Soporte «Solo lo suyo» y Consulta no entra. Los contratos también se ven con acceso a Ventas.
