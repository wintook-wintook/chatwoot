---
key: agentes_motor2
title: Agentes a medida con Motor 2.0
areas: [ai_agents]
keywords: [motor 2.0, motor 2, agente 2.0, pasar a 2.0, regresar a 1.0, corregir esta respuesta, nuevo motor, habilidades, que sabe, que hace, ofertas escalonadas, becas, descuentos, preguntas, datos del cliente, citas, casos, archivos, pasar a una persona, probador, probar agente, pulgar abajo, corregir respuesta, entrenador, ya lo corregi, fuente, kontrolya, reporte, pruebas guardadas, correr todas, versiones, deshacer, motor 1.0, poner en prueba, en prueba, contexto, trato, de tu, de usted, activar en su bandeja, para atender le falta, guardar como prueba]
pages: [ai_agents, trackings, agent_tester]
sources:
  - app/javascript/dashboard/views/motor2/*.vue
  - app/javascript/dashboard/views/motor2/*.js
  - app/javascript/dashboard/components/widgets/conversation/bubble/Motor2Feedback.vue
  - app/javascript/dashboard/i18n/locale/es/motor2.json
  - app/services/motor2/**/*.rb
reviewed: 2026-12-09
---
## Para qué sirve
El Motor 2.0 es la forma nueva de armar un agente a medida. En lugar de un prompt técnico con rutas, el agente se arma con una ficha: quién es, qué sabe (sus fuentes), qué hace (sus habilidades), sus reglas y las instrucciones de la empresa en texto libre. El modelo decide la plática y el motor pone las reglas: el orden de las ofertas, no inventar precios ni ligas, no confirmar una cita que no se creó.
Los agentes 2.0 están en la misma lista que los de siempre y funcionan igual en seguimientos, campañas, asignación masiva y automatizaciones. Los agentes 1.0 siguen igual.

## Dónde está
Agentes IA › Agentes a medida ([[ai_agents]]). Los agentes 2.0 llevan la etiqueta «2.0». Al abrir uno ves el menú de la ficha a la izquierda (Agente, Qué sabe, Qué hace, Reglas, Instrucciones, Pruebas, Versiones) y a la derecha el probador, siempre a la vista. En el teléfono se cambia entre «Ficha» y «Probar».

## Cómo se hace
### Crear un agente 2.0
1. En Agentes IA › Agentes a medida pulsa «Nuevo agente» › «Motor 2.0 (beta): ficha con habilidades y probador» (al final del menú).
2. En Agente pon el «Nombre del agente (interno)», el «Nombre que ve el cliente», el «Objetivo», el «Contexto (opcional)» (a quién atiende y lo que conviene saber), el «Trato» («De tú» o «De usted») y el «Canal e intentos».
3. En Qué sabe marca las fuentes donde busca antes de dar un dato (artículos, hojas, documentos, foro). Tus respuestas predefinidas las consulta siempre: no se marcan. Los datos del negocio son de la empresa (se llenan en Agentes IA › «Cómo habla tu empresa» y los usan todos los agentes); abajo puedes poner los que solo aplican a este agente.
4. En Qué hace prende las habilidades que necesita y llena sus datos.
5. Pulsa «Crear agente». Si arriba aparece «Para atender le falta», arréglalo; «Activar en su bandeja» hace que atienda las conversaciones nuevas de esa bandeja.

### Pasar un agente de antes a 2.0
1. En Agentes IA › Agentes a medida pulsa «Nuevo agente» › «Motor 2.0 (beta): ficha con habilidades y probador» (al final del menú).
2. Arriba, en «¿Ya tienes este agente en el Motor 1.0?», elige el agente y pulsa «Pasar a 2.0».
3. Es el mismo agente: sigue en sus campañas, seguimientos y automatizaciones. Su Entrenamiento se acomoda en la ficha (instrucciones, datos del negocio, preguntas, ofertas). Revísala y pruébalo.
4. Desde ese momento sus conversaciones las contesta el Motor 2.0. «Regresar a 1.0» (arriba en la ficha) lo devuelve con su Entrenamiento de siempre.

### Las habilidades
- Preguntas y datos del cliente: pregunta uno a la vez y guarda lo que contesta (con valores permitidos si quieres).
- Ofertas escalonadas: becas, descuentos o plazos que da uno a la vez cuando el cliente dice que está caro. Nunca junta dos.
- Citas: ofrece horarios libres de las agendas con Google conectado y agenda, mueve o cancela.
- Casos: levanta un caso del tipo que elijas (con su prioridad, o «La del tipo») y le da el folio al cliente; dice cómo va.
- Archivos: los manda cuando los piden, con la bienvenida, en un intento, al agendar o al levantar un caso (se suben con el agente ya guardado).
- Pasar a una persona: cuándo deja la plática y a quién se la asigna.

### Probar y corregir
1. En el probador escribe como si fueras el cliente. No se guarda ni se manda nada.
2. Bajo cada respuesta ves qué hizo: en qué fuente buscó y qué encontró, qué dato guardó, qué oferta dio.
3. Si una respuesta está mal, pulsa 👎 y escribe qué estuvo mal y cómo debió responder. El entrenador te dice dónde está el error:
   - ✏️ En las instrucciones del agente: lo corrige solo, te dice «Ya lo corregí, pruébalo de nuevo» y puedes «Ver cambio» o «Deshacer».
   - 📚 En la fuente: te enseña lo que dice hoy y, si es una respuesta predefinida, ofrece «Arréglalo tú». Otras fuentes se corrigen donde viven.
   - 🔧 En el motor: algo que el motor todavía no sabe hacer. No lo puedes corregir tú: búscalo con tu Kontrolya; el reporte ya se mandó con la plática.
4. Si no está seguro, el entrenador te hace una pregunta antes de cambiar nada.

### Que lo prueben otros
Arriba en la ficha, «Poner en prueba» lo deja en Inicio › Probar agentes ([[agent_tester]]) para que cualquier usuario lo pruebe como cliente. Se ve «En prueba ✓». Ver [[probador_agentes]].

### Corregir en una conversación real
En una respuesta de un agente 2.0, el administrador ve «👎 Corregir esta respuesta». Escribe qué estuvo mal y contesta el mismo entrenador del probador; «Abrir el agente» lleva a sus pruebas.

### Pruebas y versiones
1. Cada corrección queda como prueba. También puedes guardar una plática con «Guardar como prueba».
2. En Pruebas, «Correr todas» vuelve a contestar cada una y dice si cumple lo esperado. Antes de corregir algo, el entrenador corre las que pasaban: si su cambio rompe alguna, no lo aplica.
3. En Versiones ves cada cambio (a mano, del entrenador o restaurado) y «Volver a esta» regresa a una anterior sin borrar nada.

## Preguntas frecuentes
- ¿Por qué el agente ya no repite los horarios, no insiste con el correo o no ofrece cita de inmediato? Es la «Plática guiada» del motor (todos los agentes listos): memoria de la plática, etapas, intentos en lugar de muros, entender el mensaje y datos tal cual de sus fuentes. Ver [[agentes_listos]].
- ¿Qué pasa con mis agentes de antes? Siguen igual, con el Motor 1.0, su Entrenamiento y sus rutas.
- ¿Por qué no dio el precio? Solo da precios, montos, ligas y fechas que encuentre en sus fuentes o en su ficha. Si no está, lo dice y ofrece pasarlo con una persona.
- ¿Quién contesta si una persona le escribe al cliente? El agente se hace a un lado (queda pausado).
- Los intentos cuando el cliente no contesta los escribe el agente 2.0 con su ficha; los tiempos y las plantillas de WhatsApp son los del canal.

## Quién puede
Crear, cambiar y probar agentes 2.0 es solo para administradores.
