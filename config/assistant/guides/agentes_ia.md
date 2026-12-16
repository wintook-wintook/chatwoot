---
key: agentes_ia
title: Agentes a medida (Agentes IA)
areas: [ai_agents]
keywords: [agente ia, agentes ia, agentes a medida, nuevo agente, crear agente, entrenamiento, asistente de agentes, recursos, ficha del agente, ficha de agente ia, agente y canal, fuentes de datos, agenda, tickets, archivos, bienvenida, preguntas, datos del negocio, variables, reglas, probar y crear, listo para atender, versiones, restaurar version, probar agente, probar fuentes, pruebas y diagrama, publicar cambios, galeria, prompts publicados, bajar de la galeria, publicar prompt, canal del agente, bandeja del agente, bot de seguimientos, rutas, en construccion, contexto ia, mensajes seguidos, esperar mensajes seguidos, imagenes, sinonimos, motor 1.0, en prueba]
pages: [ai_agents, trackings, agent_tester]
sources:
  - app/javascript/dashboard/routes/dashboard/settings/trackingTemplates/*.vue
  - app/javascript/dashboard/views/contactTrackings/AgentWorkspace.vue
  - app/javascript/dashboard/views/contactTrackings/Assistant.vue
  - app/javascript/dashboard/views/contactTrackings/ficha/*.vue
  - app/javascript/dashboard/views/contactTrackings/agents/*.vue
  - app/javascript/dashboard/i18n/locale/es/trackingTemplates.json
  - app/javascript/dashboard/i18n/locale/es/trackingAssistant.json
reviewed: 2026-12-15
---
## Para qué sirve
Un agente a medida es un asistente que le escribe a tus clientes y les contesta en tu nombre, armado a tu gusto. Cada agente tiene un nombre, un objetivo, la bandeja (canal) donde trabaja y su Entrenamiento: las instrucciones que sigue y los temas que atiende, con la fuente de la que saca cada respuesta. Los usan los seguimientos, las campañas de agentes IA y las reglas de automatización.
Esta guía es del Motor 1.0 (el de siempre). Los agentes armados con el Motor 2.0 están en la misma lista: ver [[agentes_motor2]]. Los puestos ya empaquetados (prospectos, clientes, vendedor de campaña, cobranza) están en [[agentes_listos]].

## Dónde está
Agentes IA › Agentes a medida ([[ai_agents]]). Arriba hay tres pestañas:
- «Agentes»: la lista con Nombre, Objetivo, Canal, Acciones y Actualizado (los del Motor 2.0 llevan la etiqueta «2.0» y los que están en prueba, «En prueba»). Se busca por nombre y se filtra por etiqueta y por canal. Los administradores ven además la columna «Revisión» (verde «con temas», gris «conversacional» o «sin Entrenamiento», rojo «no ejecuta» si tiene errores).
- «En construcción»: agentes que se están armando con el Asistente y no se han creado. Se retoman o se borran.
- «Recursos»: el catálogo del motor (cada directiva con su estado en tu cuenta y su nombre exacto para copiar) y las frases de clientes.
Al abrir un agente entras a su espacio. El administrador ve las pestañas «Recursos», «Entrenamiento», «Pruebas y diagrama», «Probar fuentes» y «Versiones». Quien no es administrador ve «Ficha de Agente IA» y «Versiones». Sin el módulo «Agentes de IA» (Ajustes › Tu empresa › Módulos) el botón «Agentes IA» sigue en el menú, pero al abrirlo sale «El módulo «Agentes de IA» no está activo»: el Administrador ve «Prender el módulo»; los demás, «Consulta con tu Administrador para que lo active.». Las cuentas de antes lo tienen prendido; las nuevas nacen sin él. Dali, la IA de apoyo, las campañas, las bases de conocimiento y el Centro de ayuda no dependen de él.

## Cómo se hace
### Crear un agente
1. En Agentes IA › Agentes a medida pulsa «Nuevo agente».
2. Elige cómo empezar. Con el Motor 1.0: «Con el Asistente (conversar, pegar o importar)» o «Bajar de la Galería». Al final está «Motor 2.0 (beta): ficha con habilidades y probador» (ver [[agentes_motor2]]). Quien no es administrador solo tiene «Formulario en blanco».
3. «Con el Asistente» abre la pestaña «Recursos» con su lista a la izquierda: «Agente y canal», «Fuentes de datos», «Agenda», «Tickets», «Archivos», «Bienvenida», «Preguntas», «Datos del negocio», «Variables», «Reglas» y «Probar y crear». Marca lo que va a usar tu agente; con eso se arma todo lo demás.
4. En «Agente y canal» pon el nombre, el objetivo, el «Nombre que verá el cliente», el trato y el tono, el «Canal», el «Tiempo entre intentos», el «Núm. intentos» y, en WhatsApp, la «Plantilla de WhatsApp por intento» (siempre a la vista, con su vista previa). En correo hay «Firma del correo».
5. En «Probar y crear» prueba al agente antes de crearlo y pulsa «Crear agente». Arriba ves «Listo para atender» con lo que le falta.
Si prefieres armarlo platicando, el Asistente escribe el Entrenamiento; también puedes pegar un prompt o usar «Crear desde instrucciones (.md)» y al final pulsar «Crear el Agente IA».

### Afinar un agente que ya existe
1. En «Recursos» cambia lo que necesites y pulsa «Guardar ficha». Si un cambio pide tocar el Entrenamiento, sale en «Cambios para el Entrenamiento»: «Aplicar todos» lo aplica; nada cambia hasta que lo apliques.
2. En «Entrenamiento» editas las instrucciones con el Asistente o a mano. «Analizar» revisa el texto contra las reglas del motor, «Optimizar» propone una versión más corta y «Explicar selección» te dice qué hace un fragmento.
3. Pulsa «Publicar cambios»: queda guardado como una versión nueva.

### Esperar mensajes seguidos
En «Agente y canal» está «Esperar mensajes seguidos (segundos)». Si el cliente manda varios mensajes seguidos, el agente espera esos segundos y los contesta juntos en una sola respuesta. Con 0 contesta cada mensaje al momento, como siempre.

### Probarlo
1. En «Entrenamiento» usa «Probar sin enviar nada»: escribe una pregunta como la haría un cliente y ves a qué tema cae, en qué fuente busca y qué encuentra. No se envía ningún mensaje.
2. En «Pruebas y diagrama», «Probar el agente» corre una pila de pruebas con el motor real y ves el agente dibujado.
3. En «Probar fuentes» buscas como busca el agente: por parecido, en hojas exactas, en el ERP o en el foro.
4. Para probarlo como cliente, sin WhatsApp: pulsa «Poner en prueba» en su renglón de la lista y cualquier usuario lo prueba en [[agent_tester]]. Ver [[probador_agentes]].

### Volver atrás
1. En «Versiones» ves cada cambio, quién lo hizo y desde dónde (Alta, A mano, Asistente…); «Ver cambios» muestra las diferencias y «Comparar con» elige contra qué versión.
2. «Restaurar» regresa el agente a una versión anterior sin borrar nada: vuelve como una versión nueva.

### Bajar o publicar un prompt
1. En «Entrenamiento» pulsa «Prompts publicados» (o «Nuevo agente» › «Bajar de la Galería»).
2. Revisa uno y pulsa «Bajar a mi cuenta». Queda como un agente nuevo tuyo; adáptalo a tu negocio.
3. «Publicar prompt» deja que otras cuentas bajen una copia del tuyo. Solo lo puede hacer un usuario que el equipo de la plataforma autorizó.

## Reglas y límites
- Solo aparecen como canal las bandejas que tienen activo el Bot de Seguimientos en Ajustes › Integraciones ([[integrations]]).
- Con WhatsApp, cada intento necesita una plantilla aprobada.
- Si el cliente manda una foto o un video, el agente sabe que llegó una imagen y no supone lo que muestra.
- Los archivos se suben cuando el agente ya existe, en «Recursos» › «Archivos».
- Un saludo solo no se va al tema anterior, y los mensajes de hace más de 12 horas no cuentan para decidir el tema.
- Agentes a medida es otro motor: lo de [[seguimiento_ia]] y [[agentes_listos]] no se configura aquí.

## Preguntas frecuentes
- ¿Cómo llega un agente a mis clientes? Con un seguimiento («Delegar seguimiento» › «Seleccionar agente entrenado»), con una campaña de Campañas › De agentes IA ([[campaigns]]) o con la acción «Asignar Agente IA» de una regla en Agentes IA › Automatización ([[automation]]).
- ¿Cómo contesta? En la conversación del seguimiento: le escribe al cliente en cada intento y, cuando el cliente responde, contesta según su Entrenamiento y las fuentes de la Base de Conocimiento que usan sus temas.
- ¿Por qué no puedo borrar un agente? Si tiene seguimientos activos, campañas o automatizaciones que lo usan, primero hay que quitarlo de ahí.
- ¿Por qué no veo el Entrenamiento? Solo lo ven y editan los administradores; los demás ven la «Ficha de Agente IA».
- El Asistente necesita la integración de OpenAI de la empresa.

## Quién puede
El área Agentes IA la ve el Administrador y, por omisión, el Supervisor solo para consultar. Crear o cambiar agentes pide el área Agentes IA en «todo». Recursos, Entrenamiento, Pruebas y diagrama, Probar fuentes, la Galería y restaurar versiones son solo para administradores. Vendedor, Técnico y Consulta no entran, salvo que el administrador lo cambie en Ajustes › Roles ([[roles]]).
