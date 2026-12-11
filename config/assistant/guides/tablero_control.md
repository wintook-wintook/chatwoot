---
key: tablero_control
title: Tablero de control (tableros con semáforo)
areas: [reports, settings]
keywords: [tablero de control, tableros de control, tablero, tableros, nuevo tablero, otro tablero, varios tableros, acomodar tablero, acomodar indicadores, secciones, seccion, lo principal, tamano de tarjeta, arrastrar, lo rojo primero, borrar tablero, quitar indicador, cambiar meta, borrador, semaforo, semaforos, bi, business intelligence, inteligencia de negocios, kpi, kpis, indicador, indicadores, meta, metas, tope, que esta en rojo, que esta en amarillo, como va mi tablero, como va mi negocio, controlar, vigilar, vigilancia, avisame si, alerta, alertas, aviso, propuesta, aprobar propuesta, aprendiendo, informativo, meta sugerida, contra el mes pasado, contra el ano pasado, tendencia, desglose, por vendedor, por cliente, por producto, como se calculo, exportar a excel, power bi, plantilla de tablero, ventas y cobranza, lo que pediste y no hay, no hay el dato, utilidad, margen, costo de la ia, clientes que dejaron de comprar, cotizaciones sin respuesta, cartera vencida, celular]
pages: [control_boards, crm_builder]
sources: [app/javascript/dashboard/views/controlBoard/*.vue, app/javascript/dashboard/views/crmBuilder/BoardsBuilder.vue, app/javascript/dashboard/views/crmBuilder/BoardEditor.vue, app/javascript/dashboard/views/crmBuilder/BoardsHome.vue, app/javascript/dashboard/views/crmBuilder/AddIndicatorPanel.vue, app/controllers/api/v1/accounts/control_board*_controller.rb, app/controllers/api/v1/accounts/bi_*_controller.rb, app/services/bi/**/*.rb, config/kontrolya/bi_metrics.yml, config/kontrolya/bi_templates.yml, app/services/assistant/bi_tools.rb]
reviewed: 2026-12-11
---
## Para qué sirve
Saber cómo va tu empresa de un vistazo y qué hacer, sin buscar otra plataforma. No diseñas gráficas: dices qué quieres controlar, con qué meta y qué hacer en cada color, y Kontrolya arma el tablero solo, con un semáforo por área (Ventas, Cobranza, Atención, Operación, Clientes, Dinero, IA). Cuando algo se pone en amarillo o rojo te avisa y te propone qué hacer.

Es un módulo: «Tablero de control» en [[business_modules]]. Sin el módulo puedes preguntarle a Dali cualquier cifra del negocio; con él guardas tableros, semáforos, avisos y propuestas.

## Dónde está
- Para verlos: [[control_boards]] (Informes › Tableros de control). Ahí están todos (puedes tener los que quieras; arriba se escoge cuál) y se abren en la compu o en el celular. Informes es solo para ver y escoger.
- Para armarlos y cambiarlos: [[crm_builder]] › pestaña «Tableros de control» (solo el Administrador). En Informes, «+ Nuevo tablero» y «Ajustar en el Constructor» llevan ahí.
- Desde Dali, también en el celular: «¿qué está en rojo?», «¿cómo va mi tablero de ventas?», «aprueba la propuesta de cotizaciones».

## Cómo se arma
En [[crm_builder]] › «Tableros de control» hay dos pasos:

**1. Tus tableros.** Una tarjeta por cada tablero (clic = editarlo), el borrador si dejaste uno sin guardar y «+ Nuevo tablero», que pregunta cómo empezar: en blanco o con una plantilla (Ventas y Cobranza, Atención a clientes, Servicio y operación, Clientes y El negocio en un vistazo; los indicadores que tu empresa no tiene se brincan).

**2. Editando un tablero.** Arriba siempre ves cuál es y en qué estado está:
- 🟢 «Guardado»: es un tablero que ya existe y cada cambio se guarda al momento.
- 🟡 «Borrador · todavía no se crea»: es nuevo; se crea hasta «Guardar tablero». Si te sales, el borrador se queda en tu navegador y lo retomas desde «Tus tableros».

Al centro está el tablero como se verá:
- «Lo principal»: lo más importante, hasta arriba y en grande. Arrastra ahí una tarjeta o usa su menú ⋮ › «Poner en Lo principal».
- Las secciones: al principio una por área; crea las tuyas con «+ Sección» (por ejemplo «Lo de hoy» o «Mi equipo»), cámbiales el nombre con un clic, arrástralas para ordenarlas o quítalas (sus indicadores pasan a otra).
- Arrastra las tarjetas para ordenarlas o pasarlas de una sección a otra.
- El menú ⋮ de cada tarjeta: «Meta y colores», «Tamaño» (chica: solo el número; mediana: con tendencia o lista; grande: a todo lo ancho), «Mover a» otra sección y «Quitar del tablero».

A la izquierda, «Agregar indicador» (el tablero queda a la derecha):
- «Con Dali»: dile qué quieres controlar, por ejemplo «quiero vigilar las ventas del mes contra la meta»; busca el dato, te enseña el número real y te propone la meta.
- «Escoger yo»: el catálogo de métricas por área, con buscador.
En los dos ves el indicador en prueba con tus datos (número, color, tendencia, cómo se calculó), ajustas su meta, escoges la sección y das «Agregar a este tablero».

También ahí cambias el nombre del tablero, quién lo ve o lo borras.

## La meta y los colores
En cada indicador escoges cómo se pinta el semáforo («Meta», en el Constructor):
- Informativo: sin meta ni regla; se ve en gris y no avisa.
- Contra una meta: la pones tú, la del presupuesto de ventas ([[budget]]) o la sugerida con tu historia (tu promedio de los últimos periodos). Con «a la altura del periodo», a mitad de mes se compara contra la mitad de la meta. Amarillo y rojo según el % de la meta que llevas.
- En las listas del «quién» (oportunidades estancadas, cotizaciones sin respuesta, clientes que dejaron de comprar, tareas vencidas) y en lo que conviene que baje (tiempo de respuesta, cartera vencida) la meta es un tope: verde abajo del tope, amarillo al llegar a él (desde el 90 %), rojo si lo pasa.
- Sin meta: contra el periodo anterior o contra el año pasado (amarillo y rojo según cuánto empeoró), o si empeora varios periodos seguidos.

Las primeras 2 semanas cada indicador está «Aprendiendo»: no pinta rojos ni avisa, para no dar falsas alarmas.

## Qué hace cuando se pone en amarillo o rojo
Kontrolya revisa los indicadores con meta una vez al día (o cada hora si así lo pides) con los permisos de quien armó el tablero:
- «Avisarme»: te llega a la campanita con el diagnóstico (cuánto cambió, quién pesa más y cuántos hay en la lista).
- «Proponer una tarea» (lo normal en rojo): deja una propuesta con el diagnóstico y la lista de a quién atender. La apruebas con un toque en el tablero, en el detalle o con Dali, y se crea la tarea en la Agenda. Si la descartas no pasa nada.
- Cada indicador dice «qué se está haciendo»: la última propuesta o lo que se hizo.
No vuelve a avisar del mismo color en 3 días si no cambia.

## El tablero
- Arriba, un semáforo por área y «Lo principal»; luego las secciones (las tuyas o una por área), cada tarjeta en su tamaño. Todo se acomoda en el Constructor.
- «Ver: Como lo acomodé / Lo rojo primero»: con un clic salen primero los rojos y amarillos de cada sección, sin cambiar el acomodo guardado.
- Filtros: periodo (o el de cada indicador) y vendedor.
- Cada quien ve sus números: el vendedor con «solo lo suyo» ve lo suyo aunque el tablero sea de todos; sin «ver montos» no ve los de dinero; Cobranza e IA solo el Administrador.
- Clic en un indicador: el detalle con la tendencia de 12 periodos, contra el anterior y contra el año pasado, el desglose (por vendedor, cliente, producto, etapa o motivo), la lista del «quién» (cada renglón abre su registro), «¿Cómo se calculó?» y la bitácora.
- «Exportar a Excel»: un archivo con cada indicador y su detalle, para quien quiera hacer sus propias gráficas.
- «Quién lo ve» (todos o solo tú) se escoge en el Constructor.

## Qué se puede controlar
Ventas ganadas (sin IVA, por trato, igual que [[budget]]), tratos, ticket promedio, tasa de cierre, días para cerrar, avance contra la meta, utilidad de lo vendido (con el costo del catálogo al cotizar), oportunidades perdidas y por qué; embudo abierto y ponderado, compromisos vencidos y estancadas; aceptación de cotizaciones y cotizaciones sin respuesta; clientes y prospectos nuevos y los que dejaron de comprar; primera respuesta, conversaciones atendidas y clientes esperando respuesta; cartera total y vencida, cobrado, promesas incumplidas y quién debe ([[cobranza]]); tareas vencidas y terminadas; casos de servicio abiertos y cerrados; usos y costo de la IA.

## Lo que pediste y no hay
Nunca se queda en «no hay el dato». Si pides algo que Kontrolya no tiene, Dali lo anota en «Lo que pediste y no hay» (pestaña Tableros del Constructor) con su caso: B, los datos están pero falta la métrica; C, vive en tu sistema administrativo y no lo traemos todavía; D, nadie lo captura (un campo, un formulario o importar un Excel). El Administrador lo marca como atendido o lo descarta, y nosotros lo vemos para construirlo.

## Lo que no hace
- No tiene un diseñador libre de gráficas: la vista se genera sola.
- Dali no guarda tableros: para agregar algo te lleva al Constructor › Tableros.
- Todavía no trae datos del sistema administrativo (utilidad, inventario, compras y cuentas por pagar de CONTPAQi, Aspel o Microsip) ni actúa solo con agentes o campañas: eso viene después.
- La utilidad solo cuenta las partidas de cotización con costo en el catálogo.
