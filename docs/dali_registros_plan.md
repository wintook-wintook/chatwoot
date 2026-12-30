# Dali ve lo que pasó en el sistema · Plan

Versión 1.1 · 30/12/2026 · **L-D1 a L-D7 confirmadas como se recomendaron. L1 hecha en el chat del Centro de ayuda; L2–L5 esperan al 06/01/2027.** Rama `feat/dali_registros` (sale de `fix/dali_chat_respuestas`, PR #328).

Solo soporte. **No cambia los motores de agentes IA.** Dali lee; no corrige código ni configuración.

## 1. Qué se quiere

Que Dali pueda contestar «¿por qué me salió esto?» cuando la causa no está en la configuración ni en el código, sino en **lo que pasó en ese momento**.

**El caso que lo motivó (30/12/2026).** El chat dijo «No se pudo enviar», pero Dali sí había contestado: la conexión se cortó. La causa solo se vio en el
registro del servidor web. Dali no lo puede leer, así que no habría podido confirmarla.

| Hoy | Como quedaría |
|---|---|
| «Lo revisé a fondo y no pude confirmar la causa. Se lo pasé a una persona» | «A la 1:27 se cortó la conexión entre tu navegador y el sistema. Tu pregunta sí llegó y la respuesta quedó guardada» |

La respuesta de la derecha es un ejemplo de la forma.

## 2. Cómo está hoy (medido en develop, 30/12/2026)

| Dato | Medida |
|---|---|
| Renglones del servidor web en unos 14 días | 147,424 |
| Los que traen el número de empresa en la dirección | 9,706 (7 de cada 100) |
| Lugares del código que anotan un error solo en el registro | 386 (`Rails.logger.error`) y 273 avisos (`warn`) |
| Archivos que además lo guardan donde Dali lo ve | 44 |

**Lo que Dali ya ve:** errores del panel (`support_error_events`), errores internos con su línea (`support_internal_errors`) y trabajos fallidos. Los dos
primeros se guardan 14 días.

**Lo que no ve:**

1. Conexiones cortadas. El sistema cree que contestó bien.
2. Peticiones que sí contestaron, pero tardaron mucho.
3. Reinicios del sistema.
4. Fallas que el código atrapa y solo anota en el registro.

## 3. Por qué no darle los registros tal cual

Era la idea inicial. No la recomiendo:

- **Mezclan empresas.** La mayoría de los renglones no dice de cuál es: no se puede asegurar que un cliente no reciba algo de otro.
- **Traen texto privado.** En el registro de desarrollo aparece completa la pregunta que se le hizo a Dali. En producción depende de cómo esté configurado.
- **No están en todos lados.** El del servidor web vive en cada servidor y es de otro usuario del sistema. En producción, la aplicación puede mandar los suyos a otro lugar.
- **Son enormes** y se borran o rotan a su ritmo.

**En su lugar:** el sistema guarda los pocos hechos que sirven, ya con su empresa y su persona, y sin lo que se escribió.

```
 navegador ──(se cortó)──┐
 petición lenta ─────────┤
 reinicio ───────────────┼──►  hechos con empresa,  ──►  investigador  ──►  Dali
 falla solo anotada ─────┘     persona y hora            (solo lectura)      en palabras del cliente
```

## 4. Fases

### L1 · Conexiones cortadas
- El navegador es quien lo sabe. Al volver la conexión, avisa qué se cortó, a qué hora y si se recuperó.
- Primero en el chat del Centro de ayuda; luego en el panel, solo con sesión.
- Se guarda en `support_error_events` con un motivo propio (`connection_lost`). Hoy esa tabla solo acepta errores de 400 en adelante.
- **Límite:** si la persona cierra la página antes de que vuelva la conexión, no hay aviso.

### L2 · Lentitud y reinicios
- Peticiones del panel y del chat que tardan más de lo normal: pantalla, hora y segundos.
- Cada arranque del sistema: hora y versión. Es de todos, no de una empresa, y no trae datos de nadie.

### L3 · Fallas que solo se anotan
- Un solo punto escucha los errores que hoy van únicamente al registro. **No se tocan los 386 lugares**, tampoco los de los motores.
- Guarda archivo, línea, tipo de error, empresa y hora. **No guarda el mensaje**, porque puede traer datos de clientes.
- Si no se sabe de qué empresa es, solo lo ve el equipo de Kontrolya.
- **Riesgo:** es la fase que puede meter más ruido. Se mide una semana antes de que Dali la use.

### L4 · Dali lo usa
- Herramienta nueva del investigador: qué pasó en esa empresa entre dos horas (cortes, lentitud, reinicios y fallas).
- Que algo pasara a la misma hora **no prueba que sea la causa**: Dali solo lo afirma si coincide la persona, la pantalla y el minuto.
- El cliente no ve archivos, líneas ni palabras técnicas.

### L5 · Medición con la IA real
- 8 quejas nuevas: 2 cortes, 1 lentitud, 1 reinicio, 1 falla solo anotada, y 3 trampas donde pasó algo a esa hora pero no es la causa.
- Meta: 6 de 8 y **cero errores graves**. Tope de US$1, con tu OK antes de gastar.

## 5. Privacidad

| Regla | Cómo |
|---|---|
| Nunca otra empresa | La empresa sale de la sesión, no de lo que pida la IA |
| Quien no es Administrador ve solo lo suyo | Los mismos permisos de la investigación en la plática |
| Nada de lo que se escribió | No se guardan preguntas, mensajes ni parámetros |
| No se acumula | Se borra a los 14 días, con la limpieza que ya existe |
| No satura | Topes por hora, como los errores internos |

## 6. Decisiones

| | Pregunta | Recomendación |
|---|---|---|
| L-D1 | ¿Registros completos o solo hechos guardados? | Solo hechos guardados |
| L-D2 | ¿Desde cuántos segundos es «lento»? | 5 segundos; en el chat de Dali, 30, porque la IA tarda |
| L-D3 | ¿Cuánto se guarda? | 14 días, como hoy |
| L-D4 | ¿Avisar los cortes también en el panel? | Sí, después de probarlo en el chat |
| L-D5 | ¿Guardar el mensaje de las fallas anotadas? | No: solo archivo, línea y tipo |
| L-D6 | ¿Decirle al cliente que hubo un reinicio? | Sí, en una línea y solo si explica su queja |
| L-D7 | ¿Cuándo empezar? | L1 ya; de L2 en adelante, al terminar la semana de prueba (06/01/2027) |

## 7. Lo que no incluye

- **Qué cambió hace poco en el código** («ayer servía y hoy no»). Sería otro plan.
- Leer el registro del servidor web o el de la base de datos.
- Avisarle al cliente antes de que pregunte.

## 8. Qué seguirá sin poder

Un corte de internet de la persona se ve igual que uno de Cloudflare: Dali podrá decir que la conexión se cortó y a qué hora, **no quién la cortó**.

## 9. Avance

### L1 · Conexiones cortadas en el chat (30/12/2026)

**Qué se hizo.** Cuando se corta la conexión al preguntar, el navegador lo avisa al volver la red: hace cuántos segundos y cómo quedó (sí llegó y se
contestó, llegó sin respuesta, o no llegó). Se guarda con la persona y la empresa de la plática. **No se guarda la pregunta.**

**Cómo funciona.**
- `POST /hc/:slug/chat/connection_lost` → `Support::ErrorEvents.connection_lost` → `support_error_events` (motivo `connection_lost`, status 0). Sin migración.
- Si todavía no hay red, el aviso queda en la pestaña y sale al volver a abrir el chat.
- Sin sesión, sin empresa elegida o con la plática de otra persona no se guarda nada. Tope: 20 por hora por persona.
- Dali lo ve en la revisión `screen` y al investigar a fondo. Va como **sospecha** (`warn`), no como causa: que se cortara la conexión no explica otras fallas.

**Pruebas.** `chat_connections_controller_spec`, `screen_errors_spec`, `PortalChat.spec.js`. En un navegador real contra la base de pruebas, con la IA simulada:
se cortó la conexión con la pregunta ya enviada y la respuesta apareció sola; y sin salir la pregunta, dijo «No se pudo enviar».

**Cómo pedírselo a Dali.** «Hace rato el chat me dijo que no se pudo enviar, ¿qué pasó?»

**Falta.** Medirlo con la IA real (L5) y los cortes del panel (L-D4).
