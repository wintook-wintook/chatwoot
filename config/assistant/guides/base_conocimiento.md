---
key: base_conocimiento
title: Base de Conocimiento
areas: [ai_agents]
keywords: [base de conocimiento, fuente, fuentes, agregar fuente, sincronizar, contenido indexado, consola de busqueda, respuestas predefinidas, centro de ayuda, discourse, foro, google doc, google sheets, hoja de google, contpaqi, vectorizar, de donde saca la respuesta el agente, conocimiento del agente, que hay aqui, para que sirve la fuente, en que fuente busca, consultar en vivo, hoja en modo datos, hoja faq]
pages: [ai_agents, knowledge_sources, canned_responses, help_center, ready_agents]
sources:
  - app/javascript/dashboard/routes/dashboard/settings/knowledgeSources/*.vue
  - app/javascript/dashboard/routes/dashboard/settings/knowledgeSources/api.js
  - app/javascript/dashboard/i18n/locale/es/settings.json
reviewed: 2026-12-09
---
## Para qué sirve
La Base de Conocimiento junta la información de la que tus agentes IA sacan sus respuestas: tus respuestas predefinidas, los artículos del Centro de Ayuda, foros, documentos y hojas de Google. Cuando un cliente pregunta algo, el agente busca aquí por significado y contesta con lo que encuentra, en lugar de inventarlo.

## Dónde está
Agentes IA › Base de Conocimiento ([[knowledge_sources]]). Justo abajo, en el mismo menú, está el Centro de ayuda ([[help_center]]): sus artículos son una fuente más. Tiene las pestañas:
- Contenido indexado: todo lo que ya se puede buscar, con filtro por fuente y categoría y un buscador.
- Fuentes (con cuántas hay): una tarjeta por fuente, con su estado (Activo o Inactivo), la última sincronización y los botones para sincronizar, editar y borrar.
- Consola de Búsqueda (Fuentes): escribe una consulta y ves qué encontraría el agente.
Algunas empresas ven además pestañas de configuración o de conexión con su sistema administrativo, si la plataforma se las activó.

## Cómo se hace
### Saber qué fuentes hay
Hay dos fuentes que ya vienen y no se dan de alta:
- Respuestas predefinidas: las de Catálogos › Respuestas Predefinidas ([[canned_responses]]).
- Centro de Ayuda: los artículos de tu Centro de ayuda ([[help_center]]).
Y estas se agregan a mano: Discourse (un foro), Agente de Servicio CONTPAQi, y, si la empresa tiene activa la integración de Google, Google Doc y Google Sheets.

### Agregar una fuente
1. Pulsa «Agregar Fuente».
2. En «Tipo de fuente» elige Discourse, Agente de Servicio CONTPAQi, Google Doc o Google Sheets.
3. Escribe el «Nombre». Debe ser único: con ese nombre la llama el Entrenamiento del agente.
4. Llena los datos de ese tipo: en Discourse, la URL del foro, la API Key y el usuario; en Google Doc, la URL del documento; en Google Sheets, la URL de la hoja, si es FAQ o Datos, el rango y si se consulta en vivo («Consultar en vivo»).
5. Pulsa «Agregar fuente».
6. En la pestaña Fuentes pulsa «Sincronizar» para que se lea su contenido.

### Decir qué hay en cada fuente («¿Qué hay aquí?»)
Cada tarjeta de fuente tiene «¿Qué hay aquí y para qué sirve?». Los agentes nuevos (motor 2.0, como los de Agentes listos) lo leen para saber en qué fuente buscar cada cosa.
1. Si está vacío, la tarjeta enseña lo que se calcula de lo que tiene dentro: las categorías y algunos nombres de las respuestas predefinidas, las columnas de una hoja, los títulos de un documento.
2. Púlsalo («Cambiar qué hay aquí») para escribirlo tú, en una línea: qué tiene y para qué preguntas sirve. Por ejemplo: «Precios: el precio exacto por servicio y zona».
3. Pulsa «Guardar». Lo toman desde el siguiente mensaje.
El entrenador del Probador de agentes también puede proponerte este texto cuando un agente buscó en la fuente equivocada (ver [[probador_agentes]]).
Una hoja en modo «Datos» se busca exacto en sus filas: el número lo calcula el sistema, no lo inventa el agente.

### Probar qué encuentra
1. Abre la pestaña «Consola de Búsqueda (Fuentes)».
2. En «Consulta» escribe una pregunta como la haría un cliente y pulsa «Buscar». Verás los textos que el agente usaría.

## Preguntas frecuentes
- ¿Qué agentes la usan? Los Agentes a medida del Motor 1.0: cada tema de su Entrenamiento dice de qué fuente saca la respuesta (ver [[agentes_ia]]). Los del Motor 2.0 y los Agentes listos: las respuestas predefinidas siempre y, además, las fuentes que marques en su paso «Qué sabe», en el orden de consulta que elijas (ver [[agentes_listos]], [[ready_agents]]). Seguimiento IA («Delegar seguimiento») solo usa las respuestas predefinidas y la nota IA del contacto.
- ¿Por qué no sale mi respuesta predefinida? Revisa que la fuente esté activa y sincronizada. Para buscar por significado hace falta la integración de OpenAI de la empresa; sin ella la tarjeta lo avisa.
- Google Doc y Google Sheets usan la conexión de Google de la cuenta, y el documento debe poderse abrir con esa cuenta.
- Discourse no se sincroniza: se consulta en vivo.
- En la fuente CONTPAQi, la respuesta la redacta CONTPAQi y se entrega tal cual, con el enlace a su documentación; el tono del Entrenamiento no se aplica.
- Los datos que cambian seguido (precios, horarios, requisitos) conviene tenerlos en respuestas predefinidas: se editan en un solo lugar y el agente siempre usa lo último.

## Quién puede
La ven quienes tienen el área Agentes IA: el Administrador y, por omisión, el Supervisor solo para consultar. Agregar, editar, sincronizar o borrar fuentes pide el área Agentes IA en «todo» (por omisión, solo el Administrador).
