# Dali: resultados de campañas — qué le falta y plan

Versión 1.0 · 28/12/2026 · **solo análisis, sin código; D1–D4 por confirmar**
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

**Campañas con más del 50% entregado** (entregados + leídos ÷ contactos con envío). De 72 campañas, 27 tienen envíos;
12 pasan del 50%, todas de WhatsApp:

| Campaña | Entregados | % |
|---|---|---|
| 689 · 713 | 3 de 3 cada una | 100 |
| 687 | 17 de 18 | 94 |
| 683 | 25 de 28 | 89 |
| 688 · 712 | 16 de 18 cada una | 89 |
| 685 | 19 de 25 | 76 |
| 793 · 737 · 738 | 3 de 4 cada una | 75 |
| 708 | 89 de 153 | 58 |
| 714 | 144 de 277 | 52 |

Las 122 y 775 quedan justo en 50%. Las 7 de correo salen en 0% porque el correo no confirma entrega: no se deben
comparar con las de WhatsApp. Varias tienen 3 o 4 envíos, muy pocos para sacar conclusiones.

**Campaña 797:** 22 entregados y 563 fallidos de 585.

| Motivo de Meta | Contactos |
|---|---|
| 131049 · límite de mensajes de marketing por persona | 310 |
| 131026 · no se pudo entregar a ese número (puede no tener WhatsApp o estar mal) | 218 |
| 131000 · error general de Meta | 30 |
| 131053 · falló el archivo | 4 |
| Sin motivo registrado | 1 |

**Las cuentas no coinciden:** `DeliveryStats` da 563 fallidos y Resultados da 579 (`CommunicateReach` también cuenta los
seguimientos en `failed` y los rebotes). Dali debe dar el mismo número que ve el usuario en Resultados.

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
