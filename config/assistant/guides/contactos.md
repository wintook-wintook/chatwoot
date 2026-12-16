---
key: contactos
title: Contactos y su ficha
areas: [clients]
keywords: [pendientes del contacto, que tenemos pendiente, tareas del contacto, tareas vencidas del cliente, sin siguiente paso, posponer tarea, no puedo borrar el contacto, no se puede borrar, borrar contacto con conversaciones, fusionar duplicado, contacto, contactos, nuevo contacto, crear contacto, ficha del contacto, editar contacto, filtrar, filtro, segmento, editar segmento, eliminar filtro, etiqueta, etiquetas, atributos personalizados, importar contactos, exportar contactos, csv, fusionar, duplicado, eliminar contacto, nota ia, nota para ia, notas, agregar nota, delegar seguimiento, nueva nota privada, mensaje, ordenar, columnas, ver detalles, pidio no ser contactado, no contactar, correo reboto, portal del cliente, filtrar por evento, bloqueado, identificador]
pages: [contacts, contact, custom_attributes, labels]
sources:
  - app/javascript/dashboard/routes/dashboard/contacts/**/*.vue
  - app/javascript/dashboard/routes/dashboard/contacts/**/*.js
  - app/javascript/dashboard/routes/dashboard/conversation/contact/ContactInfo.vue
  - app/javascript/dashboard/routes/dashboard/conversation/contact/ContactForm.vue
  - app/javascript/dashboard/routes/dashboard/conversation/contact/CreateContact.vue
  - app/javascript/dashboard/routes/dashboard/conversation/contact/ContactOptOutField.vue
  - app/javascript/dashboard/i18n/locale/es/contact.json
  - app/controllers/api/v1/accounts/contacts_controller.rb
  - app/controllers/api/v1/accounts/actions/contact_merges_controller.rb
  - app/actions/contact_merge_action.rb
  - app/policies/contact_policy.rb
reviewed: 2026-12-15
---
## Para qué sirve
Un contacto es una persona con quien habla tu empresa. Su ficha junta sus datos, su organización, sus conversaciones, casos, cotizaciones, tareas, equipos, contratos, eventos, notas y, con el módulo «Encuestas», sus encuestas.

## Dónde está
- Clientes › Contactos ([[contacts]]): la lista, con el buscador «Buscar contactos» (escribe y pulsa «Buscar» o Enter). En el menú también salen «Segmentos» (filtros guardados) y «Etiquetas» (los contactos de cada etiqueta).
- Columnas de la lista: «Nombre», «Dirección de correo electrónico», «Número de teléfono», «Organización» (la ligada, con su etapa, Prospecto o Cliente; el contacto ya no tiene campo «Empresa»), «Ciudad», «País», «Perfiles sociales», «Última actividad» y «Creado en». Pulsa el título de una columna para ordenar (todas menos Organización y Perfiles sociales). Salen 15 por página.
- Al pulsar el nombre de un contacto se abre su ficha; «Ver detalles» abre un panel a un lado sin salir de la lista.
- Pestaña «Archivos»: el expediente del contacto, con lo suyo y lo de sus casos. Ver [[expediente_cliente]].

## Cómo se hace
### Crear un contacto
1. En Clientes › Contactos pulsa «Nuevo contacto» (o «Nuevo contacto» en la barra de arriba).
2. Escribe el «Nombre completo» (es lo único obligatorio). La empresa no se escribe en el contacto: es su organización (ve «Convertir en prospecto» o «Ligar a una organización existente»).
3. En «Cómo contactarlo»: «Número de teléfono» (elige el código de país, por ejemplo +52; va en formato +52…) y «Dirección de correo electrónico».
4. En «Ubicación»: «País» y «Ciudad». Luego la «Descripción».
5. En «Redes sociales» usa «Agregar red» para las que tenga. Arriba puedes «Cambiar foto» (o «Quitar»).
6. Pulsa «Crear contacto». Si el teléfono o el correo ya son de otro contacto, te avisa y no lo crea.

### Editar un contacto
1. En su ficha pulsa «Editar».
2. Cambia los mismos datos del alta y pulsa «Guardar cambios».

### Filtrar y guardar el filtro
1. Pulsa «Filtrar» y elige el dato (Nombre, Correo electrónico, Número de teléfono, Identificador, País, Ciudad, Creado en, Última Actividad, Bloqueado, Evento o un atributo personalizado), la condición (por ejemplo «Igual a», «Contiene», «Está presente», «Es x días antes») y el valor.
2. «Evento» sirve para sacar a los que están (o no) en un evento con un estado, por ejemplo «Feria · Asistió».
3. Con un filtro puesto aparece «Guardar filtro»: ponle nombre y queda en el menú como segmento.
4. Al abrir un segmento salen «Editar segmento» (cambiar sus condiciones) y «Eliminar filtro» (borrar el segmento).
5. Con filtro o etiqueta aparece «Asignar Agente IA» para mandar a esos contactos con un agente IA.

### Usar la ficha
1. Arriba: correo, teléfono, «Responsable fijo», «Etiquetas» (con «Agregar») y los botones «Mensaje» (conversación nueva con el cliente), «Nueva nota privada» (conversación interna, el cliente no la ve) y «Editar», y «Portal del cliente» (su enlace, en un menú: «Copiar enlace», «Abrir», «Renovar» y «Desactivar»; sin enlace, «Crear enlace», que además lo copia; si tiene organización es el de la organización). En «⋯» están «Fusionar contacto» y «Eliminar contacto».
2. Si el cliente pidió no ser contactado sale el aviso «Pidió no ser contactado» (con «Quitar» para volver a contactarlo); si su correo rebotó sale «Su correo rebotó» (se quita al corregir el correo).
3. A la izquierda: «Delegar seguimiento» (un agente IA le da seguimiento por ti), su «Organización» (con su etapa), «También trabaja con» (otras organizaciones con su papel; ver [[organizations]]) y sus «Datos»: Ubicación, Alta, Último contacto, Descripción y los atributos personalizados. Ya no hay «Empresa»: la empresa del contacto es su organización.
4. Pestañas por área, como el menú: «Resumen», «Pendientes (N)», «Conversaciones», «Ventas» (con sus partes Cotizaciones, Contratos y Eventos), «Servicio» (Casos y Equipos), «Notas» y, solo con el módulo «Encuestas», «Encuestas» (lo que contestó, las pendientes con su liga, «Mandar encuesta», «Llenar con el cliente» y «Analizar con Dali»; ver [[encuestas]]). Pendientes, Cotizaciones, Casos y Equipos solo salen si tu empresa usa casos (sin ellos no salen «Pendientes» ni «Servicio»). Lo elegido queda en la dirección, así que una liga puede abrir directo una parte.
5. El Resumen muestra arriba la línea de sus pendientes (por ejemplo «2 vencida(s) · 1 para hoy · Lo que sigue: Llamar, 15 ene»; si no hay nada, «Sin siguiente paso»; clic abre «Pendientes») y luego «Conversaciones abiertas», «Casos abiertos», «Oportunidades en curso», la «Próxima tarea» y la «Actividad reciente».
6. Para crear algo para el contacto usa su pestaña: «Nuevo caso» (en Casos, con «Ver también los cerrados»), «+ Cotización», «Nuevo equipo» y «Nuevo mantenimiento» (en Equipos) o «Nuevo contrato».
7. «Pendientes» (como la del caso) dice qué onda con sus tareas: arriba la misma línea del Resumen y «+ Nueva tarea» (ya con el contacto puesto; con hora queda agendada y con «Se repite», que se repite). Abajo eliges «Tareas», «Agendadas», «Esperando al cliente» (solo si hay; con «Recordarle») o «Se repiten». Las tareas salen por urgencia: Vencidas, Hoy, Próximas y Sin fecha, las suyas sin caso y las de sus casos; cada una con «Reportar avance», «Posponer» («Para mañana» o «Para la próxima semana»: mueve la fecha), «Abrir el caso» y ✓ «Concluir» (pide el reporte de cierre). Clic en el título abre su historial. Al final, «Ver concluidas y reportes» (cerrado de entrada).
8. En Notas escribe en «Agregar una nota» y pulsa «Agregar» (o Shift + Enter). Cada nota tiene «Editar nota» y «Eliminar nota».
9. Los equipos y contratos de la empresa que no son de un contacto («Sin contacto (de la empresa)») se dan de alta y se editan en la página de su organización ([[organizations]]).
9. «Regresar» (arriba) te devuelve a la pantalla de donde venías.

### Fusionar un duplicado
1. En la ficha del contacto que sobra pulsa «⋯» › «Fusionar contacto».
2. En «Contacto que se queda» busca el contacto que se mantiene y pulsa «Fusionar contactos».
3. El contacto donde estabas se elimina y todo lo suyo pasa al que se queda: conversaciones, mensajes, notas, casos, tareas, cotizaciones, contratos, equipos, mantenimientos, asistencias a eventos y seguimientos. También los datos que le falten, incluido el responsable fijo y la organización (si los dos tienen un mismo dato, gana el del que se queda).
4. Si los dos estaban en el mismo evento o campaña, se conserva solo el registro del que se queda.
5. Fusionar pide poder editar en Clientes; con «solo lo suyo» solo puedes fusionar contactos que te tocan.

### Marcar la nota IA
1. Abre el panel del contacto («Ver detalles» en la lista, o el panel del contacto en una conversación) y pulsa el ícono «Notas».
2. En la nota que quieras pulsa «Marcar como nota para IA». Solo hay una por contacto: lo que diga la usa el agente de «Delegar seguimiento».

### Importar y exportar
1. «Importar»: sube un «Archivo CSV» (hay «Descargar un ejemplo de CSV.») y pulsa «Importar». Te llega un correo cuando termina.
2. «Exportar»: confirma con «Sí, exportar». Si tienes un filtro puesto exporta solo los filtrados; si no, todos. Te llega un correo con el archivo.

### Eliminar un contacto
1. En su ficha pulsa «⋯» › «Eliminar contacto» (solo Administrador).
2. Solo se borra si no tiene historia del negocio (desde 2026-12-09). Si tiene conversaciones, llamadas, casos, tareas, citas, reportes, tareas que se repiten, cotizaciones, contratos, equipos, mantenimientos, presupuesto de ventas, visitas o paradas de ruta, unidades de las que es dueño, cuenta en Cobranza, pagos, obligaciones, documentos, viáticos, encuestas contestadas o asistencias a eventos, no se borra y el aviso dice lo que tiene («No se puede borrar: tiene 3 conversaciones, 1 caso y 2 cotizaciones…»).
3. Si es un contacto duplicado, usa «⋯» › «Fusionar contacto»: todo lo suyo (también ruta, cobranza, viáticos, encuestas y sus organizaciones) pasa al que se queda y el duplicado se borra.
4. Lo que solo tiene sentido con el contacto (su liga con las bandejas, sus seguimientos y agentes, su enlace del portal, «También trabaja con») se borra con él.

## Límites
- «Importar» y «Eliminar contacto» solo los ve el Administrador. «Exportar» lo ve quien tiene el permiso «Exportar» y acceso a Clientes.
- El teléfono debe llevar el código de país (+52…) o quedar vacío.

## Dudas frecuentes
- ¿Dónde se crean los atributos personalizados y las etiquetas? En Catálogos › Otros › Atributos personalizados ([[custom_attributes]]) y Catálogos › Otros › Etiquetas ([[labels]]) (administrador). Los valores se llenan en «Datos» de la ficha.
- ¿Cómo lo ligo a una empresa? En la ficha, bloque «Organización». Ver la guía «Organizaciones».
- No encuentro a un contacto: con «Solo lo suyo» en Clientes solo ves los tuyos (ver abajo). Si la búsqueda no da nada sale «No se encontraron contactos que coincidan con tu búsqueda».

## Quién puede
Con Clientes en «Todo» ves y cambias todos los contactos; con «Solo lo suyo», los que tienen una conversación o un caso tuyo, de los que eres responsable fijo o de las organizaciones a tu cargo (también en los filtros; la ficha de otro no abre ni con su liga, salvo la del cliente de una conversación, tarea, cotización, contrato o visita tuya). Con «Solo lo suyo», el contacto que creas queda con tu nombre como responsable fijo, para que lo sigas viendo; si su teléfono o correo ya es de un cliente de otra persona, sale «Ese cliente ya está registrado con otra persona. Pídele a tu Administrador que te lo asigne.» (no se muestra de quién es); con «Ve todo (sin cambiar)» solo consultas. «Fusionar contacto» pide «Todo» o «Solo lo suyo». «Eliminar contacto» e «Importar» solo los tiene el Administrador; «Exportar», quien tiene el permiso «Exportar». Cambiar el responsable fijo pide el permiso «Asignar a otra persona».
