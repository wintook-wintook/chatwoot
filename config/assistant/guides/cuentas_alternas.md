---
key: cuentas_alternas
title: Cuentas alternas (practicar, probar roles y hacer demos)
areas: []
keywords: [cuenta alterna, cuentas alternas, alterna, cuenta de practica, cuenta de prueba, practicar, practica, probar, probar roles, probar un rol, ver como vendedor, ver lo que ve, entrar como, con que rol, cambiar rol, demo, demos, demostracion, cuenta demo, distribuidor demo, nueva cuenta, crear cuenta, otra cuenta, segunda cuenta, selector de empresa, cambiar de cuenta, cambiar cuenta, franja amarilla, volver a la principal, cuenta principal, 50 contactos, llegue a 50 contactos, tope de contactos, borrar cuenta alterna, se borrara, sin uso, quien puede entrar, usuarios permitidos, no veo la cuenta, no estas en la lista, confirma tu correo]
pages: [account_settings, users, roles, inboxes, openai_integration, academy]
sources:
  - app/services/alternates.rb
  - app/services/alternates/*.rb
  - app/jobs/alternates/sweep_job.rb
  - app/controllers/api/v1/accounts/alternate_accounts_controller.rb
  - app/controllers/api/v1/accounts/alternate_entries_controller.rb
  - app/javascript/dashboard/components/layout/sidebarComponents/AccountSelector.vue
  - app/javascript/dashboard/components/alternates/*.vue
reviewed: 2026-12-18
---
## Para qué sirve
Una cuenta alterna es una copia de práctica que depende de tu cuenta principal. Sirve para:
- **practicar** sin tocar tus clientes, conversaciones ni configuración reales;
- **probar cómo ve cada rol** (Vendedor, Técnico, Supervisor, Distribuidor…) entrando con ese rol;
- **hacer demos**, por ejemplo un distribuidor que enseña Kontrolya a sus clientes.

Al entrar a la alterna dejas de estar en la principal y sigues usando tu misma licencia. La principal sigue igual.

## Dónde está
- En el selector de empresa (arriba, donde cambias de cuenta). Las alternas salen debajo de su cuenta principal con la marca «Alterna».
- Cada usuario ve solo las alternas a las que puede entrar. Si eres Administrador, también ves las demás con «No estás en la lista».
- Dentro de una alterna, arriba sale una franja amarilla: «Cuenta alterna de {principal} · Entraste como {rol} · Cambiar rol · Volver a {principal}».

## Crear una cuenta alterna
Solo el **Administrador** de la cuenta principal.
1. Abre el selector de empresa y pulsa «+ Cuenta alterna» (abajo).
2. Ponle nombre (por ejemplo «Demo taller» o «Práctica ventas»).
3. En «Quién puede entrar», marca a los usuarios de tu cuenta que podrán usarla. Tú siempre quedas.
4. Pulsa «Crear cuenta alterna».

Nace con los mismos roles y los mismos módulos prendidos que tu principal, pero vacía: sin contactos, conversaciones ni bandejas.

No hay límite de cuántas alternas puedes tener.

Si tu correo todavía no está confirmado, el botón sale apagado con «Confirma tu correo para crear cuentas alternas».

## Entrar y escoger el rol
- Escoge la alterna en el selector.
- Si eres Administrador de la principal, entras directo como Administrador. Los demás ven «¿Con qué rol quieres entrar?» y escogen uno (no pueden escoger Administrador).
- Para probar otro rol, pulsa «Cambiar rol» en la franja de arriba, también si eres Administrador.
- «Volver a {principal}» te regresa a tu cuenta principal.
- A una alterna solo se entra desde el selector. Si abres una liga directa o la abres en otra pestaña, te regresa a la principal. Al iniciar sesión siempre entras a la principal.

## Quién puede entrar
- Solo usuarios de la cuenta principal. En una alterna nadie invita a gente de fuera, ni su Administrador.
- La lista la cambia el Administrador de la principal: selector › «Administrar» junto a la alterna › «Quién puede entrar» › «Guardar».
- Si alguien sale de la cuenta principal, sale también de sus alternas.

## Topes de una cuenta alterna
| Qué | Tope |
|---|---|
| Contactos | 50, contando los que capturas, importas o llegan por formularios. Si escribe alguien nuevo por WhatsApp, correo o la página, el mensaje no se pierde y su contacto sí entra |
| Bandejas | 2 (el chat interno no cuenta) |
| Envíos de campaña | 20 al día en toda la cuenta; los demás salen al día siguiente |
| Almacenamiento | 200 MB |
| Conversaciones | Se resuelven solas a los 30 días sin actividad |
| IA | Usa la de la principal (su clave de OpenAI o su IA de cortesía, con los días que le queden), con 100 usos de agentes y 50 preguntas a Dali al día |

Al llegar a 50 contactos, la franja lo avisa: «Llegaste a 50 contactos, el tope de una cuenta alterna». Para agregar otro, borra alguno.

## Lo que se ve distinto
- Las páginas públicas (reservas, portal del cliente, encuestas) llevan arriba la marca «DEMO».
- Los correos que salen dicen al pie «Enviado desde una cuenta de prueba».
- En Google Calendar y Drive sale el aviso: lo que conectes es tu Google real y crea eventos o archivos reales.
- Los informes de la principal no cuentan lo de las alternas: cada una tiene los suyos.
- Los Agentes a medida (los del motor anterior) solo funcionan si la alterna conecta su propia clave de OpenAI.

## Cuentas sin uso
- Si nadie entra a una alterna en 30 días, les llega un correo a los Administradores de la principal (y a quien la creó): se borrará en 15 días.
- Basta con que alguien entre una vez para conservarla; vuelve a contar desde ahí.
- A los 45 días sin uso se borra con todo lo que tiene.

## Borrar una cuenta alterna
Solo el Administrador de la principal.
1. En el selector, pulsa «Administrar» junto a la alterna.
2. En «Borrar», escribe el nombre de la alterna y pulsa «Borrar».

Se borra con todo lo que tiene. No se puede deshacer.

## Preguntas frecuentes
- **¿Gasto otra licencia?** No. Es tu mismo usuario; mientras estás en la alterna no estás en la principal.
- **¿Puedo practicar sin que se mezcle con mis clientes?** Sí: lo que hagas en la alterna no aparece en la principal.
- **No veo «+ Cuenta alterna».** Solo lo ve el Administrador de la cuenta principal, y no se puede crear una alterna dentro de otra.
- **No me deja entrar a una alterna («No estás en la lista»).** Pídele al Administrador que te agregue en «Quién puede entrar».
- **Abrí la liga de la alterna y me regresó a la principal.** Es a propósito: entra desde el selector de empresa.
- **¿Puedo convertir la alterna en una cuenta normal?** Todavía no.
