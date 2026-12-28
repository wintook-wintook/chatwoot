# Dali, agente de soporte del Centro de ayuda, por niveles (N-1 a N4) — plan

Versión 1.1 · 28/12/2026 · **D1 confirmada (es Dali, el agente del Centro de ayuda). F0: el pase, hecho en la rama; faltan D2–D8**
Rama: `feat/soporte_niveles_ia` desde develop (`be5f92b49`)
Continúa: `agente_soporte_plan.md`, `soporte_eficiente_plan.md`, `dali_soporte_canales_plan.md`

## 1. Qué se quiere

Que cada problema lo resuelva el nivel más bajo que pueda, que nadie vuelva a preguntar lo que ya se sabe y que el cliente siempre
sepa en qué va.

**El centro es Dali**, el agente de soporte del Centro de ayuda (`PortalCommunity::DaliAnswer`): atiende a los clientes de Kontrolya. Los
niveles dicen qué hace Dali en cada etapa y cuándo entra una persona:

| Nivel | Qué hace Dali | Entra una persona |
|---|---|---|
| N-1 | Detecta la falla y avisa, o la repara si está en la lista, antes de que pregunten | No |
| N0 | Platica, consulta la cuenta, explica, arregla con confirmación y pregunta si quedó | Si el cliente la pide |
| N1 | Entrega el caso resumido y sugiere la respuesta | Contesta y decide |
| N2 | Investiga la causa con evidencia y deja la nota | Diagnostica |
| N3 | Junta los casos de la misma falla y prepara el Problema | Corrige el código |
| N4 | Prepara el reporte al proveedor y recuerda preguntar | Trata con el proveedor |

En todos, Dali es quien le informa al cliente, en la misma plática donde preguntó.

## 2. Qué se ajusta de la tabla original

| La tabla dice | Problema | Aquí |
|---|---|---|
| VPN, disco lleno, contraseñas, CMDB | Es soporte interno de TI | Canales, campañas, agentes IA, calendarios, integraciones |
| «La IA absorbe hasta el 80% del N1» | No trae fuente; no sirve de meta | Se mide lo nuestro primero (F0) y la meta sale de ahí |
| Se sube de nivel en nivel | Una caída general no debe pasar por N1 | El hallazgo decide el nivel de **entrada** |
| Solo hay niveles | Falta la urgencia: un caso fácil puede ser urgente | Dos ejes: nivel (quién sabe) y prioridad (impacto × urgencia) |
| N-1 «ejecuta scripts» | Reparar solo puede reenviar mensajes o tapar la causa | Lista cerrada de arreglos, con tope, bitácora y apagado |
| N4 como un nivel más | Si el caso «se va» al proveedor, se queda sin dueño | El dueño sigue siendo N2/N3; el caso queda «en espera de tercero» |
| No habla del cliente | Es lo que más se nota | Avisos al recibir, al cambiar y al resolver; confirma antes de cerrar |

## 3. Los niveles en Kontrolya y qué ya existe

| Nivel | Quién | Ya existe | Falta |
|---|---|---|---|
| **N-1** Vigilancia | Sistema | Revisiones (`Support::Checks`), estado de buzones y recursos, 10 arreglos con botón | Que corran sin que alguien pregunte |
| **N0** Dali | Cliente + IA | Chat del Centro de ayuda y panel, por WhatsApp/Telegram, guías, resultados de campañas, arreglos con confirmación | Separar el problema del cliente de una falla nuestra |
| **N1** Mesa | Persona + copiloto | Resumen, sugerir respuesta, clasificar y detectar duplicados (`Cases::Ai`), memoria de soluciones | Que el caso llegue a alguien, con todo junto en la ficha |
| **N2** Especialista | Persona + investigador | Botón «Investigar», `escalate!` con motivo y equipo | Que se investigue solo cuando no hay causa; equipo por tema |
| **N3** Desarrollo | Persona + IA | Tipo «Problema» y relación `incident_problem` | Agrupar fallas iguales y avisar a todos al resolver |
| **N4** Proveedor | Meta, OpenAI, Google, hosting | Estado «en espera de tercero» (pausa el tiempo del caso) | Cuál proveedor, su folio y cuándo volver a preguntar |

`CaseTicket.escalation_level` hoy es 0 = N1, 1 = N2, 2 = N3. No se cambia: N-1 y N0 ocurren antes del caso y N4 es una espera.

## 4. Cómo está hoy (base de dev; son pruebas, no clientes)

- 27 revisiones: **0 confirmadas como resueltas**, 20 sin confirmar, 4 abiertas, 3 escaladas. 3 sin causa.
- 0 arreglos usados, 0 soluciones aprendidas, 0 investigaciones guardadas.
- 598 casos en la cuenta 568: 596 en N1, 1 en N2, 1 en N3. El escalamiento casi no se usa.
- **Fallas del pase a caso**, vistas en el caso 813 (`OTO-00063`):
  1. Tres problemas distintos (campaña sin iniciar, bandeja que no recibe, campaña 797) cayeron en **el mismo caso**, porque las tres
     revisiones también hallaron un error nuestro al abrir contactos (`system.server_error.contacts.show`).
  2. Las tres revisiones quedaron «escaladas» aunque el problema del cliente era otro.
  3. El título habla de la campaña, no de la falla que lo abrió.
  4. Entró como orden de trabajo («OT ORDINARIA»), **sin responsable ni equipo**, y sigue abierto. Es la configuración del portal.

## 5. Cómo queda

```
 N-1 vigila ──(lo arregla o avisa)──┐
 cliente ──▶ N0 Dali ── resuelto ──▶ confirma ──▶ cierra y aprende
                │ no
                ▼
      ¿qué se halló? (código, no el modelo)
        │ configuración o duda ─────────▶ N1 mesa + copiloto
        │ sin causa o técnico ──────────▶ N2 + investigador automático
        │ falla nuestra ────────────────▶ N3, registro de Problema
        │ rechazo del proveedor ────────▶ N2 dueño + espera de tercero (N4)
        ▼
 siempre: resumen, qué se revisó, qué se descartó, casos parecidos, prioridad
```

**Reglas que no se rompen**
1. El nivel, la prioridad y los permisos los decide el código; el modelo redacta y propone.
2. Un caso siempre tiene responsable o equipo. Si no hay, se avisa al Administrador.
3. La persona no vuelve a preguntar lo que ya está en el caso.
4. La IA no manda nada a un cliente final, no borra, no toca permisos ni dinero. Igual que hoy.
5. El cliente siempre puede pedir una persona.

## 6. Fases

- **F0 · Arreglar el pase y medir.** La falla nuestra abre su propio registro, con su título; la revisión del cliente sigue abierta con su
  problema. Tipo, equipo y responsable obligatorios en el portal. Línea base por nivel. `support/escalation.rb`, `support_session.rb`.
- **F1 · Nivel de entrada y paquete.** `config/support/levels.yml`: código de hallazgo → nivel, equipo, impacto. El caso lleva lo de la
  sección 5. Sin causa → `Support::InvestigateJob` solo, con tope diario.
- **F2 · Dali como copiloto de N1.** Un panel en el caso de soporte: resumen, causa probable, casos y soluciones parecidas, respuesta sugerida que la
  persona edita y manda. Junta lo que ya hay en `Cases::Ai`; no son motores nuevos.
- **F3 · Problemas.** Misma falla en varias empresas o repetida → un «Problema» en N3 con sus incidentes ligados. Al resolverlo se avisa a
  cada afectado y se le pide confirmar.
- **F4 · Proveedores.** Proveedor, folio, liga y próxima consulta en el caso. Recordatorio cuando toca preguntar.
- **F5 · N-1, primero solo avisa.** Tarea programada con revisiones baratas. Dos semanas avisando al equipo para medir falsas alarmas.
- **F6 · N-1 repara.** Solo lo aprobado en D4, con tope por día, bitácora, deshacer si se puede y un interruptor general. Si la misma falla
  vuelve 3 veces, deja de reparar y abre un Problema: no se tapa la causa.
- **F7 · Tablero.** Lo de la sección 7, en «Soluciones».

Orden: F0 → F1 → F2 → F3 → F4 → F5 → F6. F7 crece desde F0. Cada fase se prueba y se puede usar sola.

## 7. Cómo sabemos que funciona

| Medida | Por qué |
|---|---|
| % resuelto en N0 **confirmado por el cliente** | «Sin confirmar» no cuenta como éxito |
| % reabierto o «Sigue igual» | Evita inflar lo anterior |
| Tiempo a primera respuesta y a solución, por nivel | Dónde se atora |
| % que llega al nivel correcto a la primera | Si rebota, las reglas de F1 están mal |
| Casos sin responsable | Debe ser 0 |
| Falsas alarmas y reparaciones que no sirvieron (N-1) | Decide si F6 crece o se apaga |
| Costo de IA por caso resuelto | |

## 8. Decisiones (la recomendada en **[negritas]**)

- **D1 · Para quién.** Confirmada 28/12/2026: Dali, el agente de soporte del Centro de ayuda.
- **D2 · Quién es N1, N2 y N3.** Falta que lo digas. Hoy hay dos equipos: «desarrollo» (4) y «ventas» (1). **[Crear «Soporte N1» y
  «Soporte N2»; «desarrollo» es N3. Una persona puede estar en varios]**
- **D3 · Tipo de caso.** **[Un tipo «Soporte Kontrolya» de clase Ticket, con impacto y urgencia]** · o seguir en «OT ORDINARIA».
- **D4 · Qué puede reparar N-1 solo.** **[Solo reacomodar el reparto automático y volver a sincronizar conocimiento]** · reintentar
  mensajes se queda con botón: puede llegarle tarde o repetido a un cliente.
- **D5 · Investigación automática.** **[Solo sin causa, máximo 20 al día (unos US$0.05 cada una, US$1 al día)]** · o siempre con botón.
- **D6 · Avisos al cliente.** **[Por donde escribió: recibido, cambio de nivel, resuelto]** · o solo al resolver.
- **D7 · Cierre.** **[Pide confirmar; a los 3 días sin respuesta cierra como «sin confirmar» y no cuenta como éxito]** · o cierre directo.
- **D8 · Cuándo es Problema.** **[2 empresas con la misma falla en 6 horas, o 5 veces en una]** · otro umbral.

## 9. Riesgos

- **Equipo chico.** Más niveles que personas solo agrega pasos. Por eso el nivel es una etiqueta y un equipo, no un trámite.
- **Avisos de más.** Un aviso por falla, no por revisión; F5 mide antes de reparar.
- **La IA suena segura y se equivoca.** Causa solo con hallazgo o evidencia; si no, dice que no la encontró.
- **Datos de prueba.** Las cifras de la sección 4 no predicen a los clientes; la línea base real se toma en producción.

## 10. Registro

### F0 · El pase a caso (28/12/2026) — hecho en la rama; falta la línea base por nivel

- `Support::SystemFault`: la falla nuestra abre **su propio caso** (incidente, «Falla nuestra · …»). Si ya hay uno abierto de la misma falla,
  se le suma a quién le pasa, con una nota por persona. Ya no depende de una ventana de 6 horas: vale mientras el caso siga abierto.
- La revisión del cliente **sigue abierta** con su pregunta. Solo se cierra con ese caso si la falla es su problema: las colas o la IA
  detenidas, o el mismo error que le salió en pantalla, y sin otra causa a la vista.
- `Support::CaseOwner`: si no quedó agente ni un equipo con gente, se asigna al solicitante configurado y lo dice en una nota.
- Portal de Dali › Comunidad › Casos: «Equipo para fallas nuestras» (`fault_team_id`).
- El caso 813 no se tocó. Sin migración. **Al desplegar:** assets, reiniciar Puma y Sidekiq, y elegir los equipos en el portal.
