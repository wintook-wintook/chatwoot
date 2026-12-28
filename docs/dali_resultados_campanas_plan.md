# Dali: resultados de campañas — qué le falta y plan

Versión 1.1 · 28/12/2026 · **D1–D4 confirmadas como se recomendaron; F1–F5 hechas en la rama**
Rama: `feat/dali_resultados_campanas` desde develop (`32cb891f2`)
Continúa: `agente_soporte_plan.md`, `soporte_eficiente_plan.md`
Origen: chat 684 del Centro de ayuda (cuenta 568), 28/12/2026

## 1. Qué pasó

| Pidió | Contestó Dali | ¿Existe el dato? |
|---|---|---|
| «puedes analizar de todas las campañas cual tiene más de un 50% de efectividad» | Son 72; revisa los reportes | Sí: `TrackingCampaigns::DeliveryStats` las calcula todas en 0.26 s |
| «tú chécalo y dime» | No tengo acceso a la efectividad | Igual |
| «de esta campaña 797 pásame la lista de los que no se entregaron» | No puedo; ve a los reportes | Sí: `Motor2Results#contacts('send_failed')` |
| «pásame la lista de los que tienen números incorrectos» | No puedo; ve a los reportes | En parte: el código está en `TrackingDelivery.error_code`, sin filtro en pantalla |
| «cuáles son» (los 7 agentes) | **7 nombres, 6 inventados** | Sí: `mi_cuenta` (usuarios) |

## 2. Qué le falta

1. **No tiene consulta de resultados.** `mi_cuenta` (tema `campana`) trae la configuración: estado, fechas, bandeja,
   inscritos y omitidos. No trae entregas. Sin nombre, lista solo 60 de las 72 (`MAX_LISTED`).
2. **La revisión sí trae entregas, pero de una campaña o de 10.** `support_check` (campaign) usa `DeliveryStats`; sin
   nombre revisa hasta `OVERVIEW_MAX = 10` y resume fallas, no porcentajes. No sirve para comparar.
3. **Ninguna herramienta lista contactos de una campaña.** Además D7 del agente de soporte lo limita: «cuenta y agrupa;
   nombra solo al que el usuario nombró o al del error».
4. **El prompt lo empuja a la pantalla.** «Si lo que pide no lo cubre mi_cuenta ni ninguna revisión […] dile dónde verlo».
5. **La pantalla tampoco resuelve del todo.** En Resultados, «Falló el envío» muestra máximo 500 contactos
   (`MAX_LIST`) y la 797 tiene 579; no se descarga, no se filtra por motivo y no hay liga directa al grupo.
6. **Inventa si no vuelve a consultar.** Al modelo le llega la plática sin lo que trajeron las herramientas. En «cuáles
   son» contestó sin quedar marcada como consulta (`support: false`). Nada se lo impide.

## 3. Lo que debió contestar

**Campañas con más del 50% entregado** (entregados + leídos ÷ contactos con envío), con los números de Resultados: 13 de
WhatsApp. 689, 713 (100%) · 687 (94) · 683, 688, 712 (89) · 685 (76) · 737, 738, 775 (75) · 708 (58) · 782 (55) · 714 (52).
689, 713, 737, 738 y 775 tienen 3 o 4 envíos: muy pocos para sacar conclusiones. El correo va aparte: no confirma entrega.

**Campaña 797:** de 600 contactos con envío, 21 entregados (3.5%) y 579 fallidos.

| Motivo de Meta | Contactos |
|---|---|
| 131049 · límite de mensajes de marketing por persona | 310 |
| 131026 · no se pudo entregar a ese número (puede no tener WhatsApp o estar mal) | 218 |
| 131000 · error general de Meta | 30 |
| Sin motivo registrado (falló antes de salir) | 17 |
| 131053 · falló el archivo | 4 |

**Por qué había dos cuentas.** `DeliveryStats` (la tarjeta de la lista) mira solo el último envío y no ve lo que falló antes
de salir. Resultados cuenta como entregado al que le llegó cualquiera de sus toques. Dali usa la de Resultados
(`TrackingCampaigns::DeliveryReport`); en el motor 1, que no tiene esa pantalla, la de la tarjeta. La tarjeta no se cambió.

## 4. Plan

- **F1 · Resultados en Dali.** Herramienta `resultados_campanas` (o tema nuevo de `mi_cuenta`), solo lectura y con permiso
  de Campañas. Sin nombre: todas las que tienen envíos, con entregados, total, % y canal, filtro mínimo y orden hechos en
  Ruby, no por el modelo. Con nombre o id: sus números y los fallidos por motivo. Archivos: `support/account_facts.rb` o un
  servicio nuevo, `portal_community/dali_tools.rb`, `dali_tool_runner.rb`, `dali_answer.rb` (prompt).
- **F2 · No inventar.** Regla en el prompt: nombres, listas y cifras de la cuenta solo salen de una consulta hecha en ese
  turno; si es continuación («cuáles son»), se vuelve a consultar. Probar con la plática real; si no basta, pasar al
  historial un resumen de lo que trajo la herramienta.
- **F3 · Lista de no entregados.** Dali da el conteo por motivo y una liga a Resultados con el grupo abierto
  (`?group=send_failed&error=131026`). En la pantalla: leer esa liga, filtrar por motivo, descargar CSV sin el tope de 500.
- **F4 · Una sola cuenta.** Revisar los 16 de diferencia de la 797 y que Dali use la misma definición que Resultados.
- **F5 · Pruebas.** Specs de lo anterior y repetir las 5 preguntas del punto 1, incluida «cuáles son».

Orden sugerido: F2, F4, F1, F3, F5. F2 va primero porque hoy da datos falsos.

## 5. Decisiones

- **D1 · Efectividad.** **[Entregados + leídos ÷ contactos con envío, y Dali dice cómo la midió]** · o leídos · o contestaron.
- **D2 · Lista de contactos.** **[Conteo en el chat y liga a la lista en pantalla]** · o nombres y teléfonos en el chat
  (cambia D7: las pláticas se guardan 12 meses y las ve el equipo de soporte).
- **D3 · Correo.** **[Aparte, como «enviados», sin %]** · o dentro de la misma tabla.
- **D4 · Pocos envíos.** **[Se muestran, con el aviso «muy pocos envíos» si son menos de 10]** · o se omiten.

## 6. Aparte, visto en el mismo chat

- «Sigue igual» sobre la campaña 797 corrió la revisión `system` y Dali contestó con fallas ajenas (una pantalla de
  contactos y conversaciones sin asignar), diciendo que ya las había mencionado. No era cierto.
- Las respuestas que mandan a la pantalla quedan como contestadas (`answered: true`), así que no salen como pendientes.
- Las 14:03 y 14:04 del mismo chat: presentó como «políticas de Meta» el descanso entre campañas, el horario hábil y el
  calentamiento del dominio, que son reglas de este sistema. Se corrigieron las guías `campanas_comunicar` y
  `bandejas_integraciones`.

## 7. Qué quedó hecho

- F1: `resultados_campanas` (`Support::CampaignResults`): todas o una; por qué falló, qué hacer, omitidos y lo que falta por
  salir, con advertencia si va a los que ya fallaron.
- F2: `PortalCommunity::DaliGrounding`: regla y, si da datos sin consultar, se le pide una vez que consulte.
- F3: `?group=send_failed&error=131026` en Resultados, filtro por motivo, total real y «Descargar lista» (acción «exportar»).
- F4: `TrackingCampaigns::DeliveryReport`. F5: specs y las preguntas reales del chat 684 con gpt-4o.
- **Al desplegar:** assets, reiniciar Puma y Sidekiq, y `assistant:guides:publish` (sin eso Dali no lee las guías nuevas).
- Pendiente, en otra rama: avisar solo cuando una campaña va mal; lo de «Sigue igual» del punto 6.
