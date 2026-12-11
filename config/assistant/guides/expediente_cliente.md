---
key: expediente_cliente
title: Expediente del cliente (pestaña Archivos)
areas: [clients, sales, service]
keywords: [archivos, archivo, expediente, expediente del cliente, documentos, documentos del cliente, adjuntos, adjuntos de la conversacion, archivos del caso, archivos de la organizacion, archivos del contacto, donde quedan los archivos, donde esta el archivo que mando, pdf que mando el cliente, fotos que mando, subir archivo, subir documento, categoria de archivo, categorias de archivos, clasificar archivo, contrato, factura, identificacion, ine, plano, evidencia, constancia, visible al cliente, compartir archivo con el cliente, mis documentos, portal del cliente, guardar en el expediente, quitar del expediente, borrar archivo, mover archivo a otro caso, mandar archivo al cliente, google drive, drive, conectar drive, subir a drive, agregar liga, liga, link, google docs, google sheets, hoja de google, elegir de drive, buscar en drive, nuevo documento, crear documento, nueva hoja de calculo, crear hoja de calculo, nueva presentacion, documento de google, tamano maximo, cuanto pesa, archivo muy grande, tipos de archivo, exe, zip, no me deja subir]
pages: [case, organization, contact, organization_catalogs, conversations, client_portals]
sources: [app/javascript/dashboard/components/clientFiles/*.vue, app/controllers/api/v1/accounts/client_files_controller.rb, app/services/client_files/*.rb, app/models/client_file.rb, app/views/public/client_portals/show.html.erb, app/services/assistant/client_file_tools.rb, app/services/assistant/client_link_tools.rb, app/services/google_drive/*.rb, app/services/upload_rules.rb]
reviewed: 2026-12-11
---
## Para qué sirve
Tener en un solo lugar todos los archivos de un cliente, vengan de donde vengan, sin buscar en qué caso, tarea o conversación quedó cada uno. Nada se copia: cada archivo sigue en su lugar y el expediente lo muestra.

Lo que tu equipo sube a mano y lo que el cliente sube en «Mis documentos» NO se queda en Kontrolya: va al Google Drive de tu empresa, en la carpeta Kontrolya / cliente / caso, y aquí queda la liga. Así los documentos sensibles son de tu empresa y las hojas y documentos de Google se abren y editan en Google. Lo que llega por las conversaciones y las evidencias de campo sí se guardan en Kontrolya ([[tu_empresa]] › «Almacenamiento y archivos»).

Entra solo:
- Lo que el cliente manda por sus conversaciones (WhatsApp, correo, chat o el portal de casos): documentos, imágenes y videos.
- Lo que una persona del equipo le manda por la conversación; las notas privadas con archivo entran como internas.
- Lo que el cliente sube en las tareas de su portal y en «Mis documentos».
- Las fotos y archivos de la bitácora de la orden de trabajo, las evidencias de los reportes, los comprobantes de pago y las constancias de vencimientos.

No entran solos los audios y notas de voz, los stickers, las ubicaciones, lo que mandan las campañas, los bots o las automatizaciones, ni el chat interno del equipo. Si el mismo archivo llega dos veces (por WhatsApp y por correo), se ve una sola vez.

## Dónde está
- En el caso: «Más ▾» › «Archivos». Muestra los archivos de ese caso.
- En la organización ([[organizations]]): pestaña «Archivos». Muestra los de la organización, sus contactos y todos sus casos.
- En el contacto ([[contacts]]): pestaña «Archivos». Muestra los suyos y los de sus casos.
- Las categorías: [[organization_catalogs]] › «Categorías de archivos» (las cambia el Administrador).
- En la conversación: clic derecho sobre un mensaje con archivo › «Guardar en el expediente».
- El cliente ve los suyos en su portal, en «Mis documentos» ([[client_portals]]).

## Cómo se hace
### Ver y buscar
1. Abre la pestaña «Archivos» del caso, la organización o el contacto.
2. Busca por nombre o filtra por Categoría, Origen (Conversación, Portal, Orden de trabajo, Reportes, Pagos, Subido aquí…) y Quién (Lo mandó el cliente o Nosotros).
3. En «Agrupar por» elige Origen, Caso, Categoría o Sin agrupar. En la organización y el contacto empieza agrupado por caso.
4. Clic en el nombre o la miniatura para verlo; «Descargar» lo baja (en lo que está en Drive o es una liga dice «Abrir» y se abre en Google con sus permisos). Si vino de una conversación, «Ver la conversación» te lleva a ella; el folio te lleva al caso.

### Subir un archivo (a Google Drive)
1. Antes, el Administrador conecta el Google Drive de la empresa en [[tu_empresa]] › «Almacenamiento y archivos» › «Conectar Google Drive» (mejor una cuenta o unidad compartida de la empresa, no la de una persona).
2. En la pestaña «Archivos», «Subir archivo».
3. Elige el archivo: PDF, Word, Excel, PowerPoint, CSV, texto o imágenes, de hasta 10 MB. Programas (.exe…), comprimidos (.zip, .rar), páginas (.html), .svg y archivos con macros (.docm, .xlsm) no se aceptan, y un archivo que dice ser PDF pero por dentro es otra cosa se rechaza.
4. Su categoría y, en la organización o el contacto, el caso al que va (o «Sin caso»). Marca «El cliente lo ve en su portal» si se lo quieres compartir.
5. «Guardar». Se guarda en tu Drive en Kontrolya / organización (o contacto) / folio del caso.

Sin Drive conectado, «Subir archivo» y «Nuevo» no salen y la pestaña te lo avisa; mientras, usa «Agregar liga».

### Agregar una liga o buscar en Drive
- «Agregar liga»: pega la liga de un Google Doc, una hoja de Google Sheets, un archivo de Drive o cualquier página, con un nombre si quieres. No se guarda nada en Kontrolya, solo la liga.
- Dentro de «Agregar liga», «Buscar en Drive» abre el selector de Google con el Drive de la empresa: escoges uno o varios archivos que ya están ahí y no tienes que copiar la liga. Solo sale si tu servidor tiene configurado el selector de Google; si no, pega la liga.

### Crear un documento, hoja de cálculo o presentación
1. En la pestaña «Archivos», «Nuevo» y escoge Documento, Hoja de cálculo o Presentación.
2. Ponle nombre y, abajo en «Dónde va», la categoría, el caso (si estás en la organización o el contacto) y si el cliente lo ve en su portal.
3. «Crear y abrir»: se crea vacío en el Google Drive de la empresa, en la carpeta de donde estás (Kontrolya / cliente, o Kontrolya / cliente / caso si es de un caso), queda en el expediente y se abre en otra pestaña para que empieces.
Necesita el Drive de la empresa conectado.

### Clasificar, mover y compartir
- Categoría: el combo de cada archivo. Lo que llega por conversación o portal entra «Sin clasificar».
- Caso: el combo de caso lo mueve a otro caso del mismo cliente o lo deja «Sin caso».
- «Visible al cliente»: aparece en «Mis documentos» de su portal. Lo que mandó el cliente ya lo ve siempre.
- Si una conversación se liga después a un caso, sus archivos que no tenían caso pasan solos a ese caso.

### Guardar desde la conversación
1. En la conversación, clic derecho sobre el mensaje con el archivo.
2. «Guardar en el expediente». Sirve para lo que no entra solo (un audio, algo de una campaña) o para regresar uno que se había quitado.

### Quitar o borrar
- «Quitar del expediente»: deja de verse aquí, pero el archivo sigue donde nació (la conversación, la tarea…). Es lo que sale en todo lo que no se subió en la pestaña.
- «Borrar»: solo en lo que se subió o se ligó en la pestaña «Archivos», y solo quien lo agregó o el Administrador. Se quita del expediente; el archivo sigue en tu Google Drive.

### Lo que ve el cliente en su portal
1. En su portal, la sección «Mis documentos» muestra lo que él nos mandó y lo que marcamos visible, con fecha, categoría y caso.
2. Con «Subir documento» nos manda un archivo (documentos o imágenes de hasta 10 MB); va al Drive de tu empresa y entra a su expediente como «Portal · Mis documentos». Si su organización tiene varios contactos, antes elige quién es. Sin Drive conectado no le sale «Subir documento».
3. Lo que está en tu Drive él lo descarga desde su portal (Kontrolya se lo trae; él no necesita acceso a tu Drive). Los Docs de Google le llegan en PDF y las hojas en Excel.

### Con Dali
- «¿Qué archivos mandó Acme este mes?», «busca el contrato de Grupo Sureste»: te lista los archivos (los que puedes ver).
- «Mándale a Mario el contrato»: te deja la tarjeta «Mandar archivo» con el archivo, el cliente y la bandeja, y el mensaje que lo acompaña; al confirmar se manda por su conversación más reciente y queda visible al cliente. Si está en Drive, Kontrolya lo trae y lo adjunta (hasta 16 MB); si es una liga, manda la liga. Si pasaron más de 24 h en WhatsApp, te avisa que no se puede.
- «Agrega al expediente de Acme esta hoja https://docs.google.com/…»: te deja la tarjeta «Agregar liga al expediente»; al confirmar queda en su pestaña «Archivos».
- «Créale una hoja de cálculo de inventario al caso de Acme»: te deja la tarjeta «Crear documento en el expediente»; al confirmar se crea en su carpeta del Drive y te da la liga para abrirlo.
- En Dali · Constructor puedes pedir las categorías de tu giro («mis clientes me mandan constancias y planos»).

## Quién puede
- Ves los archivos de los casos que ves y, sin caso, los de los clientes que ves (con «Solo lo suyo», solo los tuyos).
- Subir, clasificar, mover y quitar: quien puede escribir en el caso o en Clientes.
- Las categorías las cambia el Administrador.
