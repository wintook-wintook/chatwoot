---
key: firmas_correo
title: Firmas de correo
areas: [campaigns]
keywords: [firma, firmas, firma de correo, firma con imagen, firma con logo, logo en el correo, banner, pie de correo, foto en la firma, whatsapp en la firma, redes sociales, sin firma, firma principal, catalogo de firmas, cambiar la firma]
pages: [email_signatures]
sources:
  - app/javascript/dashboard/views/emailSignatures/*.vue
  - app/javascript/dashboard/views/campaigns2/SignaturePicker.vue
  - app/controllers/api/v1/accounts/email_signatures_controller.rb
  - app/models/email_signature.rb
  - app/services/email_signatures/*.rb
reviewed: 2026-12-14
---
# Firmas de correo

Las firmas de tu empresa, con imagen y texto, en Catálogos › Firmas de correo. Se arman una vez y en cada campaña por correo escoges cuál va.

## Armar una firma
1. Catálogos › Firmas de correo › «Nueva firma».
2. «Nombre de la firma»: solo lo ven ustedes (Ventas – Ana, Cobranza).
3. «Diseño»: «Imagen a la izquierda», «Imagen arriba», «Solo texto» o «Toda en una imagen» (para una firma que ya te diseñaron).
4. «Logo o foto»: sube una imagen o deja marcado «Usar el logo de la empresa». JPG, PNG o GIF de hasta 2 MB. Puede abrir una liga al hacer clic.
5. Los datos: nombre, puesto, empresa, teléfono, WhatsApp, correo, página y dirección; lo vacío no sale. Teléfono, WhatsApp, correo y página se pueden tocar. También el color y las redes sociales.
6. Opcional: «Banner» (una imagen ancha abajo, por ejemplo una promoción) y «Texto final» (aviso de privacidad).
7. A la derecha, «Así queda» la enseña como llegará. «Guardar».

## Usarla en una campaña
- En la campaña por correo, pestaña «Mensajes», debajo del correo: «Firma:». Escoge una o «Sin firma». «Así le llega» ya la enseña. Es la misma para todos los correos de la campaña.
- La primera firma queda como «Principal»; las campañas nuevas empiezan con ella. Para cambiarla, «Hacer principal».
- Si cambias una firma, los correos que falten por salir ya llevan la nueva; los que ya salieron no cambian.
- Las respuestas de la IA en esa campaña llevan la misma firma, sin el banner.
- Una campaña de antes sigue con su firma de texto hasta que escojas una de aquí.

## Editar, duplicar y borrar
- Cada firma dice qué campañas la usan. «Duplicar» hace una copia con sus imágenes.
- Al borrar una que está en uso, te pregunta con cuál se quedan sus campañas («Sin firma» u otra).

## Quién puede
- Las ve quien entra a Campañas; las cambia quien puede cambiar campañas.

## Preguntas frecuentes
- ¿Sale también en WhatsApp? No, solo en correo.
- ¿La firma va en los correos que escribo yo en una conversación? No; es para las campañas.
- Dali · Constructor también puede dejar lista una firma con los datos que le des; la imagen la subes tú.
