---
key: conectar_correo
title: Conecta tu correo
areas: [settings]
keywords: [conectar correo, conectar mi correo, configurar correo, agregar correo, canal de correo, cuenta de correo, outlook, hotmail, office 365, microsoft 365, yahoo, icloud, correo de mi dominio, correo de la empresa, servidor de correo, imap, smtp, puerto, ssl, starttls, contraseña de aplicacion, no lee mi buzon, no llegan los correos, no salen los correos, recibe pero no envia, usuario o contraseña rechazados, reenvio de correo]
pages: [inboxes]
sources:
  - app/javascript/dashboard/routes/dashboard/settings/inbox/channels/Email.vue
  - app/javascript/dashboard/routes/dashboard/settings/inbox/SmtpSettings.vue
  - app/javascript/dashboard/routes/dashboard/settings/inbox/ImapSettings.vue
  - config/support/email_providers.yml
reviewed: 2026-12-30
---
## Para qué sirve
Conectar un correo hace que lo que te escriben ahí llegue a tus conversaciones y que contestes desde el mismo correo. Lo hace un Administrador.

## Dónde está
Ajustes › Bandejas de Entrada ([[inboxes]]) › «Añadir Bandeja de Entrada» › Email.

## Cómo se hace
### Gmail o Google Workspace
1. Si ves el botón de Google, úsalo: entra con ese correo y acepta los permisos. No hay que escribir servidores ni contraseñas.
2. Si no lo ves, o Google marca «Acceso bloqueado», conéctalo con una contraseña de aplicación. Primero activa la verificación en dos pasos de tu cuenta de Google y luego créala ahí mismo.
3. Elige «Otros proveedores» y llena los datos. Para recibir (IMAP): imap.gmail.com, puerto 993, con SSL. Para enviar (SMTP): smtp.gmail.com, puerto 587, STARTTLS.
4. El usuario es tu correo completo. La contraseña es la de aplicación, no la de siempre.

### Outlook, Hotmail o Microsoft 365
Se conecta solo con el botón de Microsoft: Microsoft ya no acepta contraseñas para leer el buzón, tampoco las de aplicación. Si no ves el botón, pide a soporte que lo active. Mientras tanto, crea la bandeja y reenvía tu correo a la dirección que te da.

### Yahoo o iCloud
1. En la seguridad de tu cuenta genera una contraseña de aplicación.
2. Elige «Otros proveedores». Yahoo: imap.mail.yahoo.com (993, SSL) y smtp.mail.yahoo.com (465, SSL/TLS). iCloud: imap.mail.me.com (993, SSL) y smtp.mail.me.com (587, STARTTLS).

### El correo de tu dominio
Si tu dominio usa Google o Microsoft, sigue los pasos de arriba. Si no, pide a quien te da el correo el servidor y el puerto de entrada (IMAP) y de salida (SMTP). Lo más común es IMAP 993 con SSL, y SMTP 465 con SSL/TLS o 587 con STARTTLS.

### Comprueba que funciona
Pídele a Dali que pruebe el canal: te manda un correo, lo contestas y te dice si entra y si sale.

## Si algo falla
- **Recibe, pero no envía:** falta el SMTP de la bandeja o está mal.
- **Usuario o contraseña rechazados:** en Gmail, Yahoo e iCloud va la contraseña de aplicación. Si cambiaste la de tu cuenta, crea otra.
- **La seguridad no va con el puerto:** STARTTLS con el 587, o SSL/TLS con el 465.
- **El servidor rechaza el remitente:** el usuario del SMTP debe ser el mismo correo de la bandeja.
- Nunca escribas tu contraseña en el chat de soporte: solo va en la pantalla de la bandeja.
