# Bajar los artículos del foro (foro.kontrolya.com) al Centro de ayuda — plan v1.2

Rama: `feat/foro_a_centro_ayuda` (desde develop 0574b7546). Fecha: 21/12/2026.
Estado: **F0–F4 hechas; F6 con «APIs»**. 21/12/2026: el usuario confirmó D1 con cambio (va en «Guías de Dali») y D2–D10 como se
recomendaron; D11 confirmada como se recomendó (Dali usa el foro como respaldo, F7). **D1–D11 cerradas.**
No hay código todavía.

---

## 1. Qué se pide

Traer los temas del foro de Kontrolya (Discourse) como **artículos** de un portal del Centro de ayuda, para
que se lean ahí, que el chat con IA del portal conteste con ellos y que no haya que copiarlos a mano.

---

## 2. Qué hay en el foro (leído el 21/12/2026 por su API pública, sin llave)

| Categoría | Temas | ¿Sirve como artículo? |
|---|---:|---|
| Soporte | 339 | Sí, en su mayoría «cómo hacer…» |
| General | 116 | Mezclado (bienvenidas, guías de WhatsApp/TikTok) |
| Wintook | 82 | Sí («Cómo agregar un contacto…», «Conectar OpenAI…») |
| Manuales | 48 | Sí, son los más largos (el de Meta trae 84 imágenes) |
| ¿Qué hay de nuevo? | 27 | Novedades: sirven con fecha |
| Novedades WhatsApp y Meta | 13 | Novedades |
| Versiones | 12 | Notas de versión |
| APIs | 8 | Técnico |
| Infraestructura | 7 | Técnico / interno |
| Dashboard PowerBI | 5 | Sí |
| Lista de precios | 1 | No (precios) |
| Nueva Categoria | 1 | No |
| Sugerencias sobre el sitio | 0 | — |
| **Total** | **≈ 660** | |

Lo que se vio en la muestra:
- **Un solo mensaje por tema** (temas = mensajes en todas las categorías): casi no hay respuestas, son artículos.
- Cada categoría tiene un tema «Acerca de la categoría…», que **no** es artículo.
- Casi sin etiquetas (solo algunos temas de Wintook).
- **Muchas imágenes** (de 2 a 84 por tema) y algún video de YouTube; el texto crudo las trae como
  `upload://…`, y el HTML ya armado (`cooked`) las trae con su dirección completa.
- Hay temas desde 2023 hasta este mes; varios se editan después (fecha de edición distinta).

---

## 3. Cómo se ve

```
 Centro de ayuda › Guías de Dali › Configuración › Foro          (pestaña nueva)
 ┌──────────────────────────────────────────────────────────────────────┐
 │ Dirección del foro   [ https://foro.kontrolya.com              ]     │
 │ Llave (opcional)     [ ••••••••  ] solo para categorías privadas     │
 │                                                                      │
 │ Categorías a traer                       → Categoría del portal      │
 │   [x] Soporte (339)                      [ (crear «Soporte»)  ▾]     │
 │   [x] Manuales (48)                      [ (crear «Manuales») ▾]     │
 │   [x] Wintook (82)                       [ (crear «Wintook»)  ▾]     │
 │   [ ] Lista de precios (1)                                           │
 │   …                                                                  │
 │                                                                      │
 │ Se publican como     (•) Publicados   ( ) Borradores                 │
 │ Autor de los nuevos  [ Ana López                ▾]                   │
 │ Mantener al día      [x] Revisar el foro cada noche                  │
 │                                                                      │
 │ [ Probar conexión ]   [ Traer ahora ]                                │
 │                                                                      │
 │ Última vez: hoy 03:00 · 12 nuevos · 4 actualizados · 1 archivado     │
 │             3 omitidos (editados aquí) · 0 con error   [ver detalle] │
 └──────────────────────────────────────────────────────────────────────┘
```

---

## 4. Cómo fluye

```
  [Traer ahora] o job nocturno
            │
            ▼
  Forum::Client (Discourse, solo lectura)
     categories.json ─► por cada categoría palomeada:
        /c/<slug>/<id>.json?page=N  (todas las páginas)
            │
            ▼  por tema (sin «Acerca de la categoría…»)
     ¿ya existe artículo con meta.forum_topic_id?
        ├─ no ───────────────────────────► CREAR
        └─ sí ─► ¿cambió en el foro? (fecha de edición / versión del mensaje)
                   ├─ no ────────────────► nada
                   └─ sí ─► ¿lo editaron aquí después de traerlo?
                              ├─ no ─────► ACTUALIZAR
                              └─ sí ─────► OMITIR y avisar (D4)
            │
            ▼  CREAR / ACTUALIZAR
     /t/<id>.json → HTML del primer mensaje
        ├─ imágenes  → se copian al sistema (D6) y se cambian las direcciones
        ├─ YouTube   → se deja la liga del video
        ├─ ligas a otros temas del foro → al artículo importado, si existe
        └─ HTML → markdown (reverse_markdown, ya está en el Gemfile)
            │
            ▼
     Article (portal «Guías de Dali», categoría mapeada, estado D5, autor D9)
       slug: foro-<topic_id>-<slug del foro>   ← nunca «kontrolya-…» (ver §8)
       meta: { forum: { url, topic_id, post_version, synced_at, local_edit } }
            │
            ▼
  Temas que ya no están en el foro (borrados u ocultos) → artículo ARCHIVADO (D8)
  Resumen guardado en el portal → «Última vez: … nuevos · actualizados · …»
```

---

## 5. Datos (borrador)

```
 portals.config['forum']                          (jsonb, sin migración)
   url              https://foro.kontrolya.com
   api_key          cifrada; opcional (D10)
   categories       [{ forum_id: 9, category_id: 12 }, …]   foro → categoría del portal
   status           'published' | 'draft'
   author_id        agente para los artículos nuevos
   nightly          true / false
   last_run         { at, created, updated, archived, skipped, failed, errors: [...] }

 articles.meta['forum']                           (ya existe la columna meta)
   topic_id, post_version, url, synced_at
   local_edit       true si alguien lo editó aquí después de traerlo (lo pone un callback del artículo)
```

Imágenes: ActiveStorage del portal/artículo (como las que se suben desde el editor).

---

## 6. Fases

| Fase | Qué | Dónde |
|---|---|---|
| F0 | Configuración guardada + pestaña «Foro» con «Probar conexión» | `Portal` (concern nuevo), `EditPortalForum.vue`, i18n |
| F1 | Cliente de Discourse de solo lectura (categorías, temas paginados, tema), con pausa por límite de peticiones | `Forum::Client` |
| F2 | Conversión: HTML → markdown, imágenes copiadas, ligas entre temas, sin «Acerca de…» | `Forum::ArticleContent` |
| F3 | Importador idempotente: crear / actualizar / omitir / archivar + resumen | `Forum::Importer` |
| F4 | «Traer ahora» (en segundo plano) + job nocturno + resumen y detalle en la pestaña | job + controlador |
| F5 | Pruebas con respuestas grabadas del foro (sin red) | specs |
| F6 | Primera importación real en dev, **con OK antes** (escribe en chatwoot_dev): primero 1 categoría chica | consola / botón |
| F7 | (D11) Dali busca en los artículos del foro cuando sus guías no alcanzan | `Assistant::Guides`, herramienta de Dali |

---

## 7. Decisiones (recomendación entre corchetes)

- **D1 · A qué portal. CONFIRMADO por el usuario: dentro de «Guías de Dali»** (`ayuda-dali`; en dev vive
  en la cuenta 2). Lo que eso implica (revisado en el código el 21/12/2026):
  - Las guías no corren riesgo: `Assistant::GuidePublisher` solo archiva artículos con slug `kontrolya-…`;
    los del foro van con slug `foro-…` y sin `guide_key`.
  - Dali **no** los lee por sí solo: `Assistant::Guides` solo toma artículos con `meta.guide_key` → ver D11.
  - El chat del portal **sí** los usa (busca en todos los artículos publicados del portal).
  - Las categorías del foro se crean aparte, **después** de las 10 de las guías (no chocan nombres:
    Primeros pasos, Conversaciones, Agenda, Ventas, Servicio y campo, Clientes, Campañas, Agentes IA,
    Informes, Ajustes y catálogos).
- **D2 (confirmada) · Qué categorías.** **[Soporte, Manuales, Wintook, General, Dashboard PowerBI]** como artículos;
  **[¿Qué hay de nuevo?, Novedades WhatsApp y Meta, Versiones]** en una categoría «Novedades»;
  **[fuera: Lista de precios, Infraestructura, APIs, Nueva Categoria, Sugerencias]**. Se palomean en
  la pantalla y se pueden cambiar después.
- **D3 (confirmada) · Una vez o siempre.** **[Siempre: revisión cada noche + botón «Traer ahora»]**. El foro es la
  fuente de lo importado.
- **D4 (confirmada) · Si alguien lo edita aquí.** **[No se sobrescribe; queda «omitido» en el resumen con liga al tema]**
  para que nadie pierda su corrección. Se puede forzar desde el detalle.
- **D5 (confirmada) · Publicado o borrador.** **[Publicados]**: ya son públicos en el foro, y revisar 660 borradores
  a mano no es realista. Se puede elegir «Borradores» por portal.
- **D6 (confirmada) · Imágenes.** **[Copiarlas al sistema]**. Si el foro cambia o se cae, los artículos no se rompen.
  Alternativa: dejarlas ligadas al foro (más rápido, pero depende del foro).
- **D7 (confirmada) · Respuestas del foro.** **[No se traen]**: casi no hay (un mensaje por tema).
- **D8 (confirmada) · Tema borrado u oculto en el foro.** **[Se archiva el artículo]**, no se borra.
- **D9 (confirmada) · Autor.** **[Un agente fijo elegido en la configuración]**. El nombre del autor del foro
  queda en `meta` como dato.
- **D10 (confirmada) · Conexión.** **[Dirección del foro en el portal; llave opcional solo para categorías privadas]**.
  No se reusa la integración Discourse por bandeja (esa es para que el bot busque en vivo y vive en
  otra cuenta/bandeja).
- **D11 (confirmada 21/12/2026: respaldo) · ¿Dali usa los artículos del foro?**
  Hoy Dali solo busca en sus guías (revisadas contra las pantallas). Opciones:
  - **[Sí, como respaldo]**: Dali busca primero en las guías; si ninguna sirve, busca en los artículos del
    foro y lo dice («según el foro, …»), con la liga al artículo. Va en una fase aparte (F7), después de
    que la importación funcione, porque toca a Dali (`Assistant::Guides` / `search_guides`).
  - No: los artículos del foro solo se leen en el portal y los usa el chat del portal.
  - Sí, igual que las guías: no se recomienda, porque hay contenido de 2023 con pantallas viejas que
    competiría con las guías revisadas.

---

## 8. Riesgos y cuidados

- **Slug**: todo artículo del foro lleva `foro-<id>-…`. Si llevara `kontrolya-…` (hay temas que empiezan con
  «Kontrolya…»), `rake assistant:guides:publish` lo archivaría por no ser guía.
- **«Guías de Dali» es el mismo portal para todas las cuentas**: lo importado lo ven todos los usuarios que
  entren al portal (como las guías). El foro ya es público, así que no se expone nada nuevo.
- **El chat del portal busca por palabras recorriendo todos los artículos** (`PortalCommunity::ArticleSearch`).
  Hoy son 79 guías; con ~600 artículos más, algunos de 20,000 caracteres, hay que medirlo en F6. Si se pone lento, se buscará
  primero con SQL y se calificará solo a los mejores.
- **Límite de peticiones de Discourse** sin llave (≈ 60 por minuto): la primera importación de ~660 temas
  más sus imágenes tarda; va en segundo plano y con pausas.
- **Espacio**: miles de imágenes (el manual de Meta trae 84). Hay que revisar el tope de almacenamiento
  de la cuenta antes de F6.
- Textos visibles sin «Chatwoot»; español de México con tú.
- Los temas que dependen de capturas viejas (2023) se traen tal cual: el contenido es responsabilidad del foro.

---

## 9. Bitácora

### F0 · Configuración y «Probar conexión» (21/12/2026) — hecha
- `PortalForum` (concern en `Portal`): `config['forum']` con url (solo https, sin diagonal final),
  api_username (por defecto «system»), api_key **cifrada** (MessageEncryptor con llave derivada de
  secret_key_base; nunca sale en el JSON, solo `api_key_set`), categories `[{forum_id, name, category_id}]`
  (sin repetir; `category_id` nil = crearla al traer), status, author_id, nightly. `last_run` no se toca al
  guardar. Valida: solo «Guías de Dali» (D1), https, dirección y autor cuando hay categorías, autor de la
  cuenta y categorías de este portal. `forum` se agregó a `Portal::CONFIG_JSON_KEYS`.
- `PortalForum::Client#categories`: lee `/categories.json?include_subcategories=true` (con `Api-Key` y
  `Api-Username` si hay llave), aplana subcategorías, errores en palabras claras (llave rechazada, no es
  Discourse, demasiadas peticiones, sin conexión). Probado contra foro.kontrolya.com: 13 categorías.
- `Api::V1::Accounts::PortalForumsController` (solo administradores): `GET/PATCH …/portals/:slug/forum` y
  `POST …/forum/test` (usa lo escrito en pantalla o lo guardado).
- Panel: pestaña «Foro» (solo en Guías de Dali) con dirección, usuario y llave (vacía = se queda la guardada;
  «Quitar la llave»), «Probar conexión», categorías palomeadas con su categoría destino o «Crear «X»»,
  publicados/borradores, autor, «Revisar el foro cada noche» y el texto de la última vez (lo llena F4).
- Pruebas: `spec/models/concerns/portal_forum_spec.rb` (7) y
  `spec/controllers/api/v1/accounts/portal_forums_controller_spec.rb` (5, foro simulado con WebMock).
  Con lo relacionado (comunidad, portales, chat, publicador de guías): 125 ejemplos, 0 fallas.
  Webpack de dev compila. Sin probar en navegador.

**Cómo probarlo a mano:** Centro de ayuda › Guías de Dali › Configuración › pestaña «Foro» › escribir
`https://foro.kontrolya.com` › «Probar conexión» › palomear categorías, elegir autor › Guardar.

### F1 · Lectura del foro (21/12/2026) — hecha
- `PortalForum::Client`:
  - `categories` ahora trae `about_topic_id` (de `topic_url`) para saltar el «Acerca de la categoría…».
  - `topics(categoría)` recorre `/c/<slug>/<id>.json?page=N&no_subcategories=true` hasta que no hay
    `more_topics_url` (tope 200 páginas); salta el «Acerca de…» y los temas de otras categorías.
  - `topic(id)` lee `/t/<id>.json`: título, slug, categoría, etiquetas (texto u objeto), y del primer mensaje
    su HTML (`cooked`), `version`, `updated_at` y autor.
  - Pausa de 1 s entre peticiones; con 429 respeta `Retry-After` (máx. 60 s, 3 veces).
  - **Solo un 404 (o el mensaje oculto/borrado) es `NotFound`** → F3 archiva (D8). Un 403 es `Error` y detiene
    todo: una llave revocada no debe archivar todos los artículos.
- Hallazgo: el listado de temas **no trae la fecha de edición**; para saber si cambió hay que abrir cada tema
  y comparar `post.version`. La revisión nocturna de ~660 temas tarda ≈ 11 min en segundo plano.
- Probado contra foro.kontrolya.com: APIs (8 temas, sin el «Acerca de…»), tema 830 (etiquetas y HTML), 404.
- Pruebas: `spec/services/portal_forum/client_spec.rb` (7, WebMock) + controlador actualizado: 12, 0 fallas.

### F2 · Contenido del artículo (21/12/2026) — hecha
- `PortalForum::ArticleContent`: HTML del mensaje (`cooked`) → markdown con `reverse_markdown` (GFM). Antes
  limpia lo de Discourse: imagen en «lightbox» → solo la ORIGINAL (sin nombre/tamaño); `//foro…` y `/uploads…`
  → https completo; fuera anclas de títulos, svg, emojis en imagen; menciones → texto; videos y tarjetas
  (onebox) → liga; `aside.quote` → cita; `details` → título en negritas + contenido; saltos de línea dentro
  del texto → espacio (si no, «y[liga]»).
- Ligas entre temas: `link_for.(id, slug)` las cambia al artículo importado. Las del **dominio anterior del
  foro** (en el manual de Meta hay ligas a foro.crmzeus-app.com) se reconocen solo si el slug es el mismo
  del tema; un foro ajeno con el mismo número no se confunde.
- `PortalForum::ImageCopier` (D6): baja solo del mismo foro y de `/uploads/` (sigue ≤ 2 redirecciones
  https), ≤ 10 MB, solo `image/*`; guarda un blob y regresa `rails_blob_url` (con FRONTEND_URL). Recuerda
  `{ url del foro => copia }` para guardarlo en el artículo y no volver a bajar al sincronizar; lo que falla
  queda con la dirección del foro y se anota (`failed`).
- Probado con temas reales sin copiar imágenes: 830 (6 pasos, 2 imágenes) y 205 (manual de Meta: 79
  imágenes, 2 tablas, ligas a otros temas y del dominio anterior, video de YouTube).
- Pruebas: `article_content_spec.rb` (6) e `image_copier_spec.rb` (5); con lo del foro: 30, 0 fallas.

### F3 · Importador (21/12/2026) — hecha
- **Hallazgo y arreglo:** en «Guías de Dali» TODO artículo nuevo recibía slug `kontrolya-…` y `guide_key`
  (`DaliGuideArticle#assign_dali_guide_key`): los del foro se habrían vuelto guías y el publicador los habría
  archivado. Ahora `dali_guide?` excluye los artículos del foro (`meta.forum.topic_id`); el tope de 60,000
  caracteres sigue siendo para todo el portal (el manual de Meta mide ~26,000 y el general es 20,000).
- `ArticleForumSource` (en `Article`): `forum_article?`, `forum_source`; si alguien cambia aquí título,
  contenido o categoría fuera del importador, marca `local_edit` (D4). `Article.importing_from_forum { }`
  marca lo que hace el importador.
- `PortalForum::Importer#call`: lee primero TODAS las categorías y sus temas (para ligar entre temas, también
  a los que se crean en la misma vuelta) y luego por tema: crear / sin cambios (misma `post_version` y
  categoría: no baja nada) / actualizar (respeta el estado) / omitir si `local_edit` (salvo `force_topic_ids`)
  / archivar si 404 u oculto. Al final archiva los artículos de las categorías leídas COMPLETAS cuyo tema ya no
  salió (D8); si el foro falla a media categoría, esa no archiva nada. Un archivado por el importador vuelve
  al estado de la configuración si el tema reaparece.
- Artículo: slug `foro-<id>-<slug>` (≤ 90), descripción = primeras 180 letras sin formato, autor y estado de
  la configuración, `meta.forum` = topic_id, forum_category_id, slug, url, post_version, synced_at, author,
  tags, images, local_edit, archived_by_import.
- «Crear «X»» → categoría `foro-<slug del foro>` en el idioma del portal, al final; su id se guarda en la
  configuración para la siguiente vez.
- Resumen en `config['forum']['last_run']` (con `update_columns`, sin pasar por validaciones): conteos,
  imágenes que no se copiaron, hasta 20 errores y 200 detalles por tema.
- Pruebas: `importer_spec.rb` (10, foro y copiador falsos). Foro + Dali + publicador + artículos: 294, 1 falla
  que NO es de esta rama (`article_spec.rb:35` espera tope 40,000 y `ApplicationRecord` dice 20,000).
- Todavía no corre contra el foro real ni escribe en dev: eso es F4 (botón/job) y F6 (con OK).

### F4 · «Traer ahora», revisión nocturna y resumen (21/12/2026) — hecha
- `PortalForum::ImportJob` (cola `low`): una sola importación a la vez por portal (candado Redis
  `portal_forum:import:<id>`, 3 h, se suelta al terminar o fallar). Si el foro no responde o falta configuración,
  el resumen queda con `stopped: true` y el error (`Importer.record_failure`).
- `PortalForum::NightlyJob` (`config/schedule.yml`, 9:10 UTC = 3:10 a. m. de Ciudad de México): encola los portales
  con «Revisar el foro cada noche» (D3).
- API: `POST …/portals/:portal_id/forum/run` (`force_topic_ids` opcional): 202 y `running: true`; 409 si ya corre;
  422 si falta guardar. `GET …/forum` trae `running`. Mensajes en `config/locales/portal_forum.{es,en}.yml`.
- Pestaña Foro: botón «Traer ahora» (con lo GUARDADO; se habilita cuando hay categorías guardadas), «Trayendo el
  foro…» y consulta del estado cada 5 s mientras corre (sin tocar lo que se esté editando); resumen con fecha local,
  errores, imágenes que no se copiaron y «Temas que piden atención» (omitidos, con error, archivados; ≤ 50) con liga
  al tema en el foro, «Traer de todos modos» por tema y «Traer todos los omitidos».
- Pruebas: `import_job_spec.rb` (2), `nightly_job_spec.rb` (1), controlador +2. Foro + Dali + artículos: 279 + 3,
  0 fallas. Webpack compila. Sin navegador.

### F6 · Primera importación real, solo «APIs» (21/12/2026) — hecha (con OK del usuario)
- Dev, cuenta 2, portal «Guías de Dali» (#422): foro https://foro.kontrolya.com sin llave, autor Admin (#1, el
  mismo de las 79 guías), Publicados, sin revisión nocturna, solo «APIs» (foro #7) → categoría nueva «APIs» (#348).
- Resultado: 8 creados en 15 s, 0 errores, 7 imágenes copiadas (0 fallidas), ninguna imagen ni liga quedó al
  foro, ninguno con guide_key (las 79 guías siguen igual). La página pública
  (`/hc/ayuda-dali/articles/foro-663-apis-para-wintook`) y la imagen copiada responden 200. Segunda vuelta: 8 sin
  cambios.
- **Arreglo encontrado al revisar:** los saltos forzados del foro (`<br>`) se perdían: el convertidor los deja
  como «dos espacios + fin de renglón» y la limpieza quitaba esos espacios, y el Centro de ayuda muestra el salto
  simple como espacio (párrafos pegados, p. ej. la introducción del API de contactos). Ahora quedan como «\», y
  el renglón siguiente ya no empieza con espacio. Se re-trajeron los 8 forzados: 28 saltos en el de contactos,
  41 tablas y 8 bloques de código intactos, imágenes reusadas (sin duplicar).
- Falta: traer las demás categorías (≈ 650 temas, con OK) y revisar unos cuantos en pantalla.
