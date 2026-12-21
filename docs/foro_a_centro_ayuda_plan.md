# Bajar los artículos del foro (foro.kontrolya.com) al Centro de ayuda — plan v1.0

Rama: `feat/foro_a_centro_ayuda` (desde develop 0574b7546). Fecha: 21/12/2026.
Estado: **solo plan, esperando OK de las decisiones D1–D10**. No hay código todavía.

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
 Centro de ayuda › <portal> › Configuración › Foro              (pestaña nueva)
 ┌──────────────────────────────────────────────────────────────────────┐
 │ Dirección del foro   [ https://foro.kontrolya.com              ]     │
 │ Llave (opcional)     [ ••••••••  ] solo para categorías privadas     │
 │                                                                      │
 │ Categorías a traer                       → Categoría del portal      │
 │   [x] Soporte (339)                      [ Soporte            ▾]     │
 │   [x] Manuales (48)                      [ Manuales           ▾]     │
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
     Article (portal, categoría mapeada, estado D5, autor D9)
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

---

## 7. Decisiones (recomendación entre corchetes)

- **D1 · A qué portal.** Se elige en la configuración; cada portal puede tener su foro.
  Para empezar: **[un portal propio de Kontrolya, no «Guías de Dali»]**. Dali tiene sus guías
  con formato propio (`guide_key`) y mezclarlas confundiría a Dali. En dev ya existe «KB Soporte»
  (`2hq-portal`, vacío) en la cuenta 2.
- **D2 · Qué categorías.** **[Soporte, Manuales, Wintook, General, Dashboard PowerBI]** como artículos;
  **[¿Qué hay de nuevo?, Novedades WhatsApp y Meta, Versiones]** en una categoría «Novedades»;
  **[fuera: Lista de precios, Infraestructura, APIs, Nueva Categoria, Sugerencias]**. Se palomean en
  la pantalla y se pueden cambiar después.
- **D3 · Una vez o siempre.** **[Siempre: revisión cada noche + botón «Traer ahora»]**. El foro es la
  fuente de lo importado.
- **D4 · Si alguien lo edita aquí.** **[No se sobrescribe; queda «omitido» en el resumen con liga al tema]**
  para que nadie pierda su corrección. Se puede forzar desde el detalle.
- **D5 · Publicado o borrador.** **[Publicados]**: ya son públicos en el foro, y revisar 660 borradores
  a mano no es realista. Se puede elegir «Borradores» por portal.
- **D6 · Imágenes.** **[Copiarlas al sistema]**. Si el foro cambia o se cae, los artículos no se rompen.
  Alternativa: dejarlas ligadas al foro (más rápido, pero depende del foro).
- **D7 · Respuestas del foro.** **[No se traen]**: casi no hay (un mensaje por tema).
- **D8 · Tema borrado u oculto en el foro.** **[Se archiva el artículo]**, no se borra.
- **D9 · Autor.** **[Un agente fijo elegido en la configuración]**. El nombre del autor del foro
  queda en `meta` como dato.
- **D10 · Conexión.** **[Dirección del foro en el portal; llave opcional solo para categorías privadas]**.
  No se reusa la integración Discourse por bandeja (esa es para que el bot busque en vivo y vive en
  otra cuenta/bandeja).

---

## 8. Riesgos y cuidados

- **El chat del portal busca por palabras recorriendo todos los artículos** (`PortalCommunity::ArticleSearch`).
  Con ~600 artículos, algunos de 20,000 caracteres, hay que medirlo en F6. Si se pone lento, se buscará
  primero con SQL y se calificará solo a los mejores.
- **Límite de peticiones de Discourse** sin llave (≈ 60 por minuto): la primera importación de ~660 temas
  más sus imágenes tarda; va en segundo plano y con pausas.
- **Espacio**: miles de imágenes (el manual de Meta trae 84). Hay que revisar el tope de almacenamiento
  de la cuenta antes de F6.
- Textos visibles sin «Chatwoot»; español de México con tú.
- Los temas que dependen de capturas viejas (2023) se traen tal cual: el contenido es responsabilidad del foro.

---

## 9. Bitácora

_(se llena al cerrar cada fase: qué se hizo, cómo funciona, pruebas y cómo pedírselo al Asistente)_
