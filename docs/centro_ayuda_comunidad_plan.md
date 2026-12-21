# Centro de ayuda · Comunidad y chat — plan v1.1

Rama `feat/centro_ayuda_comunidad` (desde `develop` ecf8cc6b0) · 2026-12-17 · D1–D7 confirmadas (2026-12-18) · **F0–F7 hechas**

## 1. Qué se pide

Tres cosas para el Centro de ayuda, **apagadas de inicio**: cada portal decide si las prende.

1. **Comunidad al final de cada artículo.** Los usuarios opinan, dan sugerencias, comparten soluciones o preguntan sobre ese tema.
2. **Dali aprende de la comunidad.** Lo aprobado de la comunidad también es información que Dali encuentra al contestar.
3. **Chat en el Centro de ayuda.** Se consultan dudas y en cada respuesta se califica si sirvió o no.

Ejemplo: `https://develop.wintook.com/hc/ayuda-dali/articles/kontrolya-agentes-vendedor-campana`

## 2. Cómo se ve

```
┌─ Centro de ayuda · artículo ───────────────────────────────────────────┐
│  Agentes vendedor de campaña                                          │
│  … texto del artículo (igual que hoy) …                               │
│                                                                       │
│  ¿Te sirvió este artículo?   [👍 Sí]  [👎 No]          ← (F3)          │
│ ───────────────────────────────────────────────────────────────────── │
│  Comunidad (5)                         [Opinión ▾] [Escribir…]  (F1)  │
│  ┌─────────────────────────────────────────────────────────────────┐  │
│  │ ✅ SOLUCIÓN · Laura M. · hace 2 días                     👍 12  │  │
│  │ «Si no te sale la firma, revisa que el correo esté verificado…» │  │
│  │    ↳ Responder                                                  │  │
│  ├─────────────────────────────────────────────────────────────────┤  │
│  │ 💡 SUGERENCIA · Pedro R. · hace 5 días                    👍 3  │  │
│  │ «Estaría bien poder copiar el vendedor a otra campaña»          │  │
│  └─────────────────────────────────────────────────────────────────┘  │
│                                                     ┌──────────────┐  │
│                                                     │ 💬 Pregúntale │  │  ← chat (F5)
│                                                     └──────────────┘  │
└───────────────────────────────────────────────────────────────────────┘
```

Tipos de comentario: **Opinión · Sugerencia · Solución · Pregunta**. Lo que escribe un usuario no se publica hasta que alguien de la cuenta lo aprueba (D3).

## 3. Cómo fluye

```
 Visitante ──escribe──► comentario (pendiente) ──► Moderación en el panel
                                                    │  aprobar / rechazar
                                                    │  marcar «solución»
                                                    │  «pasarlo al artículo»
                                                    ▼
                                         comentario aprobado ──► se ve en el portal
                                                    │
                       solo si el portal lo permite │ (D5)
                                                    ▼
          Dali / chat del portal ◄── search_guides: guía + «Lo que dicen los usuarios»

 Visitante ──pregunta──► Chat del portal ──► respuesta con sus artículos
                                              │
                                    👍 / 👎 (+ por qué)
                                              ▼
                     Panel: «Lo que preguntan en el chat»  (sin respuesta y 👎 primero)
```

## 4. Datos (borrador)

```
portals.config (jsonb, ya existe)
  community: { comments: false, chat: false, dali_learns: false, who: 'sesion', moderation: 'antes' }

portal_comments                         portal_comment_votes
  id, account_id, portal_id               comment_id, voter (usuario o huella), value
  article_id, parent_id (respuestas)
  kind: opinion|suggestion|solution|question     article_feedbacks  (👍👎 del artículo, F3)
  body (texto plano, nunca HTML)                   article_id, value, reason, voter
  author_name, user_id | contact_id | email
  status: pending|approved|rejected|hidden       portal_chats / portal_chat_messages  (F5)
  solution (bool), votes_count                     portal_id, visitante, pregunta, respuesta,
  moderated_by, moderated_at                       artículos citados, rating (👍/👎), reason
```

## 5. Fases

```
F0 Configuración ──► F1 Comunidad ──► F2 Moderación ──► F3 Votos y 👍👎 del artículo
                                                          │
                          F4 Dali aprende ◄───────────────┘
                                │
                          F5 Chat del portal ──► F6 Reporte de lo calificado ──► F7 Navegador
```

| Fase | Qué queda | Dónde |
|---|---|---|
| **F0** | Pestaña «Comunidad» al editar un portal: casillas Comentarios, Chat y «Dali aprende de la comunidad», todas apagadas. | `EditPortal.vue` + `portals.config` |
| **F1** | Sección Comunidad al final del artículo público: lista de aprobados, escribir y responder. Solo aparece si el portal la prende. | vista pública del artículo + API pública |
| **F2** | En el panel: pendientes, aprobar, rechazar, ocultar, marcar «solución» y «pasarlo al artículo» (copia el texto al editor). Aviso de pendientes. | Centro de ayuda › portal |
| **F3** | 👍 en comentarios y «¿Te sirvió este artículo?» con motivo opcional en 👎. Un voto por persona. | público + panel |
| **F4** | Si el portal lo permite, la búsqueda de Dali cuenta los comentarios aprobados (soluciones primero) y `read_guide` los entrega aparte como «Lo que dicen los usuarios», marcado como no oficial. | `Assistant::Guides`, `GuideTools` |
| **F5** | Botón de chat en el portal: contesta solo con los artículos (y comunidad aprobada) de ese portal, cita de qué artículo sale y pide 👍/👎 en cada respuesta. Límite de preguntas por visitante. | público + servicio nuevo |
| **F6** | Reporte: preguntas sin respuesta, respuestas con 👎 y artículos con más 👎; desde ahí se corrige el artículo. Para el portal de Dali se suma a «Preguntas sin respuesta» de Super Admin. | panel + Super Admin |
| **F7** | Prueba en navegador con un portal prendido y otro apagado. | develop.wintook.com |

## 6. Decisiones (confirmadas por el usuario el 2026-12-18, como se recomendaron)

| # | Pregunta | Decidido |
|---|---|---|
| **D1** | ¿Quién puede comentar y usar el chat? | **Portal de Dali:** solo usuarios con sesión en Kontrolya (se sabe quién es y su cuenta). **Portales de clientes:** cualquier visitante con nombre y correo, confirmado con un código. |
| **D2** | ¿El chat es aparte del chat en vivo que ya existe en el portal (widget de una bandeja)? | Sí, aparte: el chat del portal contesta con IA desde los artículos; si no sabe, ofrece «Hablar con una persona» que abre el widget de siempre, si el portal tiene uno. |
| **D3** | Moderación: ¿aprobar antes de publicar o publicar y luego quitar? | **Antes**, configurable por portal. Evita spam y datos personales a la vista. |
| **D4** | ¿Dali aprende directo de lo aprobado o solo de lo que alguien pase al artículo? | Directo de lo aprobado **solo si está marcado «solución»**, y siempre dicho como «otros usuarios comentan…». Lo demás sirve para mejorar el artículo a mano. |
| **D5** | ¿Lo aprendido se usa solo en el portal de Dali o también en los portales de clientes (sus agentes de IA)? | Primero solo en el portal de Dali y en el chat de cada portal. Usarlo en los agentes de IA de clientes queda para después. |
| **D6** | ¿Con qué llave de OpenAI contesta el chat de un portal de cliente? | La de la integración OpenAI de esa cuenta; sin integración, el chat no se puede prender. El de Dali, con la de Kontrolya. |
| **D7** | ¿Los comentarios se ven en todos los idiomas del portal o por idioma? | Por artículo, sin importar el idioma (hoy casi todo está en español). |

## 7. Riesgos y cuidados

- **Spam y abuso:** límite por persona e IP, enlaces sin hacer clic (`nofollow`), texto plano, moderación antes (D3).
- **Datos personales:** no mostrar correos; aviso «no escribas teléfonos ni contraseñas».
- **Dali repitiendo algo falso:** por eso D4 solo toma soluciones marcadas, y siempre separadas de la guía oficial.
- **`rake assistant:guides:publish`** reescribe los artículos del portal de Dali: los comentarios van en su propia tabla y no se pierden al publicar; si un artículo se archiva, sus comentarios se ocultan, no se borran.
- **Costo:** el chat gasta OpenAI por pregunta; límite diario por portal configurable.

## 8. Bitácora

### F0 · Configuración (2026-12-18) — hecha

**Qué se hizo**
- Pestaña nueva «Comunidad» al editar un portal (Centro de ayuda › portal › Configuración), después de «Idiomas».
- Tres casillas, todas apagadas de inicio: «Comentarios en los artículos», «Chat con IA en el portal» y, solo en el portal «Guías de Dali», «Dali aprende de la comunidad».
- Con Comentarios prendido aparece «¿Cuándo se publica un comentario?»: cuando alguien de la cuenta lo aprueba (de inicio) o de inmediato.
- Se guarda en `portals.config['community']`; no hay migración.
- Archivos: `app/models/concerns/portal_community.rb`, `app/models/portal.rb`, `app/controllers/api/v1/accounts/portals_controller.rb`, `app/views/api/v1/accounts/portals/_portal.json.jbuilder`, `EditPortalCommunity.vue`, `EditPortal.vue`, `helpcenter.routes.js` y textos en `helpCenter.json` (es y en).

**Cómo funciona**
- Cada pantalla manda solo su parte de la configuración y el servidor la junta con lo guardado: guardar la Comunidad no borra los idiomas, y cambiar idiomas no apaga la Comunidad (antes, cualquier envío de `config` reemplazaba todo).
- El chat de un portal de cliente solo se prende si la cuenta tiene la integración de OpenAI (D6); si no, la casilla sale bloqueada con el aviso en rojo. El de Dali no la necesita. Si el chat ya estaba prendido y después se quita OpenAI, guardar otras cosas no falla.
- «Dali aprende» solo se acepta en el portal de Dali (D4/D5).
- Por ahora solo guarda la elección: nada se ve todavía en el portal público (eso es F1 y F5).

**Pruebas**
- `spec/models/concerns/portal_community_spec.rb` (7) + 2 nuevas en `spec/controllers/api/v1/accounts/portals_controller_spec.rb`: 39 ejemplos con `portal_spec`, 0 fallas. Rubocop y eslint sin ofensas.
- Fallas que ya existían, iguales sin este cambio: 7 en las pruebas del portal público y de `assistant_portal_spec`, y `article_spec.rb:35` (tope de 40,000 contra 20,000).
- Navegador sin ventana en develop, portal «Guías de Dali»: se ven las 5 pestañas, las 3 casillas apagadas y el chat sin bloqueo; sin errores en consola. No se guardó nada.

**Cómo se usa**
- Centro de ayuda › el portal › Configuración › pestaña «Comunidad» › marcar lo que se quiera › Guardar.

### F1 · Comunidad en el artículo público (2026-12-18) — hecha

**Qué se hizo**
- Al final de cada artículo del portal público aparece la sección «Comunidad», solo si el portal prendió «Comentarios en los artículos».
- Se escribe eligiendo el tipo (Opinión, Sugerencia, Solución o Pregunta) y se puede responder a un comentario publicado (un solo nivel).
- Quién puede escribir (D1):
  - **Portal de Dali:** solo con la sesión del panel de Kontrolya; sin sesión sale «Inicia sesión en Kontrolya para comentar».
  - **Portales de clientes:** nombre y correo, confirmado con un código de 6 dígitos que llega por correo; se recuerda 90 días en ese navegador y se puede «Cambiar».
- Tabla nueva `portal_comments` (migración `20261218103217`); el correo del autor nunca se muestra y el nombre sale corto («Laura M.»).
- Archivos: `app/models/portal_comment.rb`, `app/services/portal_community/{visitor,email_code,limiter}.rb`, `app/mailers/portal_community_mailer.rb` + vista, `Public::Api::V1::Portals::{Comments,CommunityIdentities}Controller`, rutas `hc/:slug/articles/:article_slug/comments` y `hc/:slug/community/{code,verify,identity}`, `PortalCommunity.vue`, `CommunityComment.vue`, `portal/api/community.js`, `portalHelpers.js`, `articles/show.html.erb` y textos en `config/locales/portal_community.{es,en}.yml`.

**Cómo funciona**
```
 artículo público ──► ¿comentarios prendidos? ──no──► igual que siempre
                              │ sí
                              ▼
               GET …/comments  (aprobados + los pendientes propios)
                              │
        ┌──── portal de Dali ─┴─ portal de cliente ────┐
        │ cookie de sesión del panel                   │ nombre + correo ──► código (15 min)
        ▼                                              ▼
   POST …/comments ──► moderación «antes» → pendiente (solo el autor lo ve, «Pendiente de aprobación»)
                       moderación «después» → publicado de inmediato
```
- Límites: 5 comentarios por persona cada 10 minutos; código: 3 envíos por correo cada 15 minutos, 5 intentos y 10 pedidos por IP por hora.
- Texto plano siempre (se pinta como texto, nunca como HTML), de 3 a 2,000 caracteres.
- Publicar las guías de Dali no borra artículos, así que los comentarios no se pierden; si se borra un artículo, se borran sus comentarios.
- Aprobar, rechazar y marcar «solución» en el panel llega en F2: mientras tanto, con moderación «antes», los comentarios se quedan pendientes.

**Pruebas**
- `spec/models/portal_comment_spec.rb` (6), `spec/controllers/public/api/v1/portals/comments_controller_spec.rb` (12) y `community_identities_controller_spec.rb` (5): con las de F0, 49 ejemplos, 0 fallas. Rubocop y eslint sin ofensas.
- Las 5 fallas de `articles_controller_spec` y `categories_controller_spec` del portal público ya existían: en pruebas no hay JavaScript compilado (`Webpacker::Manifest::MissingEntryError`). La prueba nueva de la página simula ese manifiesto.
- Navegador sin ventana en develop, artículo «kontrolya-agentes-vendedor-campana» del portal de Dali: sin sesión sale «Inicia sesión»; con sesión sale «Comentas como …», los 4 tipos y «Publicar». No se publicó nada y la sesión de prueba se borró.
- Hallazgo: en develop la Comunidad del portal de Dali quedó prendida el 2026-12-18 a las 21:28 UTC desde la pestaña (comentarios, chat y «Dali aprende», con moderación «después»); no lo hizo esta fase.

**Cómo se usa**
- Centro de ayuda › el portal › Configuración › «Comunidad» › prender «Comentarios en los artículos» › Guardar. Abrir cualquier artículo publicado del portal: la sección sale al final.

### F2 · Moderación en el panel (2026-12-18) — hecha

**Qué se hizo**
- Opción nueva «Comunidad» en el menú lateral del portal (Centro de ayuda), con el número de comentarios pendientes. Solo aparece si el portal tiene prendidos los comentarios.
- Pantalla «Comunidad · comentarios» con pestañas Pendientes, Publicados, Rechazados y Ocultos; los pendientes salen del más viejo al más nuevo.
- Cada comentario muestra tipo, autor completo con su correo (y, si escribió con sesión del panel, sus cuentas), fecha, el artículo (liga al editor y «Ver en el portal») y, si es respuesta, a quién responde.
- Acciones: **Aprobar**, **Rechazar**, **Ocultar**, **Volver a publicar**, **Marcar como solución / Quitar «solución»** y **Pasar al artículo** (copia el texto y abre el editor del artículo en otra pestaña para pegarlo donde convenga).
- Queda registrado quién lo revisó y cuándo.
- Archivos: `app/controllers/api/v1/accounts/portal_comments_controller.rb` + vistas jbuilder, `app/policies/portal_comment_policy.rb`, `PortalComment#moderate!`, ruta `portals/:portal_id/comments`, `community_pending_count` en el JSON del portal, `PortalCommunityModeration.vue`, `api/helpCenter/portalComments.js`, `helpcenter.routes.js`, `HelpCenterLayout.vue` y textos (`helpCenter.json` y `SIDEBAR.HELP_CENTER.COMMUNITY` en `settings.json`, es y en).

**Cómo funciona**
```
 Pendientes ──Aprobar──► Publicados ──Ocultar──► Ocultos ──Volver a publicar──┐
     │                      │  ▲                                              │
     └──Rechazar──► Rechazados │  └──────────────────────────────────────────────┘
                     (Aprobar) │
                Marcar como solución  (también publica; rechazar u ocultar le quita la marca)
```
- Pueden moderar: administradores, miembros del portal y roles con «knowledge_base_manage» (igual que los artículos). Un agente que no es miembro recibe 401.
- Si se oculta o rechaza un comentario, sus respuestas dejan de verse en el portal.
- El número del menú se actualiza al moderar, sin recargar.

**Pruebas**
- `spec/controllers/api/v1/accounts/portal_comments_controller_spec.rb` (8) y 2 más de `moderate!` en `portal_comment_spec.rb`: con todo lo de la Comunidad, `portal_spec` y `articles_controller_spec`, 88 ejemplos, 0 fallas. Rubocop y eslint sin ofensas.
- Navegador sin ventana, cuenta 2, portal de Dali: menú «Comunidad» con su número, pestañas y «No hay comentarios aquí». Las tarjetas se revisaron con dos comentarios simulados en el navegador (no en la base): se corrigió un renglón en blanco al inicio del texto (también en el portal público), el color de «Pregunta» y el número del menú cuando el portal carga después. No se aprobó ni guardó nada; la sesión de prueba se borró.

**Cómo se usa**
- Centro de ayuda › el portal › «Comunidad» en el menú lateral › pestaña «Pendientes» › Aprobar, Rechazar o Marcar como solución.

### F3 · Votos y «¿Te sirvió este artículo?» (2026-12-18) — hecha

**Qué se hizo**
- **Portal público**, arriba de la Comunidad: «¿Te sirvió este artículo? 👍 Sí / 👎 No». Con 👎 se abre «¿Qué te faltó o qué no quedó claro? (opcional)». Después sale el agradecimiento y «Cambiar respuesta».
- **👍 en cada comentario publicado**, con su número; se pone y se quita con el mismo botón. Nadie vota su propio comentario ni uno pendiente.
- **Panel:** pestaña nueva «Valoraciones» en Centro de ayuda › portal › Comunidad: cada artículo con sus 👍 y 👎, primero los de más 👎, con los 3 últimos motivos. Las tarjetas de moderación muestran los 👍 de cada comentario.
- Tablas nuevas `portal_comment_votes` y `article_feedbacks` (migración `20261218114352`).
- Archivos: `PortalCommentVote`, `ArticleFeedback`, `PortalCommunity::Visitor.voter_key`, concern `PortalCommunityContext` (lo común de los controladores públicos), `Public::Api::V1::Portals::CommunityVotesController` (rutas `…/comments/:id/vote` y `…/feedback`), `Api::V1::Accounts::ArticleFeedbacksController` (ruta `portals/:portal_id/article_feedbacks`), `PortalCommunity.vue`, `CommunityComment.vue`, `PortalCommunityModeration.vue` y textos.

**Cómo funciona**
```
 visitante ──► ¿identificado? ──sí──► su llave (usuario o correo)
                    │ no
                    ▼
          cookie firmada anónima «hc_voter» (2 años, se crea al primer voto)
                    │
     ┌──────────────┴──────────────┐
  👍 comentario (pone/quita)    ¿Te sirvió? up/down (+ motivo con 👎), una por artículo, se puede cambiar
                                   │
                                   ▼
                     Panel › Comunidad › Valoraciones (más 👎 primero)
```
- Sale solo si el portal tiene prendidos los «Comentarios en los artículos» (no hay casilla aparte).
- Límite: 60 votos por IP cada 10 minutos.
- Hueco conocido: quien vota sin identificarse y después se identifica puede votar otra vez (son dos llaves distintas).

**Pruebas**
- `community_votes_controller_spec.rb` (6) y `article_feedbacks_controller_spec.rb` (2): con todo lo de la Comunidad, `portal_spec`, `articles_controller_spec` y `article_spec`, 116 ejemplos; la única falla es `article_spec.rb:35` (tope de caracteres, ya existía). Las 5 del portal público siguen igual (sin JavaScript compilado en pruebas). Rubocop y eslint sin ofensas.
- Navegador sin ventana: en el artículo de campañas del portal de Dali se probó con clics 👎 → motivo → agradecimiento y el 👍 de un comentario (4 → 5), con las respuestas del servidor simuladas en el navegador; en el panel, «Valoraciones» con datos simulados. No se guardó nada (0 comentarios, 0 votos, 0 valoraciones en develop) y la sesión de prueba se borró. Los emojis salen como cuadros solo porque el servidor no tiene fuente de emojis.

**Cómo se usa**
- Visitante: al final de cualquier artículo, «¿Te sirvió este artículo?» y 👍 en los comentarios.
- Equipo: Centro de ayuda › el portal › «Comunidad» › pestaña «Valoraciones».

### F4 · Dali aprende de la comunidad (2026-12-18) — hecha

**Qué se hizo**
- Si el portal «Guías de Dali» tiene prendido «Dali aprende de la comunidad», Dali usa los comentarios **aprobados y marcados «solución»** (D4) de los artículos de sus guías. Lo pendiente, rechazado, oculto o sin la marca nunca cuenta.
- **Buscar (`search_guides`):** el texto de esas soluciones suma como el cuerpo de su guía (el peso más bajo: título y palabras clave valen más), así una guía también aparece por algo que solo resolvió la comunidad. El resultado trae `user_solutions: N`.
- **Leer (`read_guide`):** la guía llega igual que siempre y, aparte, `community: { note, solutions: [{ author, text, votes, date }] }` con hasta 5 soluciones, las más votadas primero. La nota y la descripción de la herramienta le dicen al modelo que **no es oficial**, que lo use solo si la guía no lo resuelve y que lo diga como «otros usuarios comentan que…».
- Archivos: `app/services/assistant/guide_community.rb` (nuevo), `guides.rb`, `guide_tools.rb` y `guide_tool_definitions.rb`.

**Cómo funciona**
```
 Panel › Comunidad › «Marcar como solución»  ──►  portal_comments (approved + solution)
                                                        │  solo si community.dali_learns (portal de Dali)
                                                        ▼
 Dali: search_guides ── guía + texto de soluciones (peso 1) ──► resultado con user_solutions
       read_guide    ── content (guía oficial, sin tocar)
                        community: { note: «NO es oficial…», solutions: [...] }  ──► «otros usuarios comentan que…»
```
- Las guías divididas (part_of) siguen ocupando un solo lugar: cada parte es su propio artículo y lleva sus propios comentarios.
- Publicar las guías (`rake assistant:guides:publish`) reescribe el texto del artículo pero no borra el artículo, así que sus soluciones siguen.
- D5: por ahora solo el portal de Dali; el chat de cada portal (F5) lo usará también.

**Pruebas**
- `spec/services/assistant/guide_community_spec.rb` (4): solo aprobadas y con marca, orden por votos, la búsqueda encuentra la guía por una palabra que solo está en la solución, `read_guide` la entrega aparte sin tocar el texto, y apagado no usa nada. Con las pruebas de guías existentes (guides, guide_tools, guide_publisher, guide_freshness): 52 ejemplos, 0 fallas. Rubocop sin ofensas.
- En develop, sin escribir nada: con «Dali aprende» prendido y 0 soluciones, la búsqueda da lo mismo de antes («¿cómo agendo una tarea?» → agenda; «¿cómo creo una campaña con vendedor?» → agentes_vendedor_campana).
- No se probó una respuesta real de Dali con OpenAI (falta una solución real marcada).

**Cómo se usa**
- Centro de ayuda › «Guías de Dali» › Configuración › Comunidad › prender «Dali aprende de la comunidad». Después, en «Comunidad», marcar como solución lo que sirva: desde ese momento Dali lo encuentra.

### F5 · Chat con IA del portal (2026-12-18) — hecha

**Qué se hizo**
- Botón flotante «Pregúntale» en todas las páginas del portal (no en la vista incrustada), solo si el portal prendió «Chat con IA en el portal». Abre un panel con la plática del día.
- Contesta SOLO con los artículos publicados de ese portal: busca los que mejor coinciden (la misma puntuación de las guías de Dali, con soluciones aprobadas de la comunidad sumando) y le manda al modelo los 4 mejores. Cada respuesta dice de qué artículos sale («Sale de:» con liga) y pide «¿Te sirvió? 👍 👎»; con 👎 se puede escribir qué faltó.
- Si ningún artículo coincide **no se llama a OpenAI**: contesta «No encontré eso en este Centro de ayuda…». Si no supo y el portal tiene el widget de siempre, ofrece «Hablar con una persona», que lo abre (D2).
- Quién lo usa (D1): portal de Dali, con sesión del panel; portales de clientes, con el correo confirmado por código (el formulario se volvió un componente, `CommunityIdentify.vue`, que comparten comentarios y chat).
- Llave (D6): portal de Dali → la de Kontrolya; si el servidor no la tiene (develop), la integración OpenAI de la cuenta dueña del portal. Portal de cliente → la integración OpenAI de su cuenta, nunca la cortesía. Modelo: `AiModels::AGENTS` (gpt-4.1-mini, el de los que hablan con clientes).
- Límites: 20 preguntas por visitante al día y 300 por portal al día (tope de gasto); preguntas de 2 a 500 caracteres.
- Tablas nuevas `portal_chats` y `portal_chat_messages` (migración `20261218121948`): pregunta, respuesta, artículos citados, si supo contestar, calificación y motivo. Son la base del reporte de F6.
- Archivos: `PortalChat`, `PortalChatMessage`, `PortalCommunity::ArticleSearch`, `PortalCommunity::ChatAnswer`, `Public::Api::V1::Portals::ChatsController` (rutas `hc/:slug/chat`, `…/chat/messages`, `…/chat/messages/:id/rating`; la GET va antes de `hc/:slug/:locale`), `layouts/portal.html.erb`, `PortalChat.vue`, `CommunityIdentify.vue`, `portalHelpers.js`, `api/community.js` y textos.

**Cómo funciona**
```
 «Pregúntale» ──► ¿identificado? (D1) ──no──► iniciar sesión / correo + código
                        │ sí
                        ▼
                 ArticleSearch(pregunta) ──nada──► «No encontré eso…» (sin OpenAI) ──► [Hablar con una persona]
                        │ 1–4 artículos (+ soluciones aprobadas, no oficiales)
                        ▼
                 OpenAI (llave D6, gpt-4.1-mini, JSON) ──► respuesta + «Sale de:» (solo artículos reales de la búsqueda)
                        │
                        ▼
                 👍 / 👎 (+ qué faltó) ──► portal_chat_messages.rating  ──► F6 reporte
```

**Pruebas**
- `spec/services/portal_community/{article_search,chat_answer}_spec.rb` (3 + 6, OpenAI simulado con WebMock: sin coincidencias no llama, llave de la cuenta, llave de Kontrolya y su respaldo, solo citas reales, soluciones como no oficiales) y `chats_controller_spec.rb` (7: apagado, sin sesión, preguntar y guardar, calificar y que otro no pueda, idioma del portal, límite, botón en la página). Con todo lo de la Comunidad, 0 fallas nuevas; rubocop y eslint sin ofensas.
- Navegador sin ventana en el portal de Dali: sin sesión pide iniciar sesión; con sesión pregunta, «Sale de:», 👎 con motivo → «Gracias por calificar», y «no encontré» (las respuestas simuladas en el navegador; no se gastó OpenAI ni se guardó nada).
- Hallazgo con una prueba real del usuario en develop (22:00 UTC, 2 preguntas): contestó «I could not answer right now». Dos causas, corregidas: (1) develop no tiene la llave de Kontrolya → ahora usa la de la cuenta dueña del portal; (2) las rutas del chat no traen idioma → ahora va en el idioma principal del portal.
- Respuesta real confirmada después del arreglo (22:04 UTC, «Para agregar un canal de WhatsApp: 1. Ve a Ajustes › Bandejas…»).

**Cómo se usa**
- Centro de ayuda › el portal › Configuración › Comunidad › prender «Chat con IA en el portal» › Guardar. En el portal sale «Pregúntale» abajo a la derecha.

### F6 · Reporte de lo calificado (2026-12-18) — hecha

**Qué se hizo**
- Pestaña **«Chat»** en Centro de ayuda › Comunidad, con dos listas: **Sin respuesta** (el chat no supo) y **Con 👎** (el visitante dijo que no le sirvió). Cada fila: quién y cuándo, la pregunta, lo que contestó, el motivo del 👎 y los artículos que citó.
- Desde la fila: **Abrir artículo** (el primero citado, en otra pestaña), **Crear artículo** (copia la pregunta y abre uno nuevo) y **Ya lo revisé** (la saca de la lista y guarda quién y cuándo; columnas nuevas `reviewed_at` y `reviewed_by_id`, migración `20261218153741`).
- **Valoraciones** ahora suma «Chat 👍 / Chat 👎» de las respuestas que citaron el artículo; los artículos con más 👎 de los dos lados van primero.
- **Portal de Dali → Super Admin › Preguntas sin respuesta** (`PortalCommunity::DaliGap`, pantalla «Centro de ayuda · chat»): lo que el chat no supo (sin artículos → «Sin guía»; con artículos → «La guía no lo cubre») y el 👎 a una respuesta que sí contestó («La guía no lo cubre», con el motivo y la guía citada). Una falla de OpenAI **no** se registra: no es un hueco de las guías.
- Archivos: `Api::V1::Accounts::PortalChatQuestionsController` (ruta `portals/:slug/chat_questions`), `PortalCommunity::DaliGap`, `PortalChatMessage` (scopes, `question`, `review!`), `ArticleFeedbacksController` (`chat_tally`), `PortalChatReport.vue`, `PortalCommunityModeration.vue`, `portalComments.js` y textos es/en.

**Cómo funciona**
```
 portal_chat_messages (respuestas)
   ├─ answered=false, sin 👎, sin revisar ──► pestaña Chat › Sin respuesta ─┐
   ├─ rating=down,       sin revisar     ──► pestaña Chat › Con 👎 ─────────┤──► Abrir / Crear artículo ──► Ya lo revisé
   └─ rating up/down + article_ids       ──► Valoraciones (Chat 👍/👎 por artículo)
 portal de Dali: no supo / 👎 ──► AssistantGuideGap (Super Admin › Preguntas sin respuesta)
                  falla OpenAI ──✗ (no se registra)
```

**Pruebas**
- `portal_chat_questions_controller_spec.rb` (4: listas con pregunta/motivo/artículos, «Ya lo revisé», permisos y otro portal, chat en Valoraciones), `dali_gap_spec.rb` (3) y en `chats_controller_spec` el 👎 de Dali llega a Super Admin y la falla de OpenAI no. Con todo lo de la Comunidad: 148+ ejemplos, solo las 5 fallas viejas del portal público; rubocop y eslint limpios; develop compila.
- Navegador sin ventana en develop (portal de Dali, lectura real): la pestaña Chat mostró las 4 preguntas reales del usuario que fallaron antes del arreglo; «Ya lo revisé» se simuló (no se marcó nada). Valoraciones vacía (nadie ha calificado aún).
- Ojo: esas 4 preguntas (fallas de OpenAI de antes del arreglo) siguen en «Sin respuesta»; se pueden quitar con «Ya lo revisé».

**Cómo se usa**
- Centro de ayuda › el portal › Comunidad › pestaña **Chat**: revisar, corregir o crear el artículo, y «Ya lo revisé».

### F7 · Prueba en navegador, portal prendido y apagado (2026-12-18) — hecha

Solo lectura en develop.wintook.com (red de seguridad en el script: cualquier POST/PATCH/DELETE a comunidad, chat o portal se bloqueaba; no hubo ninguno). Prendido = `ayuda-dali` (comentarios, chat y Dali aprende); apagado = `universidad-casauranc` (sus 32 artículos son borradores, así que no hay página de artículo pública que ver; eso lo cubren las pruebas automáticas).

```
                         PRENDIDO (ayuda-dali)            APAGADO (universidad-casauranc)
 Página del artículo     comunidad ✔ «¿Te sirvió?» ✔       — (sin artículos publicados)
 Sin sesión              «Inicia sesión» ✔ (sin formulario)
 Con sesión              formulario ✔ con 4 tipos ✔
 «Pregúntale»            ✔ en artículo y en portada          ✘ (no existe ni el contenedor)
 GET /hc/:slug/chat      200                                  404
 GET …/comments          200                                  404
 Celular 390 px          panel 350×512, cabe ✔
 Panel › menú            «Comunidad» ✔                        sin «Comunidad» ✔
 Panel › /community      —                                    aviso «está apagada» ✔
 Panel › Configuración   3 casillas marcadas                  2 casillas, ninguna marcada ✔
```

- Sin errores de JavaScript propios. Uno ajeno en la portada del portal apagado: `Failed to parse color: ""` de `portalThemeHelper.js` (código de siempre) porque ese portal no tiene color; no es de esta rama.
- Datos después de la prueba, sin cambios: 0 comentarios, 0 valoraciones, 0 votos, 1 plática (la del usuario), 0 revisadas, el portal apagado sigue apagado. Sesión de prueba borrada.
- Queda para una prueba con OK: un portal de cliente prendido (identificarse por correo con código; en develop los correos no salen) y escribir de verdad (comentar, moderar, calificar).

### F5b · Chat a página completa y respuestas con formato (2026-12-18, pedido del usuario) — hecha

**Por qué:** en el globo flotante (350 px) y con texto plano las respuestas se veían amontonadas.

**Qué cambió**
- Ya no hay globo. En la barra del portal hay un selector **«Artículo | Pregúntale»** («Artículos» fuera de un artículo): el chat ocupa el lugar y el ancho del artículo (`max-w-3xl`), y al volver el artículo regresa a donde estaba. `#preguntale` en la dirección abre directo el chat. Ya no choca con el widget de chat en vivo.
- Respuestas con formato: el modelo escribe Markdown sencillo (frase directa, pasos en lista numerada, menús y botones en **negritas**, párrafos cortos) y se muestra con el mismo estilo que los artículos (`prose`, con `MessageFormatter`, HTML apagado). La pregunta va a la derecha; las fuentes como tarjetas «Sale de:»; 👍/👎 abajo; caja de texto fija al pie (Enter envía, Mayús+Enter salto de renglón).
- El artículo abierto va primero como contexto (`ArticleSearch#search(prefer:)`, marcado «ARTÍCULO ABIERTO» en el prompt), para entender «¿y esto dónde lo veo?».
- Archivos: `_header.html.erb`, `layouts/portal.html.erb` (`#cw-hc-read` / `#cw-hc-chat-page`), `portalHelpers.js`, `PortalChat.vue`, `api/community.js`, `ChatsController#open_article`, `ChatAnswer`, `ArticleSearch` y textos.

```
 [ Guías de Dali ]                         [ Artículo | Pregúntale ]  Sistema
 ───────────────────────────────────────────────────────────────────────────
   #cw-hc-read  (la página de siempre)   ⇄   #cw-hc-chat-page (PortalChat.vue)
```

**Pruebas:** 23 de 23 (nuevas: artículo abierto primero, prompt con formato y marca, el controlador pasa el artículo, selector solo si está prendido); rubocop y eslint limpios; navegador (escritorio y celular, respuesta simulada; sin gastar OpenAI ni guardar): selector, plática, formato, tarjetas y regreso al artículo.
- Pedido del usuario (mismo día): la respuesta debe traer la liga al artículo de donde salió. Ahora `ChatAnswer#with_article_link` cierra cada respuesta contestada con «Más detalle en el artículo: [título](/hc/…/articles/…)» (el primero citado; no se repite si el modelo ya la puso). Las ligas a la app que ya venían en los artículos siguen igual. Prueba en `chat_answer_spec`.
- Pedido del usuario (21/12/2026): se quitaron de la página del chat los dos textos de ayuda (`chat_intro` bajo el título y `chat_empty` cuando no hay preguntas). Solo queda el título y la caja para escribir. Después (mismo día) el ancho pasó de `max-w-3xl` (768 px) a `max-w-5xl` (1024 px), alineado con la barra de arriba.
- Pedido del usuario (21/12/2026): en el chat solo se desplazan las preguntas y respuestas; el título y la caja «Escribe tu pregunta» quedan fijos. En modo chat la página mide lo que la pantalla (`h-screen` + `100dvh`), el pie de página se oculta y la barra de desplazamiento va en la orilla. Al volver a «Artículo» todo regresa como estaba. Probado en el navegador sin ventana (escritorio 1366×768 y celular 390×780) con una plática simulada de 16 mensajes, sin escrituras.
- Pedido del usuario (21/12/2026): en el encabezado del artículo, junto a «Última actualización», va la liga «Comentarios (N)» (`portal_community.header_link`; cuenta comentarios y respuestas aprobados). Lleva a `#comunidad`, el bloque de «¿Te sirvió?» y Comunidad. Solo sale si el portal tiene prendidos los comentarios. Probado en escritorio y celular sin escrituras.
- Pedido del usuario (21/12/2026): (1) un 👎 cuenta una sola vez en «Preguntas sin respuesta» de Super Admin: `DaliGap.rating_changed(portal, message, antes)` suma solo al pasar a 👎, el motivo que llega después actualiza la respuesta sin sumar (`AssistantGuideGap.record!(count: false)`), y si la persona cambia a 👍 se descuenta (`AssistantGuideGap.uncount!`: resta uno o quita el registro si era el único). (2) 👍/👎 siempre se pueden cambiar: el elegido queda marcado y «¿Qué faltó?» aparece debajo con el cursor puesto; al pulsar 👍 se cierra. (3) Se quitó el bloque «Sale de:» (la respuesta ya cierra con «Más detalle en el artículo: …»); se borraron `chat_sources` y `chat_source_arrow`. Pruebas: 2 nuevas en `dali_gap_spec` (25/25 del chat). En el navegador sin ventana se simuló 👎 → 👍 → 👎 → motivo, sin escrituras.

## F5c · Volver a buscar con 👎 y «Nueva conversación» (21/12/2026)

Pedido del usuario: al dar 👎, que el chat vuelva a buscar información las veces que se configure antes de preguntar «¿Qué faltó?»; y poder empezar una plática nueva.

```
 Configuración › Comunidad › Chat:  «Si le dan 👎, volver a buscar»  [Ninguna | 1 vez* | 2 veces | 3 veces]
                                                                       (community.chat_retries, 0–3, 1 por defecto)

 Visitante                Portal (PortalChat.vue)                   Servidor (ChatsController)
 ─────────                ───────────────────────                   ──────────────────────────
 👎 a la respuesta ─────► POST …/messages/:id/rating {down} ──────► rate!  ·  retry = retryable?(chat_retries)
                                                                    DaliGap: no cuenta todavía (final: false)
                   ◄──── {retry: true}
 «Busco otra respuesta…» POST …/messages/:id/retry ───────────────► ChatAnswer.answer(pregunta, rejected: cadena)
                                                                    · sin los artículos ya citados
                                                                    · el modelo ve «RESPUESTAS QUE NO LE SIRVIERON»
                   ◄──── «OTRA RESPUESTA» (attempt 1, retry_of_id)
 👎 otra vez … hasta agotar los intentos ──► {retry: false} ──────► DaliGap: ahora sí suma (gap_counted = true)
 «¿Qué faltó?» ─────────► rating {down, reason} ──────────────────► solo actualiza el motivo, no suma

 Si no queda ningún artículo distinto: «No encontré otra respuesta… Cuéntanos qué faltó» (sin 👍👎) → «¿Qué faltó?»
 del 👎 anterior; ese 👎 cuenta en Super Admin. Si hay widget, también «Hablar con una persona».

 «Nueva conversación» (junto al título) ─► POST …/chat/restart ───► abre plática nueva si la de hoy ya tiene mensajes
                                                                    (la anterior queda guardada; el límite diario no se reinicia)
```

- **Migración** `20261221153417_add_retries_to_portal_chat_messages.rb`: `attempt` (0 = respuesta; 1–3 = intentos), `retry_of_id` (índice), `gap_counted`.
- **Modelo:** `PortalChatMessage#retryable?(max)` (última de la plática, 👎, sí había contestado, `attempt < max`), `#attempts_chain`, `#question_message`.
- **Búsqueda:** `ArticleSearch#search(exclude:)`; `ChatAnswer#answer(rejected:)` → `no_other` si no queda artículo distinto.
- **Super Admin (portal de Dali):** `DaliGap.rating_changed(portal, message, final:)` con `gap_counted`: el 👎 suma solo cuando es definitivo; el motivo no suma; 👎→👍 descuenta solo si había sumado. `DaliGap.no_other` para cuando no hubo otra respuesta.
- **Panel:** select en Configuración › Comunidad; en Comunidad › Chat la respuesta de un intento dice «Contestó (intento N)».
- **Límites:** cada intento cuenta como pregunta (20 por visitante y 300 por portal al día).
- **Pruebas:** `chat_answer_spec` (+2), `chats_controller_spec` (+4), `dali_gap_spec`, `portal_community_spec` (+1). Conjunto de la Comunidad: 326 ejemplos, solo fallan las 5 viejas (falta el JS compilado en pruebas). Navegador sin ventana: 👎 → «Busco otra respuesta…» → «Otra respuesta» → 👎 → «¿Qué faltó?» → gracias; «No encontré otra»; «Nueva conversación»; panel con «1 vez» seleccionado. Todo simulado, sin escrituras; sesión de prueba borrada.

## Límites del chat configurables por portal (21/12/2026, pedido del usuario)
- Antes estaban fijos en el código (20 preguntas por persona, 300 por portal al día, 500 caracteres, 5 casos por
  persona al día). Ahora viven en `portals.config['community']['limits']` y se cambian en Configuración ›
  Comunidad › «Límites del chat» (se ve con el chat prendido; el de casos, solo con el caso prendido).
- Rangos (`PortalCommunity::LIMITS`): preguntas por persona 1–500, por portal 1–20,000, largo 100–2,000,
  casos por persona 1–50. Vacío = el de siempre; fuera de rango se ajusta al más cercano. Sin migración.
- El chat del portal toma el largo máximo que manda el servidor (`max_question` en `GET …/chat`).
- Pruebas: chats_controller_spec (tope por persona, por portal y largo), portal_community_spec (valores de
  siempre y ajuste al rango), chat_case_spec (tope de casos desde la configuración). 83 ejemplos, 0 fallas.
- Sin probar en navegador.
