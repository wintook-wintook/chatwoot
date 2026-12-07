---
key: constructor_crm
title: Construye tu Kontrolya con Dali (Constructor de CRM)
areas: [settings]
keywords: [construye tu kontrolya, constructor, constructor de crm, armar mi cuenta, armar mi crm, configurar mi cuenta, a la medida, personalizar, mi giro, para mi giro, que me recomiendas, remodelar, cambiar mi cuenta, deshacer construccion, plano, empezar, primeros pasos, modulos para mi empresa, procesos, etapas, motivos de cierre]
pages: [crm_builder, business_modules]
sources: [app/javascript/dashboard/views/crmBuilder/*.vue, app/controllers/api/v1/accounts/crm_builder_controller.rb, app/services/crm_builder/*.rb, config/kontrolya/builder_pieces.yml, app/javascript/dashboard/i18n/locale/es/crmBuilder.json]
reviewed: 2026-12-06
---
## Para qué sirve
Para que tu Kontrolya quede a la medida de tu empresa platicando: le cuentas a Dali a qué te dedicas y cómo trabajas, te propone cómo quedaría tu CRM (tus procesos con sus etapas, motivos de cierre, módulos, agentes de IA y horario) y tú lo construyes con un botón. Si después cambia algo en tu empresa, regresas y lo remodelas.

## Dónde está
Inicio › «Construye tu Kontrolya con Dali» ([[crm_builder]]), debajo de Mi capacitación; también desde la tarjeta «Arma tu Kontrolya platicando con Dali» de la pestaña Bienvenida. Solo el Administrador. Necesita OpenAI conectado (Ajustes › Tu empresa › Asistente).

## Cómo se hace
1. A la izquierda platicas con Dali: te pregunta una cosa a la vez (a qué te dedicas, cómo te llegan los clientes, cómo vendes, por qué se te caen ventas, si recibes equipos o vendes piezas únicas, tu horario…).
2. Con pocas respuestas te propone el plan y a la derecha, en «Así va quedando tu Kontrolya», lo ves por secciones. Lo marcado «Nuevo» se crea al construir; lo que ya tienes dice «Ya lo tienes» y no se toca.
3. Corrige platicando («la cotización la hace mi socio», «no tenemos taller») o a mano: «Quitar» en cada cosa, y los módulos se prenden o apagan con un clic.
4. Abajo, «Al construir» dice exactamente qué se va a hacer. Presiona «Construir» y confirma.
5. ¿No te gustó? «Deshacer la última construcción»: se quita lo que se creó; lo que ya se usó no se borra (un proceso con casos se retira, un motivo usado se desactiva) y los agentes se archivan.
6. «Empezar otra plática» borra la plática y el plano regresa a lo que tiene tu cuenta (no borra nada de la cuenta).

## Qué arma
- Procesos (tipos de caso) con sus etapas; las de ganado, perdido, cerrado y en espera van solas.
- Motivos por los que se gana o se pierde, y resultados de una tarea.
- Módulos: Taller, Venta en ruta y reparto, Despacho contable, Venta de unidades. Dali solo prende; apagar uno lo haces tú en la pantalla.
- Tipos de unidad (autos, lotes, propiedades, maquinaria) y tipos de equipo del taller.
- Agentes de IA de Atención a prospectos y Atención a clientes: se crean **apagados y sin bandeja**; después eliges su WhatsApp y los prendes en Agentes IA.
- Horario de atención, solo en las bandejas que aún no tienen.

## Lo que no hace
- No da de alta usuarios, vendedores ni bandejas (eso es en Ajustes › Agentes y Bandejas).
- Lo que pides y Kontrolya todavía no tiene (por ejemplo, facturación) queda anotado en «Lo que pediste y todavía no tenemos»: así sabemos qué construir.
