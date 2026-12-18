---
key: constructor_crm
title: Construye tu Kontrolya con Dali (Constructor de CRM)
areas: [settings]
keywords: [tableros, tablero de control, armar tablero, tono de la empresa, de tu o de usted, construye tu kontrolya, constructor, constructor de crm, armar mi cuenta, armar mi crm, configurar mi cuenta, a la medida, personalizar, mi giro, para mi giro, que me recomiendas, remodelar, cambiar mi cuenta, deshacer construccion, plano, empezar, primeros pasos, modulos para mi empresa, ampliar mi kontrolya, remodelar mi kontrolya, dali constructor, ejemplo, datos de ejemplo, cliente de ejemplo, preguntas frecuentes, productos y servicios, etiquetas, contratos, obligaciones, equipos, campañas en borrador, datos del contacto]
pages: [crm_builder, business_modules, control_boards]
sources: [app/javascript/dashboard/views/crmBuilder/*.vue, app/controllers/api/v1/accounts/crm_builder_controller.rb, app/services/crm_builder/*.rb, config/kontrolya/builder_pieces.yml, app/javascript/dashboard/i18n/locale/es/crmBuilder.json]
reviewed: 2026-12-18
---
## Para qué sirve
Para que tu Kontrolya quede a la medida de tu empresa platicando: le cuentas a Dali a qué te dedicas y cómo trabajas, te propone cómo quedaría tu CRM (tus procesos con sus etapas, motivos de cierre, módulos, agentes de IA y horario) y tú lo construyes con un botón. Se usa sobre todo al empezar; conforme avanzas regresas a agregar lo que vas necesitando (por ejemplo, a los meses: «ahora quiero que mis clientes vean el avance» y Dali te dice que ya lo tienes y cómo empezar).

## Dónde está
Inicio › «Construye tu Kontrolya con Dali» ([[crm_builder]]), debajo de Mi capacitación; también desde la tarjeta «Arma tu Kontrolya platicando con Dali» de la pestaña Bienvenida. Solo el Administrador. Necesita OpenAI conectado (Ajustes › Tu empresa › Asistente).
- Las categorías del expediente del cliente (pestaña «Archivos») según tu giro: «mis clientes me mandan constancias y planos». Ver [[expediente_cliente]].
- Pestaña «Tableros de control» (con el módulo): ahí armas y cambias tus tableros con semáforo: en blanco o con una plantilla como borrador (quitas, agregas, ajustas metas y guardas), y Dali agrega indicadores preguntando qué quieres controlar; la primera pestaña, «Tu Kontrolya», es la de siempre. Ver [[tablero_control]].

## Cómo se hace
0. Ahí Dali está en modo **«Dali · Constructor»**: solo construye. Si le preguntas algo del día a día («¿cuánto vendí?», «¿cómo registro un pago?»), te abre a un lado a Dali, tu asistente, con la pregunta ya escrita. Y al revés: si al asistente le pides armar o cambiar algo («quiero un proceso de garantías»), te abre el Constructor con tu pedido.
1. A la izquierda platicas con Dali: te pregunta una cosa a la vez (a qué te dedicas, cómo te llegan los clientes, cómo vendes, por qué se te caen ventas, si recibes equipos o vendes piezas únicas, tu horario…).
2. Con pocas respuestas te propone el plan y a la derecha, en «Así va quedando tu Kontrolya», lo ves por secciones; cada proceso se ve como su tablero (sus etapas y, en gris, las de espera y resultado que van solas). Lo marcado «Nuevo» se crea al construir; lo que ya tienes dice «Ya lo tienes» y no se toca. En Módulos, naranja = queda prendido.
3. Corrige platicando («la cotización la hace mi socio», «no tenemos taller») o a mano: «Quitar» en cada cosa, y los módulos se prenden o apagan con un clic.
4. Abajo, «Al construir» dice exactamente qué se va a hacer. Presiona «Construir» y confirma: verás cómo se va construyendo bloque por bloque. Después, arriba del plano salen «Tus siguientes 3 pasos» (conectar tu WhatsApp y prender tu agente, invitar a tu equipo, cargar tus clientes); se marcan solos cuando ya están.
5. ¿No te gustó? «Deshacer la última construcción»: se quita lo que se creó (también el ejemplo); lo que ya se usó no se borra (un proceso con casos se retira, un motivo o un producto usado se desactiva, una campaña ya lanzada se queda) y los agentes se archivan.
6. «Empezar de nuevo» (arriba a la derecha): si no te gustó lo que llevas, se descarta el plano y empiezas otra plática; tu cuenta no cambia y lo que ya construiste se queda. La plática anterior se guarda.
7. Si regresas después de 7 días sin platicar, empieza solo una plática nueva con tu cuenta como está hoy.

## Qué arma
- Procesos (tipos de caso) con sus etapas; las de ganado, perdido, cerrado y en espera van solas.
- Motivos por los que se gana o se pierde, y resultados de una tarea.
- Módulos: Venta de unidades, Taller, Venta en ruta y reparto, Despacho contable. Dali solo prende; apagar uno lo haces tú en la pantalla.
- Tipos de unidad (autos, lotes, propiedades, maquinaria) y tipos de equipo del taller.
- Taller: al prenderlo también lo activa («Servicio en taller» con sus etapas y «Mano de obra (hora)» en el Catálogo) y Dali te pregunta qué recibes: vehículos, montacargas o computadoras. Si no lo eliges, el plano te avisa, porque sin eso no podrás recibir equipo ([[taller]]). Si recibes otra cosa, creas tu tipo después en [[equipment_types]].
- Encuestas para tus clientes (satisfacción al cerrar un caso, entrega en taller, visita, después de comprar o de un evento, antes de renovar, NPS, entrevista de diagnóstico), con su «cuándo se manda»; prende el módulo Encuestas ([[encuestas]]).
- Encuestas o entrevistas **con tus preguntas** (desde el 18 de diciembre de 2026): díctale las preguntas y Dali les pone su tipo (texto, sí/no, opciones, escala) y las condiciones («solo si contestó…»), hasta 25. Si ya tienes una con ese nombre, en el plano dice «Actualizar la encuesta «…»: 19 preguntas (antes 4)» y al construir se le ponen las nuevas; «Deshacer» le regresa las de antes.
- Tipos de cita: «Facial, 60 min, con Ana y Laura, que reserven solas» → el tipo con sus servicios del catálogo y quién atiende (por nombre); con página de reservas prende el módulo Agenda avanzada. Lo que no encuentre (un servicio o una persona escrita distinto) te lo avisa para que lo agregues en Tipos de cita ([[agenda_citas]]).
- Agentes de IA de Atención a prospectos y Atención a clientes: se crean **apagados y sin bandeja**; después eliges su WhatsApp y los prendes en Agentes IA. Si agendan, quedan con su tipo de cita y «Cómo le ofrece la cita» (horarios en el chat, la liga de reservas o ambas; la liga solo con un tipo público).
- Horario de atención, solo en las bandejas que aún no tienen.
- Escalamiento de conversaciones sin respuesta en las bandejas que no lo tienen.
- El tono con que le hablas a tus clientes (de tú cercano, de usted formal o directo): queda en «Cómo habla tu empresa» y tus agentes de IA lo toman. «Deshacer» regresa el de antes.
- Cómo quieres que se vean los mensajes de tus agentes («separados y claros», «sin emojis»): quedan como «Indicaciones del formato» en «Cómo habla tu empresa». «Deshacer» regresa las de antes.
- Desde 2026-12-09 también arma tus catálogos:
  - **Productos y servicios** con su precio (solo el que le digas; si no, en 0) y, los servicios, con lo que duran. Se crean antes que los tipos de cita, así la cita ya encuentra sus servicios.
  - **Preguntas frecuentes** (Respuestas predefinidas) con tus palabras: las usan tus agentes y tu equipo.
  - **Etiquetas** (cliente-vip, mayoreo…).
  - **Cobros que se repiten**: tipos de contrato o póliza (cada cuánto cobra y por cuántos meses).
  - **Obligaciones de tus clientes** (despachos contables: ISR e IVA, IMSS, DIOT, anual…); prende Despacho contable.
  - **Datos extra del contacto** (cumpleaños, RFC, cómo nos conoció; texto, número, fecha, lista o sí/no).
  - **Equipos** (Ventas, Soporte…); sus integrantes los agregas tú en Ajustes › Equipos.
  - **Campañas en borrador**: quedan en Campañas con su tipo (ofrecer, invitar, reactivar, renovación, encuesta o comunicar); tú eliges el canal, a quién y la lanzas.
- **Un ejemplo para aprender**: en el primer plan Dali deja «Cliente de ejemplo» de «Empresa de ejemplo» con un caso abierto en tu primer proceso (con tu primer producto o servicio), para que veas cómo se ve un cliente con su caso. Lo quitas con «Quitar» en el plano antes de construir, con «Deshacer» o borrándolo en Contactos.

## Lo que no hace
- **Dali solo agrega.** No quita, apaga ni renombra lo que ya tienes: si se lo pides, te dice dónde hacerlo tú (etapas, procesos y motivos en Ajustes › Casos y etapas, moviendo antes los casos de una etapa que quieras quitar; módulos en el plano o en Ajustes › Tu empresa › Módulos; agentes en Agentes IA).
- Lo que ya existe en Kontrolya pero no se arma con el botón (portal del cliente, cotizaciones en PDF, Mis visitas, cobranza…) sale en «Ya existe en Kontrolya (lo vas a usar)» y Dali te dice los pasos para empezar a usarlo.
- No da de alta usuarios, vendedores ni bandejas (eso es en Ajustes › Agentes y Bandejas).
- Lo que pides y Kontrolya todavía no tiene (por ejemplo, facturación) queda anotado en «Lo que pediste y todavía no tenemos»: así sabemos qué construir.
