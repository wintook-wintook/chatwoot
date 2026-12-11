---
key: calendario_google
title: Calendario y Google Calendar
areas: [agenda]
keywords: [calendario, compartir mi calendario, compartir calendario, hacer cambios, agendar a, agendarle a un compañero, eliminar evento, quitar de mi calendario, cancelar tarea agendada, color de compañero, configurar color, google, google calendar, conectar google, conectar calendario, reconectar, desconectar, sincronizar, evento, eventos, tarea agendada, todo el dia, meet, invitados, disponibilidad, enviar mi agenda, mis calendarios, borde punteado, evento sin tarea, interno, semana, mes, proximos eventos, crear calendario, editar calendario, zona horaria, color, pasar a tarea, sin google, interno sin cliente, junta interna, del equipo, compañeros, calendario de otro, ver calendario de otro, descripcion, ligas, concluir, concluir desde la agenda, reporte de cierre, realizada, no asistio, calendly, descripcion completa, editar agenda de otro, mover cita de otro, solo tareas contigo]
pages: [calendar, agenda, my_day, tasks]
sources:
  - app/javascript/dashboard/routes/dashboard/settings/googleCalendar/*.vue
  - app/javascript/dashboard/components/GoogleCalendar/*.vue
  - app/controllers/api/v1/accounts/agenda_items_controller.rb
  - app/controllers/api/v1/accounts/google_calendar/*.rb
reviewed: 2026-12-09
---
## Para qué sirve
Inicio › Agenda (o el atajo «Calendario» de arriba) muestra tus tareas agendadas (las que tienen hora) en una vista de semana, mes o agenda. Si conectas tu cuenta de Google, también ves tus eventos de Google y lo que agendes aquí aparece allá.

## Dónde está
Inicio › Agenda ([[calendar]]; o el atajo «Calendario» de arriba). Solo aparece si tu empresa tiene el calendario activado.
- Arriba: «Nueva tarea agendada» y los botones de Google («Conectar cuenta de Google», o ya conectado «Compartir mi calendario», «Enviar mi agenda», «Reconectar» y «Desconectar»).
- En medio, el calendario con «Semana», «Mes» y «Agenda» (lista), las flechas y «Hoy». Abre en la semana.
- A la derecha, tres secciones que se abren con un clic: «Próximos eventos», «Mis calendarios» y «Disponibilidad del equipo».

## Cómo se hace
### Conectar tu Google Calendar
1. Entra a Inicio › Agenda (o el atajo «Calendario» de arriba).
2. Pulsa «Conectar cuenta de Google». Se abre una ventana de Google.
3. Elige tu cuenta y acepta los permisos (leer y crear eventos, manejar tus calendarios y ver tu disponibilidad).
4. Al terminar, arriba dice «Conectado como» y tu correo. Sin Google, arriba dice «Sin Google conectado: lo que agendes queda solo en Kontrolya.».
5. Si deja de sincronizar, pulsa «Reconectar». Para quitarlo, «Desconectar» (pregunta si estás seguro).
Cada persona conecta su propia cuenta de Google.

### Agendar desde el calendario
1. Pulsa «Nueva tarea agendada», o selecciona un horario en el calendario.
2. Elige el contacto o la organización y, si quieres, uno de sus casos abiertos en «Caso (opcional)».
3. Si tienes varios calendarios de Google donde puedes escribir, elige el «Calendario» («Principal» es el tuyo). Si un compañero te dio «Hacer cambios», sale «Agendar a»: «Mí» o ese compañero; si eliges a otro, se guarda en su calendario y no en el tuyo, y él queda como responsable.
4. Escribe el «Título», «Inicio» y «Fin».
5. Opcional: «Descripción» (caja de varios renglones); en la pestaña «Cliente», «Es una visita al cliente» con su «Dirección de la visita» (vacía = la del caso o la organización).
6. En la pestaña «Participantes»: palomea en «Del equipo» a tus compañeros que van, o escribe su nombre en el buscador «Agregar del equipo o invitados» (se agregan como participantes, no como correo). Ahí mismo agregas «Invitados» de fuera: un contacto o un correo (escribe y da Enter; varios separados por comas).
7. Pulsa «Crear tarea agendada». Si falta el cliente te dice «Elige el contacto, la organización o un caso, o márcalo como «Interno, sin cliente».».

### Una junta interna (sin cliente)
Marca «Interno, sin cliente»: no pide contacto y se crea como tarea agendada normal, con tus compañeros como participantes (pestaña «Participantes» › «Del equipo»). Les llega el aviso, la ven en su Agenda y en «Mi día», y va a tu Google Calendar si lo conectaste. Funciona aunque no tengas Google.
Con Google conectado, al marcar «Interno» sale también «Todo el día»: ese evento sí se queda solo en Google (lo de todo el día no lleva hora y no es tarea).
Marcar «Interno» nunca quita a los del equipo que ya agregaste: siguen como participantes (y si el evento se queda solo en Google, pasan como invitados con su correo).
Al buscar a alguien del equipo en «Participantes», sale primero la persona del equipo (no el contacto que se llama igual); si escribes su nombre y solo hay una persona del equipo que coincide, se agrega sola.

### Abrir o cambiar una tarea agendada
1. Haz clic en ella en el calendario. Arriba ves su Contacto, Organización y la liga «Abrir caso».
2. Cambia título, inicio, fin o descripción y pulsa «Guardar cambios». Si no la puedes cambiar (ver «Quién puede»), la descripción se ve de solo lectura y sus ligas se abren con un clic. Si la descripción es larga (por ejemplo, la que deja Calendly), «Ver descripción completa» la muestra entera. Si tiene liga de reunión, sale en la pestaña «Cliente».
Al pasar el mouse sobre un evento del calendario se asoma su descripción.
3. «Concluir» (sale mientras sigue agendada y la puedes cambiar): se cierra la ventana y aparece el reporte de cierre, siempre encima de todo. Ahí eliges si se realizó o el cliente no asistió, escribes qué se hizo y el tiempo, y pulsas el botón del reporte. Con caso, queda en su actividad. Si el reporte se guardó pero la tarea no se pudo concluir, te lo dice: vuelve a pulsar «Concluir» y ya no te pide el reporte.
4. Al concluirla (realizada o no asistió) sale del calendario, junto con su evento de Google (por ejemplo, el que dejó Calendly); en Google el evento no se toca. Sigue en el caso con su reporte de cierre y en Inicio › Reportes ([[task_reports]]).
5. «Cancelar tarea agendada» la cancela con su motivo (como en el caso; ver [[agenda]]). Solo sale si sigue agendada y la puedes cambiar.
6. «Pasar a tarea (sin hora)» la quita de la agenda y de Google y la deja como tarea con fecha límite ese día (puedes «Avisarle al cliente que se quita la cita»). Solo sale si sigue agendada, la puedes cambiar y no han marcado «voy en camino».

### Borrar un evento de Google
Al abrir un evento de Google que no es tarea agendada (y en el que puedes escribir), pulsa «Eliminar evento»: se borra de tu Google Calendar (si es de una serie, eliges «Solo este» o «Toda la serie» y si avisas a los invitados). Si solo te invitaron, el botón dice «Quitar de mi calendario»: se quita del tuyo y los demás lo conservan.

### Compartir tu calendario con el equipo
1. Con Google conectado, pulsa «Compartir mi calendario».
2. En «Compañeros» elige qué ve cada uno: «Nada», «Solo libre/ocupado», «Ver todos los detalles» o «Hacer cambios (puede agendarme)». Se guarda en tu Google al momento y no le llega correo.
3. En «Otras personas» lo compartes con alguien de fuera de la cuenta («Compartir con otra persona», con su correo de Google); «Dejar de compartir» lo quita.
4. Si un compañero te dio «Hacer cambios», en sus eventos puedes «Cancelar tarea agendada» o «Eliminar evento» (se borra de su calendario), y en sus tareas agendadas «Editar» para mover fecha y hora, título o descripción.

### Convertir un evento de Google en tarea agendada
1. Los eventos de Google que no tienen tarea en la plataforma salen con borde punteado.
2. Haz clic en el evento. Dice «Este evento aún no tiene tarea agendada».
3. Elige el contacto (y su caso, si aplica) para crearla, o marca «Interno, sin cliente» si no es de un cliente: se crea la tarea agendada sin cliente y con los del equipo que agregues como participantes. Si no quieres tarea, marca también «Dejarlo solo en Google, sin tarea agendada»: así solo se guarda el cambio en Google.
4. Guarda. El evento sigue siendo el mismo en Google; sus fechas no cambian y a sus invitados no se les avisa. Los participantes del equipo quedan invitados en Google (si conectaron su Google) sin cambiar el título ni la descripción del evento (por ejemplo, los de Calendly) y sin escribirle al cliente.

### Mover una cita
Arrastra el evento a otro horario en el calendario. Si es una tarea agendada, el cambio llega a Google; si es un evento de Google, se mueve en Google. Solo se arrastran las tareas agendadas que puedes cambiar (ver «Quién puede»): las que solo ves como participante no se mueven (las concluidas ya no salen en el calendario).

## Qué se sincroniza y qué no
- Una tarea agendada (con hora) creada aquí, en el calendario, en la barra de arriba, en un caso o con el asistente, va al Google Calendar de su responsable, si él lo conectó, con su liga de Google Meet.
- Las tareas sin hora no van a Google: se quedan en Inicio › Mi resumen › Tareas ([[tasks]]). Ahí, al editar una tarea pendiente sin caso, «Ligar a un caso» la pasa a un caso abierto.
- Un evento creado directo en Google se ve en el calendario, pero no se vuelve tarea hasta que lo abres y le pones contacto.
- Los eventos de todo el día se quedan solo en Google: no se vuelven tareas.
- Si en Google cambias la fecha u hora de una tarea agendada, o la cancelas, el cambio se refleja aquí.
- Sin Google conectado, lo que agendes queda solo en la plataforma.

## Dudas frecuentes
- ¿Puedo ver otro calendario? Sí: en «Mis calendarios», «Agregar otro calendario» tiene «Crear nuevo» (nombre, descripción, zona horaria y color; se crea en tu Google) y «Suscribir existente» (el correo o ID de un calendario compartido contigo). Con la casilla de cada calendario lo muestras u ocultas; el lápiz abre «Editar calendario».
- «Próximos eventos» lista lo que viene, marcado «Hoy» o «Mañana».
- ¿Puedo ver el calendario de un compañero? Sí: en «Compañeros» (a la derecha) palomea su nombre. Ves lo que te compartió en Google y, si tu rol ve la Agenda de todos (lo mismo que «Día de:»), también sus tareas agendadas de Kontrolya, donde es responsable o participante, aunque no tenga Google («Solo Kontrolya»). Lo que ya está en Google no se repite. Al abrir uno ves cuándo, lugar, cliente, descripción completa (con ligas), liga de la reunión e invitados. Aunque tu rol vea solo lo tuyo en Agenda, siempre ves sus tareas agendadas en las que tú eres responsable o participante («Solo tareas contigo»); lo demás, solo lo que te compartió en Google (para eso necesitas tu Google conectado). Si su Google no te comparte nada, la fila lo dice («Google: No compartido»); si solo comparte ocupado, dice «Solo ocupado». Si puedes cambiar su tarea agendada sale «Editar»: abre la ventana de siempre para mover fecha y hora, título o descripción, o concluirla.
- Lo que cambias en una tarea agendada se ve al momento en el calendario de tus compañeros (no esperan los 2 minutos de lo guardado de Google).
- ¿Puedo cambiar el color de un compañero? Sí: en «Compañeros», «Configurar color» (fondo y letra). Solo tú lo ves; no cambia nada en Google.
- «Disponibilidad del equipo» muestra quién está libre u ocupado (solo de quienes conectaron su calendario).
- «Enviar mi agenda» (con Google conectado) manda tus próximas citas («Hoy», «3 días» o «7 días») a los «Contactos» que elijas por el «Canal de envío»; antes ves la «Vista previa del mensaje».
- Si agregas invitados, Google les manda la invitación.

## Quién puede
Quien entra a la Agenda. Cada quien ve en el calendario sus propias tareas agendadas y conecta solo su cuenta de Google.
Cambiar una tarea agendada (moverla, título, descripción, concluirla, cancelarla o pasarla a tarea) lo puede hacer: su responsable, quien tiene la Agenda en «Todo» en su rol, o a quien el responsable le dio «Hacer cambios» en su Google Calendar. Con la Agenda en «Ver» o «Solo lo suyo» no se cambian las de otros. Ser participante no basta: el participante tiene «No puedo ir».
