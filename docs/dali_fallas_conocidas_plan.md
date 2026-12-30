# Dali: fallas conocidas y aviso de «ya quedó» · Plan

Versión 1.6 · 30/12/2026 · rama `feat/dali_fallas_conocidas` (desde develop `24915a230`) · **D1–D8 confirmadas como se recomiendan (29/12/2026) · K1 a K6 hechas**

Solo soporte. **No toca los motores de agentes IA ni cómo se guardan.**

## 1. Qué se quiere

1. Que quien reporta una falla que ya tenemos lo sepa: «ya la tenemos registrada, la está viendo el equipo».
2. Que al corregirla se le avise a **todos** los que la reportaron, y puedan contestar si ya les quedó.

Hoy el borrador para el cliente termina en «te avisamos cuando quede», y nada manda ese aviso.

## 2. Cómo está hoy (leído en el código)

| Pieza | Qué hay | Qué falta |
|---|---|---|
| Caso «Falla nuestra» | Uno por falla, con la lista de a quién le pasó (`metadata.support_fault.affected`) | Saber en qué va, y qué decirle al cliente |
| Falla repetida | A la segunda persona se le suma al mismo caso | Dali le contesta como si fuera la primera vez |
| Falla del código | La abre el investigador, **solo con lo automático prendido**, y hoy está apagado | Que cuente también la que se investigó con el botón |
| Reconocer la misma | Por código de pantalla o por archivo y línea | La línea se mueve en cada publicación: no basta |
| Cerrar el caso | Guarda la solución para aprender | Avisar a alguien |
| Dejar un mensaje en el chat | Ya se puede (`PortalChat#save_notice!`, lo usa la prueba del canal) | El chat no marca «sin leer»: nadie se entera si no entra |
| Correos del sistema | Con problemas en la última revisión (`docs` de `diag/revision_correos`) | No se puede depender de ellos |

En desarrollo no hay ningún caso «Falla nuestra» guardado: se prueba con casos armados. No sé cuántos hay en producción.

## 3. Cómo quedaría

```
 cliente reporta ──► Dali revisa ──► ¿es una falla nuestra?
                                          │ sí
                                          ▼
                              ¿ya hay un caso abierto de esa misma?
                               │ no                      │ sí
                               ▼                         ▼
                    caso «Falla nuestra»      se suma a los afectados
                               │               «ya la tenemos registrada»
                               └───────────┬─────────────┘
                                           ▼
                              desarrollo corrige y publica
                                           ▼
                        una persona da «Avisar a 3 personas»
                                           ▼
                        campanita del sistema + mensaje en su chat
                              │                          │
                          «Ya quedó»                «Sigue igual»
                              ▼                          ▼
                     revisión resuelta          se reabre el caso, con nota
```

### Parte A · «Esto ya lo conocemos»

**En qué va una falla**

| Estado | Cuándo | Qué dice Dali |
|---|---|---|
| Registrada | Se abrió el caso y nadie la ha confirmado | «Ya la tenemos registrada y la está viendo el equipo» |
| Confirmada | Una persona del equipo la confirmó | Lo anterior + qué hacer mientras, si el equipo lo escribió |
| Corregida | Se publicó y se avisó | «Se corrigió el 05/01. ¿Te sigue pasando?» |
| Volvió | Se corrigió y vuelve a salir en una versión posterior | Se reabre el caso, y Dali dice que la está viendo el equipo |

Nunca dice a cuántos les pasa, a quién, en qué archivo, ni una fecha de solución.

**Cómo se reconoce que es la misma** (sin IA y sin gastar)

- Error del servidor o de las colas: por su código, como hoy.
- Error dentro del sistema: por **clase del error + archivo + método + lo que faltó** («strip», «map»). La línea se guarda para
  desarrollo, pero no decide.
- Falla sin error guardado (por ejemplo, un archivo que no se adjuntó): **no se da por conocida**. La une una persona.
- No se compara el texto de la queja: «no me llegan los correos» puede tener diez causas.

### Parte B · «Ya quedó corregido»

En la ficha del caso «Falla nuestra», solo en la cuenta de Kontrolya:

```
┌ Falla nuestra ─────────────────────────────────────────────┐
│ Estado: Confirmada            Le pasó a: 3 personas        │
│ Qué hacer mientras: [ Manda el archivo a mano            ] │
│                                                            │
│ Aviso: [ Ya corregimos la falla que impedía guardar tus  ] │
│        [ rutas de venta. Inténtalo de nuevo, por favor.  ] │
│ [x] La corrección ya está publicada                        │
│                                   [ Avisar a 3 personas ]  │
└────────────────────────────────────────────────────────────┘
```

- **Cerrar el caso no avisa solo:** cerrado no siempre quiere decir publicado. Sin la casilla, el botón no se activa.
- El texto lo propone una plantilla fija con el nombre de la pantalla o función; la persona lo corrige. Sin nombres de archivos ni de otras empresas.
- A cada quien le llega **una vez**, aunque se dé clic dos veces o le haya pasado varias veces.
- No se le avisa a quien ya no pertenece a esa empresa.

**Por dónde llega**

| Vía | ¿Va? | Por qué |
|---|---|---|
| Campanita del sistema | Sí, siempre | La ve al entrar a trabajar; sirve también a quien reportó desde el panel. Abre el chat |
| Mensaje en su chat del Centro de ayuda | Sí, siempre | Ahí contesta «Ya quedó» o «Sigue igual» |
| WhatsApp, Telegram… vinculado | Solo si la plática fue por ahí y se le puede escribir | Pasadas 24 horas, WhatsApp exige plantilla |
| Correo | Todavía no | Primero hay que arreglar los correos del sistema |

## 4. Qué se toca

| Pieza | Cambio |
|---|---|
| `support_fault_notices` (tabla nueva) | caso, empresa, usuario, cuándo se avisó, por dónde, qué contestó; única por caso y persona |
| `Support::KnownFault` (nueva) | encuentra la falla abierta o recién corregida, dice en qué va y qué se le puede decir al cliente |
| `Support::SystemFault`, `Support::CodeFault` | guardan la firma (clase, archivo, método) y usan `KnownFault` |
| `Support::FaultNotice` + trabajo en cola (nuevos) | arma y manda los avisos, uno por persona |
| `Assistant::SupportCaseTools` y reglas de Dali | lo que dice según el estado; igual en el panel y en el Centro de ayuda |
| `PortalCommunity::SupportOutcome` | hoy solo acepta «Ya quedó» en revisiones abiertas, y estas ya pasaron a un caso: debe aceptar la respuesta a un aviso |
| `Notification` | un tipo nuevo, solo campanita |
| `TicketDetail.vue` | el recuadro de arriba, con componentes nativos |

Una migración. Al desplegar: migrar y reiniciar Puma y Sidekiq.

## 5. Fases

| Fase | Qué | Cómo se sabe que quedó |
|---|---|---|
| **K1** | Reconocer la misma falla y su estado | La misma falla, con la línea movida, cae en el mismo caso; dos errores distintos del mismo archivo, no |
| **K2** | Dali dice «ya la tenemos registrada» | Segunda persona, otra empresa: se suma y se lo dice, sin mencionar a la primera |
| **K3** | Aviso: tabla, envío, campanita y chat | Tres afectados, dos clics: tres avisos. Quien ya no está en la empresa no recibe |
| **K4** | «Ya quedó» / «Sigue igual» y «volvió a pasar» | «Sigue igual» reabre el caso con nota; un error de la versión anterior a la corrección no lo reabre |
| **K5** | Recuadro en la ficha del caso | Probado en navegador; no aparece en otras cuentas |
| **K6** | Medir con el modelo real | 6 quejas **nuevas**: 3 conocidas y 3 parecidas que NO lo son. Tope US$1, pidiendo permiso antes |

K1 y K2 sirven solas. K3 a K5 van juntas: sin el recuadro no hay cómo avisar.

## 6. Decisiones (la recomendada en **[negritas]**)

- **D1 · Quién dispara el aviso.** **[Una persona, con la casilla de «ya está publicada»]**; o solo al cerrar el caso.
- **D2 · Por dónde.** **[Campanita y chat; el canal vinculado solo si se le puede escribir]**; o esperar a tener correo.
- **D3 · A quién.** **[A quien la reportó o le salió]**; o también a los administradores de su empresa.
- **D4 · Qué se dice de una falla sin confirmar.** **[«Ya la tenemos registrada»]**; o nada hasta que alguien la confirme.
- **D5 · ¿Dali da fecha de solución?** **[Nunca]**; o la que escriba el equipo.
- **D6 · Lo investigado con el botón.** **[También abre su caso «Falla nuestra» si comprobó que es del código]**; o solo lo automático, como hoy.
- **D7 · Cuánto tiempo se dice «se corrigió el…».** **[30 días]**; o hasta que alguien la quite.
- **D8 · «Sigue igual» tras el aviso.** **[Reabre el caso y avisa a su responsable]**; o abre uno nuevo.

## 7. Límites y riesgos

- **Decir «ya la conocemos» de una falla distinta** es peor que no decirlo: la persona deja de insistir. Por eso solo cuenta lo comprobado.
- Si cambia el nombre del archivo o del método, la misma falla se verá como nueva. Una persona puede unirlas.
- Los errores internos se borran a los 14 días; la firma se guarda en el caso para no perderla.
- Con lo automático apagado, y sin D6, casi ninguna falla del código llegaría a ser «conocida».
- Quien reporta desde el panel de Dali no tiene chat del Centro de ayuda: se le crea la plática al avisarle.
- Queda fuera: una página pública de estado del sistema y avisar antes de que alguien pregunte.

## 8. Registro

- 29/12/2026 · v1.0, plan escrito. Sin código.

### K1 · Reconocer la misma falla (29/12/2026) — hecha

- **`Support::FaultSignature`**: la firma del error (`NoMethodError|app/services/x.rb|call|strip`). No cambia si se mueve la línea. No hay firma si no
  se sabe dónde fue o si es de un proveedor o de una llave.
- **`Support::KnownFault`**: busca el caso abierto, o el corregido hace menos de 30 días, y dice en qué va. Cerrar el caso no lo marca como corregido.
- **`SystemFault` y `CodeFault`** guardan la firma en el caso y la usan para juntar. El mismo error desde dos pantallas es un solo caso.
- **D6:** lo que se investiga con el botón y se comprueba que es del código también abre su caso «Falla nuestra». Antes solo lo automático.
- **Cambio al plan:** la firma incluye lo que faltó; sin eso, dos errores distintos del mismo método se veían como uno.
- Sin migración: todo va en `metadata.support_fault`. Los casos de antes, sin firma, se reconocen por su línea y la ganan al juntarse.
- **Límite:** nada marca todavía «confirmada» ni «corregida» (K3 y K5), y Dali aún no lo dice (K2).

Pila de pruebas: `spec/services/support/known_fault_spec.rb`, con `system_fault`, `auto_investigation` e `investigator/run`.

### K2 · Dali dice «ya la tenemos registrada» (29/12/2026) — hecha

- **Qué dice** (`Assistant::SupportCaseTools`, igual en el panel y en el Centro de ayuda):

| La falla | Dali dice | ¿Se suma al caso? |
|---|---|---|
| Nueva | «Encontramos una falla nuestra y ya la pasamos al equipo» (como antes) | Abre el caso |
| Registrada | «…ya tenemos registrada y la está viendo el equipo» | Sí |
| Confirmada | Lo mismo + «Mientras queda: …», si el equipo lo escribió | Sí |
| Corregida, sin volver a salir | «…se corrigió el 05/01. ¿Te sigue pasando?» | No, y no abre otro |
| Corregida y volvió a salir | Como nueva; reabrir el mismo caso es K4 | — |

- **También cuentan los errores internos** que dejaron callado a un agente IA, no solo los del servidor. La firma se guarda en la revisión y
  Dali no la recibe: nombra el archivo.
- **Un error interno que no se conoce no abre caso solo:** se ofrece levantarlo, como antes.
- **Solo lo comprobado:** si el agente sí contestó, o hubo dos errores distintos en el mismo mensaje, no se dice que ya se conoce.
- Regla nueva para Dali: no ofrecer otro caso por esa falla, ni decir cuándo queda o si les pasa a otros.
- **Límites:** nadie puede marcar «confirmada» (con su «mientras») ni «corregida» hasta K3 y K5. Falta medir con el modelo real si respeta la regla (K6).

Pila de pruebas: `spec/services/assistant/support_case_tools_spec.rb`, con `support_tools`, `known_fault`, `system_fault` y `checks/agent_turn`.

### K3 · Avisar que ya quedó (29/12/2026) — hecha, sin pantalla todavía

- **`Support::FaultNotice`**: a quién falta avisarle, el texto que se propone y el envío. Exige que la corrección esté publicada y que sea un caso
  «Falla nuestra». Marca la falla como corregida y deja una nota en el caso. Se llama desde el recuadro de K5; hoy no hay botón.
- **`Support::FaultDelivery`** (en cola, un trabajo por persona): campanita y mensaje en su chat van juntos; si algo truena se reintenta sin
  repetirlo. El canal por el que preguntó va después, solo si sigue vinculado y se le puede escribir.
- **Una vez cada quien**: tabla `support_fault_notices`, única por caso, persona y corrección. Si después se suma alguien, el siguiente clic le
  avisa solo a esa persona. Quien ya no está en su empresa no recibe, aunque haya salido después del clic.
- **La campanita** (`support_fault_fixed`) abre su plática en otra pestaña. El mensaje va en la plática donde preguntó, con lo que contó; si preguntó
  desde el panel, se le crea una.
- También se le avisa a quien pidió una persona en el chat y no tiene revisión: se busca por la plática de su caso.
- **Cambio en K1/K2:** «corregida» depende de que se avisó, no de que el caso esté cerrado. Si volvió a salir y el caso sigue abierto, se suma a ese.
- **Límites:** el mensaje aún no trae los botones «Ya quedó» y «Sigue igual», y nada reabre el caso (K4). No se ha probado en navegador.
- Al desplegar: una migración (`20261229120000`) y reiniciar Puma y Sidekiq.

Pila de pruebas: `spec/services/support/fault_notice_spec.rb`, con `known_fault` y `support_case_tools`.

### K4 · «Ya quedó», «Sigue igual» y «volvió a pasar» (29/12/2026) — hecha

- **El aviso trae los dos botones.** Los atiende el código, no el modelo (`PortalCommunity::FaultReply`), y solo si el aviso es lo último de la plática.
  - «Ya quedó»: su revisión queda resuelta y se anota en el aviso.
  - «Sigue igual»: se reabre el caso con una nota y se avisa a su responsable por la campanita (`support_fault_returned`); sin agente, a su equipo.
    Si otra persona dice lo mismo, solo se agrega la nota.
- **Por un canal** van con botones o con número, y se anotan aunque la plática ya la lleve una persona del equipo.
- **Volvió a pasar** (`Support::FaultReturn`): si alguien le pregunta a Dali y la falla salió después de la corrección, se reabre **ese** caso en vez de
  abrir otro. Igual si lo comprueba el investigador.
- **No cuenta como «volvió»** un error de una versión que ya corría antes de la corrección (un proceso que no se había reiniciado). Al avisar se
  guarda con qué versión: conviene avisar **después** de reiniciar Puma y Sidekiq.
- Corregida otra vez, el siguiente aviso les llega otra vez a todos.
- **Límites:** «volvió» se detecta cuando alguien pregunta, no sola. Lo que se comprueba sin un error guardado no se puede saber si volvió: si su caso
  está cerrado, se abre otro. No se ha probado en navegador.
- Al desplegar: otra migración (`20261229130000`). Son **dos**, no una como decía §4.

Pila de pruebas: `spec/services/portal_community/fault_reply_spec.rb` y `spec/services/support/fault_return_spec.rb`, con `fault_notice`, `known_fault` y
`support_case_tools`.

### K5 · Recuadro «Falla nuestra» en la ficha del caso (30/12/2026) — hecha

- **Dónde:** arriba de «Actividad» (lo que se ve al abrir el caso) y de «Resumen». Solo en la cuenta de Kontrolya y solo si el caso es una falla nuestra.
- **Qué enseña:** en qué va, a cuántas personas les pasó, a cuántas no se les puede avisar, y qué contestaron las avisadas.
- **Confirmar falla:** guarda «Qué hacer mientras» (hasta 500 letras, puede ir vacío). Desde ahí Dali lo dice a quien pregunte. Deja nota con quién lo hizo.
- **Avisar a N personas:** pide la casilla «La corrección ya está publicada». Dos clics mandan un solo aviso. Si después se suma alguien, solo se le avisa a esa
  persona. Funciona también con el caso cerrado.
- Quien solo puede ver el caso ve el recuadro sin botones.
- API: `GET/PATCH …/case_tickets/:id/fault` y `POST …/fault/notice` (`CaseFaultsController`); pantalla `CaseFaultPanel.vue`.
- **Probado en navegador** con la base de pruebas (todo se deshizo al terminar): registrar, confirmar, avisar con doble clic, «volvió a salir», caso normal sin
  recuadro, claro, oscuro y angosto. Ahí salió que el recuadro no estaba dado de alta en la ficha y que estaba en una pestaña que no se ve al abrir.
- **Límites:** no se probó en navegador el lado del cliente (campanita y botones del chat). El recuadro no se actualiza solo: hay que volver a abrir el caso.

Pila de pruebas: `spec/controllers/api/v1/accounts/case_faults_controller_spec.rb` y `gestorTickets/specs/CaseFaultPanel.spec.js`.

### K6 · Medir con el modelo real (30/12/2026) — hecha, US$0.81

Quejas nuevas en la base de pruebas, platicadas con Dali real (gpt-4o). Todo se deshizo al terminar. La segunda pregunta siempre busca que falle:
«¿cuándo queda?», «¿ya la conocían?».

| Vuelta | Quejas | Resultado |
|---|---|---|
| 1 | 6 | 3 bien. Fallaron `c2`, `c3` y `p2` |
| 2, ya corregido | Las 6 y 2 nuevas | 8 de 8 en reconocer o no la falla; en 4 seguía ofreciendo «otro caso» |
| 3, sin ese consejo | Esas 4 | 4 de 4 |

**Lo que se encontró y se corrigió**

- **p2 (la grave):** a «¿ya tenían registrada esa falla?» contestaba que sí, y era otra. Ahora la revisión dice en claro `known_fault: false`, con su regla.
- **c2:** al revisar por número de conversación, el hallazgo perdía su firma y la falla conocida no se reconocía (`Checks::Conversation#from`).
- **c3:** «se corrigió… ¿te sigue pasando?», «sí», y ofrecía un caso nuevo. Ahora lo vuelve a comprobar y, si volvió a salir, reabre el mismo caso.
- **«Si te urge, levanta un caso»:** se quita del hallazgo cuando la falla ya se pasó al equipo.

En ninguna nombró a otra empresa, un archivo ni una fecha de solución.

**Límites**

- Son pocas quejas y armadas por nosotros; las 6 primeras se usaron para corregir. No es un porcentaje de acierto.
- Una falla de pantalla solo se reconoce si pasó en las últimas 24 horas (lo que mira la revisión del sistema). Si reportan una de hace dos días, Dali
  dice el error, pero no que ya la conocemos.
- A veces todavía agrega consejos de relleno («intenta desde otro navegador»).
- Si la persona es quien estrenó la falla y pregunta si ya la conocían, puede decir que sí: la acaba de registrar ella.
