---
key: campanas_comunicar
title: Comunicar (mandar un aviso, felicitación, noticia o flyer a muchos clientes)
areas: [campaigns]
keywords: [politicas de meta, limite de marketing, meta no entrego, cuanto esperar para reenviar, comunicar, comunicado, aviso, avisar, felicitacion, feliz navidad, mensaje masivo, mandar un flyer, mandar flyer, flyer, solo informar, noticia a clientes, acuse de recibido, acuse, enterado, palomitas, palomitas azules, quien lo vio, visto, leido, entregado, repeticiones, repetir mensaje, mensaje programado, programar repeticion, no avisos, campana comunicar, navidad, mandar un aviso, otra fecha, flyer por whatsapp, enviar whatsapp a todos los clientes, ano nuevo, desear felicidades, dia de las madres, cambio de horario]
pages: [campaigns, contacts, labels]
sources: [app/javascript/dashboard/views/campaigns2/*.vue, app/controllers/api/v1/accounts/motor2_campaigns_controller.rb, app/services/tracking_campaigns/motor2_*.rb]
part_of: campanas_eventos
reviewed: 2026-12-28
---
## Para qué sirve
Mandar un mensaje a muchos clientes sin venderles nada: «Feliz Navidad», un aviso, una noticia o un flyer, y ver quién lo vio.

## Lo común a todas las campañas
1. En Campañas › De agentes IA ([[campaigns]]) pulsa «Agregar campaña» y elige el tipo; ya no se cambia.
2. Llena las pestañas. Abre en modo rápido; «Ver todos los ajustes», arriba a la derecha, enseña lo demás.
3. En «Pruébalo y lanza» la pruebas («Simular la campaña», «Chatear» o «Prueba real») y la lanzas con «Guardar y poner en curso».
- Por WhatsApp hace falta el módulo «Agentes de IA»; por correo no.
- Si la lanzaste y no sale, casi siempre es el horario: sin horario en la bandeja solo sale de 9 a 19 h, de lunes a viernes.
- El detalle de cada pestaña, cómo se prueba, los resultados, pausar y terminar está en la guía «Campañas» ([[campanas_eventos]]).

## Cómo se hace

### Comunicar algo: felicitación, noticia, aviso o flyer (Comunicar)
Para mandar algo sin perseguir nada: un «Feliz Navidad», una noticia, un cambio de horario, un flyer. La IA no vende, no ofrece ni insiste: contesta lo que pregunten solo con «La información» de la campaña y tus respuestas predefinidas (pestaña «Qué sabe»); si no sabe algo, lo pasa a una persona o solo lo dice, como elijas en «Cómo platica». A un «gracias, igualmente» contesta en corto.
Se arma como los Agentes listos, con las mismas pestañas y palabras. Una campaña nueva abre en **modo rápido** (solo lo esencial; lo demás queda con los valores recomendados) y el botón «Ver todos los ajustes», arriba a la derecha, enseña lo demás; «Volver al modo rápido» lo quita. Un borrador que abres con «Modificar» muestra todos los ajustes. Sus pestañas:
- **La campaña**: «Nombre de la campaña» y «¿Por dónde sale?» (bandeja de WhatsApp o de correo). Desde el 15 de diciembre de 2026 ya no se pide «Qué comunicas»: el nombre es lo que llena {{oferta}}, la variable de la plantilla de WhatsApp y el título en Resultados, así que escríbelo como lo leería tu cliente («Feliz Navidad», no «campaña-feliz-navidad»). Lo que la IA sabe para contestar va en «Qué sabe». Las campañas de Comunicar de antes que tenían «Qué comunicas» distinto del nombre lo siguen usando.
- **A quién**: la audiencia y cuántos son. Si el descanso entre campañas deja fuera a alguien, lo dice abajo: «12 de los que le llegan no la recibirán: otra campaña les escribió hace menos de 7 días». Las reglas de envío ya no están aquí: van en «Pruébalo y lanza».
- **Mensajes**: «Nombre que ve el cliente (opcional)» (así se presenta la IA cuando le contestan y, en correo, es el remitente; vacío, a nombre de tu empresa; no cambia tu plantilla), el primer mensaje, **cuándo sale** («En cuanto la lances» o «En otra fecha») y su plantilla (o su correo); abajo «¿Se repite?»: «+ Agregar repetición» (hasta 4). Cada repetición trae en su tarjeta «Sale el» (fecha y hora) y su plantilla; vacía usa la del primer mensaje. Por correo, cada repetición puede llevar su propio asunto («Asunto de este recordatorio», opcional; vacío, el de la campaña; desde el 18 de diciembre de 2026). Cada correo sale con el asunto de esta campaña aunque el contacto ya tuviera conversación de otra campaña. Por WhatsApp el flyer va en el encabezado de la plantilla (Catálogos › Plantillas de WhatsApp).
   - «¿A quién le llegan?»: «Solo a quien no lo ha visto» (de entrada: en cuanto salen las palomitas azules, contesta o da clic en una liga, ya no le llegan más) o «A todos, en cada fecha» (por ejemplo, un recordatorio el día del evento).
   - Se detienen si pide que ya no le escriban («no me manden esto», BAJA) o si alguien de tu equipo le escribe en esa conversación. Si el contacto pregunta algo, la IA le contesta siempre.
   - Cada una sale siempre con su plantilla aprobada, aunque el contacto haya escrito en las últimas 24 horas. Valen el horario y un mensaje de campañas al día por contacto. En «Prueba real» salen cada pocos minutos.
- **Qué sabe**: «La información», un solo campo de hasta 1,500 letras con todo lo que debe saber la IA para contestar (no ve el flyer: lo importante va escrito aquí, también una liga, como el mapa). Van juntos los datos (se los dice al cliente) y tus indicaciones o reglas («si es urgencia, dales el teléfono de guardia», «no des fechas de entrega»: las sigue sin mencionarlas), y **tus respuestas predefinidas**, que consulta siempre (Catálogos › Respuestas predefinidas). No consulta nada más: ni el Catálogo, ni documentos, ni hojas, aunque los tengas conectados.
- **Cómo platica**: «Si busca y no encuentra la respuesta»: «Le dice que no tiene ese dato y lo pasa a una persona» (recomendada: tu equipo recibe el aviso con lo que preguntó, la IA deja de contestarle y ya no le llegan las repeticiones) o «Le dice que no tiene ese dato, sin prometer que alguien le contesta». Abajo, a quién se lo pasa («Pasarlo a (persona) / o al equipo»), también si pide hablar con una persona. Con todos los ajustes: el mensaje al pasarlo a una persona, si escribe algo que no tiene que ver, cuánto espera antes de contestar y «Si ya no quiere mensajes» (lo que se le contesta y su etiqueta). Quien dice «no me manden estos mensajes» queda con la etiqueta «no-avisos» y ya no entra a otras campañas de Comunicar; «BAJA» lo da de baja de todo.
- El flyer va en «Mensajes»: por correo con «Insertar imagen» o «Adjuntar archivo»; por WhatsApp, en el encabezado de tu plantilla. Comunicar no tiene la pestaña «Imágenes y archivos» y la IA no manda archivos en la plática.
- **Tu empresa** (con todos los ajustes): «¿Cómo se presenta esta campaña?»: «Igual que tu empresa» (de entrada: el tono, cómo habla y los datos de Ajustes › Tu empresa › Cómo habla tu empresa) o «Distinto en esta campaña» (arranca con lo de tu empresa y cambias tono, cómo habla y datos del negocio). En correo, también la firma. Cada campaña nueva empieza igual que tu empresa: no hereda el nombre ni el tono de la anterior.
- **Pruébalo y lanza**: arriba dice **cuándo sale de verdad** («Sale en cuanto la lances» o «Sale el lunes 14/12 a las 9:00»), con la misma fecha de «Mensajes» (la puedes cambiar en cualquiera de las dos) y «Solo en horario de atención» a la vista; si lo cambias, se vuelve a calcular. Abajo, lo que falta: en rojo lo que no deja lanzar y en amarillo lo que conviene ver, con «Corregir en…» que te lleva a su pestaña; lo que está bien queda junto y cerrado. Luego, el recuadro **«Reglas de envío»**, todas juntas: descanso entre campañas (y si cuenta otros canales), «Solo en horario de atención», máximo de mensajes por día y calentar el dominio (correo). Vienen de la bandeja ([[bandejas_integraciones]]) y aquí se cambian solo para esta campaña: lo que cambies dice «Solo esta campaña» con «regresar al de la bandeja», y «Usar todas las de la bandeja» las regresa juntas (sirve también si la bandeja cambió después de crear la campaña). En modo rápido se ve el resumen y la casilla del horario; lo demás, con «Ver todos los ajustes». Con todos los ajustes, «Cuándo termina» y esperar antes del primer mensaje (si entran por automatización). A la derecha, las pruebas.

En Resultados ves hasta dónde llegó, como las palomitas de WhatsApp; cada contacto está en un solo grupo y cada número abre su lista:
- ✓✓ azul «Lo vieron»: lo abrió, contestó o dio clic en una liga.
- ✓✓ «Entregado, sin leer»: le llegó y no consta que lo abrió. Aquí salen también los que tienen apagada la confirmación de lectura, aunque lo hayan leído.
- ✓ «Enviado, sin entregar»: todavía no le llega (teléfono apagado, sin señal o te bloqueó).
- «Falló el envío»: no se pudo mandar, con su motivo. Al abrir la lista puedes filtrar por motivo y, si tu rol puede exportar, «Descargar lista» los trae a todos.
- En correo no hay palomitas: «Lo vieron» son los que contestaron o dieron clic.

## Dudas frecuentes
- ¿Por qué Meta no entregó mi mensaje de marketing? Meta limita cuántos mensajes de marketing recibe cada persona, contando los de todas las empresas, no solo los tuyos. No publica cuántos son. Al que llegó a su límite no se le entrega y en Resultados sale como «Meta decidió no entregar este mensaje». No es una falla de tu canal ni de tu plantilla.
- ¿Cuánto espero para volver a mandarlo? Meta pide al menos 24 horas; insistir antes puede alargar el bloqueo. Ningún tiempo de espera garantiza que les llegue a todos.
- ¿Una plantilla de Utilidad lo evita? Las de Utilidad no tienen ese límite, pero son para avisos de algo que el cliente ya tiene contigo (un pedido, una cita, un pago). Meta revisa el contenido: una felicitación o una promoción es de marketing.
- ¿El descanso entre campañas, el horario hábil y el tope por día son políticas de Meta? No: son reglas de este sistema para cuidar tu número, y se cambian en la bandeja o en la campaña. De Meta son el límite de marketing por persona y el nivel de tu número (a cuántas personas puedes iniciarles conversación al día).
- Solo quiero mandar un «Feliz Navidad», un flyer o un aviso y que puedan contestar, ¿qué tipo uso? «Comunicar»: manda el mensaje (con el flyer) y contesta con su información y tus respuestas predefinidas, sin vender. En Resultados ves a quién le llegó y quién lo vio. Si el aviso busca algo (pagar, renovar, ir, agendar), usa Recordar, Vender productos, Conseguir prospectos o Invitar.
- ¿Puedo pedir acuse de recibido o un «enterado»? No hace falta para saber quién lo vio: en Comunicar, Resultados lo dice con las palomitas. «Lo vio» solo prueba que abrió el chat; si necesitas que confirme algo delicado (un cambio de cuenta de depósito), ponle a la plantilla de WhatsApp un botón de respuesta rápida «Recibido» y ve quién contestó.

## Quién puede
Depende del área Campañas del rol. El Administrador y los roles con Campañas en «Todo» crean campañas y eventos. Con «Ve todo (sin cambiar)» (el Supervisor, por omisión) solo se mira. Vendedor, Técnico / Soporte y Consulta no entran por omisión.
