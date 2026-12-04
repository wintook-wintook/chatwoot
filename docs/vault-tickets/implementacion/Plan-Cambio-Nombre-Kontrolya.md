# Plan — Cambiar «Chatwoot» por «Kontrolya»

> 2026-12-03 · pedido del usuario. Análisis previo: dónde aparece la palabra (lo visible y lo interno).
> Regla: **se cambia todo lo que ve el usuario o el cliente; lo interno del código se queda**, salvo comentarios.

## Estado

| Fase | Qué | Riesgo | Estado |
|---|---|---|---|
| 0 | Nombre de la pestaña del navegador (`INSTALLATION_NAME`) en el servidor de Mariana | Ninguno | ✅ Hecho 2026-12-03 |
| 1 | Marca visible: configuración, correos, logos y textos sueltos | Bajo | Pendiente |
| 2 | Script del chat para sitios web (widget) con nombre Kontrolya | Medio | Pendiente |
| 3 | Limpieza de comentarios en español | Ninguno | Opcional |
| — | Internos (clases, paquetes, variables, base de datos) | Alto | **No se hace** |

## Fase 1 — Marca visible (sin riesgo)

### 1.1 Configuración de marca (por servidor, sin tocar código)
Se cambia en **Súper administrador › Settings** de cada servidor (o con el comando de abajo). Cada servidor tiene
sus propios valores: el de Mariana, el dev de Mario y producción.

| Valor | Hoy | Nuevo | Dónde se ve |
|---|---|---|---|
| `INSTALLATION_NAME` | Chatwoot | Kontrolya | Pestaña del navegador, «Bienvenido a …», entrar y registrarse |
| `BRAND_NAME` | Chatwoot | Kontrolya | Pie de los correos, «Desarrollado por …» del widget |
| `BRAND_URL` | https://www.chatwoot.com | https://kontrolya.com (confirmar) | Liga del logo |
| `WIDGET_BRAND_URL` | https://www.chatwoot.com | https://kontrolya.com (confirmar) | Liga «Desarrollado por» del widget |
| `TERMS_URL` | chatwoot.com/terms-of-service | URL de términos de Kontrolya (falta) | Registro |
| `PRIVACY_URL` | chatwoot.com/privacy-policy | URL de aviso de privacidad de Kontrolya (falta) | Registro |

Comando (en el servidor, desde la carpeta de la app):
```ruby
bundle exec rails runner '
{ "INSTALLATION_NAME" => "Kontrolya", "BRAND_NAME" => "Kontrolya",
  "BRAND_URL" => "https://kontrolya.com", "WIDGET_BRAND_URL" => "https://kontrolya.com" }.each do |name, value|
  c = InstallationConfig.find_by(name: name); c.value = value; c.save!
end
GlobalConfig.clear_cache'
```

### 1.2 Valores de fábrica (código)
`config/installation_config.yml`: los mismos valores de 1.1, para que una instalación nueva ya nazca como
Kontrolya.

### 1.3 Remitente de los correos (por servidor)
`.env` de cada servidor: `MAILER_SENDER_EMAIL=Kontrolya <notificaciones@dominio>` (hoy `Chatwoot <accounts@…>`).
Reiniciar web y Sidekiq. El correo debe ser de un dominio con SPF/DKIM configurado (revisar con Mario).

### 1.4 Logos
- Hoy `LOGO`, `LOGO_DARK` y `LOGO_THUMBNAIL` apuntan a `public/brand-assets/logo*.svg`, que son el logo de
  Chatwoot (pantalla de entrar, widget, Súper administrador, correos).
- Falta: el logo de Kontrolya en **SVG**, en versión clara y oscura, más el ícono cuadrado (thumbnail). Hoy solo
  existe `brand-assets/kontrolya/logo.png`.
- Con esos archivos: ponerlos en `public/brand-assets/kontrolya/` y apuntar `LOGO`, `LOGO_DARK` y
  `LOGO_THUMBNAIL` a ellos (configuración por servidor + valores de fábrica).
- El ícono de la pestaña (favicon) ya es la burbuja naranja: no cambia.

### 1.5 Textos escritos con «Chatwoot» (código)
| Dónde | Texto | Cambio |
|---|---|---|
| `i18n/locale/{es,en}/generalSettings.json` › `UPDATE_CHATWOOT` | «Una actualización … para Chatwoot está disponible» | Que use el nombre de la instalación, o quitar el aviso (las versiones de Chatwoot ya no aplican) |
| `i18n/locale/{es,en}/signup.json` › `TERMS_ACCEPT` | Ligas a chatwoot.com | Usar `TERMS_URL` / `PRIVACY_URL` |
| `i18n/locale/{es,en}/helpCenter.json` (2) | Ejemplo `app.chatwoot.com/hc/…` | Ejemplo con el dominio de Kontrolya |
| `i18n/locale/{es,en}/agentBots.json` › `SIDEBAR_TXT` | Menciona Chatwoot | Kontrolya |
| `public/help/cobranza/index.html` (4) | «conecta Chatwoot», «Núcleo en Chatwoot»… | Kontrolya |
| `app/views/super_admin/settings/show.html.erb` | Aviso en inglés con `sales@chatwoot.com` | Quitar el aviso (es del plan de pago de Chatwoot) |

### 1.6 Cómo se revisa
Entrar y registrarse, la pestaña del navegador, un correo de notificación (remitente, pie y logo), el widget en un
sitio de prueba («Desarrollado por Kontrolya»), Ajustes › Tu empresa › General (sin aviso de Chatwoot) y el Súper
administrador.

## Fase 2 — El script del chat para sitios web (riesgo medio)
- El código que el cliente pega en su sitio (Bandejas › Configuración) dice `window.chatwootSettings` y
  `window.chatwootSDK.run(...)`.
- **No se renombra**: rompería el chat en los sitios donde ya está instalado.
- Se agrega el nombre nuevo **además** del viejo: `window.kontrolyaSettings` y `window.kontrolyaSDK` (el SDK expone
  los dos). El código que se muestra en Bandejas pasa a los nombres nuevos; los sitios viejos siguen funcionando.
- Pruebas: un sitio con el script viejo y otro con el nuevo, los dos abren el chat.

## Fase 3 — Comentarios (opcional)
Comentarios en español que dicen «tabla nativa de Chatwoot» y parecidos: cambiar a «tabla de la plataforma». No
cambia nada para el usuario.

## Lo que NO se cambia (internos)
| Qué | Ejemplos | Por qué no |
|---|---|---|
| Clases de Ruby | `ChatwootApp`, `ChatwootHub`, `ChatwootExceptionTracker`, `ChatwootMarkdownRenderer` | Nadie las ve; renombrar ~150 archivos arriesga errores y complica traer mejoras de Chatwoot |
| Variables de JS | `window.chatwootConfig`, `chatwootWebChannel` | Igual; además las usa el widget |
| Paquetes npm | `@chatwoot/utils`, `@chatwoot/ninja-keys`, `@chatwoot/prosemirror-schema` | Son de terceros publicados con ese nombre |
| Variables de entorno | `CHATWOOT_HUB_URL`, `CHATWOOT_INBOX_TOKEN`… | Habría que cambiar el `.env` de cada servidor a la vez |
| Base de datos | `chatwoot_production`, usuario `chatwoot_prod` | Cambiarlo es una migración del servidor, sin beneficio |
| Conexión con Chatwoot (Hub) | `CHATWOOT_HUB_URL` | Ya está desviada a google.com: no manda nada a Chatwoot |

## Quién hace qué
- **Claude (código, rama del día):** 1.2, 1.5, Fase 2 y Fase 3; fichas de Dali si cambia algo visible.
- **Mario (servidores):** 1.1 y 1.3 en el dev y en producción; reiniciar web y Sidekiq.
- **Usuario / diseño:** los logos (1.4) y las URL de Kontrolya (sitio, términos y aviso de privacidad).

## Pendientes para empezar
1. Confirmar el sitio de Kontrolya para `BRAND_URL` y `WIDGET_BRAND_URL`.
2. Las URL de términos y de aviso de privacidad (si todavía no existen, se quitan las ligas del registro).
3. El logo en SVG (claro y oscuro) y el ícono cuadrado.
4. El correo remitente para los avisos.
