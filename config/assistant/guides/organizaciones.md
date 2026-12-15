---
key: organizaciones
title: Organizaciones, prospectos y clientes
areas: [clients]
keywords: [pendientes de la organizacion, tareas de la organizacion, que tenemos pendiente, varias organizaciones, contacto en varias empresas, tambien trabaja con, contador de varias empresas, papel del contacto, rol en la organizacion, organizacion, portal del cliente, eliminar organizacion, responsable de la organizacion, al enviar una cotizacion, al aceptarse una cotizacion, organizaciones, empresa, prospecto, prospectos, cliente, marcar como cliente, convertir a cliente, regresar a prospecto, publico en general, rfc, razon social, convertir en prospecto, ligar contacto, quitar de la organizacion, cambiar de organizacion, sustituto, contacto principal, sin contacto, de la empresa, equipos de la organizacion, contratos de la organizacion, casos de la organizacion, agrupar contactos, importar organizaciones, csv, prospectos y clientes automaticos, bitacora, etapa, tarifa por hora, tarifa del cliente, clave, nombre comercial, uso cfdi, forma de pago sat, correo de facturacion, limite de credito, moneda, estatus, suspendida, morosa, baja, tipo de cliente, calificacion, zona, origen, cobrador, vendedor, respetar vendedor, domicilio, domicilios, consignatario, consignatarios, para facturar, catalogos de organizaciones, condicion de pago, exportar organizaciones, plantilla csv, empresa del contacto]
pages: [organizations, organization, contact, commercial_settings, clients_dashboard, organization_catalogs, sales_conditions, business_modules, billable_hours]
sources:
  - app/javascript/dashboard/views/organizations/*.vue
  - app/javascript/dashboard/views/organizations/*.js
  - app/javascript/dashboard/routes/dashboard/contacts/components/ContactOrganization.vue
  - app/javascript/dashboard/routes/dashboard/contacts/components/ChangeOrganizationModal.vue
  - app/javascript/dashboard/routes/dashboard/conversation/contact/ContactInfo.vue
  - app/javascript/dashboard/i18n/locale/es/organizations.json
  - app/controllers/api/v1/accounts/organizations_controller.rb
  - app/models/organization.rb
  - app/services/organizations/csv_fields.rb
  - app/services/organizations/*.rb
  - app/controllers/api/v1/accounts/organization_addresses_controller.rb
reviewed: 2026-12-10
---
## Para qué sirve
Una organización es la empresa (o el público en general) detrás de tus contactos. Tiene etapa, Prospecto o Cliente, y tipo: «Empresa» (se le factura, con RFC) o «Público en general» (sin factura). Cada contacto pertenece a una sola organización; sin ella es solo un contacto.

## Dónde está
- Clientes › Organizaciones: pestañas Prospectos (abre aquí), Clientes y Todas, con cuántas hay en cada una; el buscador «Buscar por nombre, RFC o dominio» y el filtro «Empresas y público en general» / Empresa / Público en general.
- Columnas de la lista: «Nombre» (con el tipo y el giro), «Etapa», «RFC», «Contactos» (cuántos tiene) y «Responsable». Salen 50 por página; pulsa una para abrirla.
- La página de cada organización: a la izquierda «Datos» (Razón social, Clave, RFC, Estatus si no está activa, Giro, Tipo de cliente, Calificación, Zona, Cobrador, Límite de crédito, Correo, Sitio web, Dominio de correo, Teléfono, Dirección (el domicilio principal), Responsable, «Prospecto desde», «Cliente desde» y Notas; solo salen los que tienen algo); arriba, junto a «Editar», el botón «Portal del cliente» (su enlace, en un menú: «Copiar enlace», «Abrir», «Renovar» y «Desactivar»; sin enlace, «Crear enlace», que además lo copia; quien solo ve puede copiarlo y abrirlo); a la derecha 7 pestañas por área, cada una con sus partes: «Contactos (N)» (abre aquí; arriba, la línea de sus pendientes, que abre «Pendientes»); «Pendientes (N)» (sus tareas y las de sus contactos, igual que en el contacto: ver [[contactos]]; con «Contacto: todos ▾» para ver solo uno); «Domicilios» (el domicilio y los consignatarios); «Ventas» (Oportunidades, Cotizaciones, Contratos); «Servicio» (Casos, Equipos); «Obligaciones» (Obligaciones y documentos, Pagos del cliente, Vencimientos; solo con el módulo «Despacho contable») y «Bitácora» (cambios de etapa, contactos que llegaron o se fueron y, al final, «Tareas concluidas y actividades»). Lo elegido queda en la dirección, así que una liga puede abrir directo una parte.
- En la ficha del contacto, el bloque «Organización».
- Las listas de la organización (Tipo de cliente, Calificación, Giro, Origen, Zona, Cobrador), las monedas y los países y estados: Catálogos › Catálogos para organización (las cambia el Administrador).
- Pestaña «Archivos»: el expediente de la organización, con lo de sus contactos y todos sus casos. Ver [[expediente_cliente]].

## Cómo se hace
### Crear una organización
1. En Clientes › Organizaciones pulsa «Nueva organización».
2. Elige el «Tipo»: Empresa o Público en general.
3. Pestaña «General»: el «Nombre comercial» (en Público en general dice «Nombre»; es obligatorio y no se puede repetir entre empresas), la «Clave» (opcional, única), la «Razón social» (si es Empresa) (no pregunta la etapa: toda organización nueva nace como Prospecto; después se cambia con los botones de la página). Elige Tipo de cliente, Calificación, Giro, Origen y Zona, el «Vendedor (responsable)» y si se debe «Respetar vendedor en las ventas»; «Teléfono», «Correo», «Sitio web» y «Dominio de correo» (ej. empresa.com).
4. Pestaña «Domicilio»: calle, números, colonia, población, referencia, ciudad (búscala o agrégala si no existe) y código postal. Las demás direcciones (consignatarios) se agregan después en la página, pestaña «Domicilios».
5. Pestaña «Administración»: «RFC» (opcional, se puede completar al facturar), «Condición de pago» (la toman sus cotizaciones nuevas; «La predeterminada de la cuenta» si no eliges; se dan de alta en Catálogos › Condiciones de venta), «Cobrador», «Límite de crédito», «Moneda» y «Estatus» (Activo, Suspensión de crédito, Suspensión de ventas, Moroso o Baja; si no está activo pide fecha y causa). Si es Empresa, «Cobrar impuestos», «Retiene impuestos», «Uso CFDI», «Forma de pago SAT» y «Correo de envío» (para las facturas). Al final, «Tarifa por hora» (para «Horas por cobrar»; vacía usa la de la cuenta).
6. Pestaña «Notas». Pulsa «Guardar».

### Domicilio y consignatarios
1. En la página de la organización abre la pestaña «Domicilios».
2. «Agregar domicilio» (si aún no tiene) o «Agregar consignatario» para otra dirección; con el lápiz la editas.
3. Marca «Esta dirección es para facturar» en la que se use para facturas: solo una lo es. El domicilio principal no se borra, solo se edita; los consignatarios sí.

### Editar o eliminar
1. En la página de la organización pulsa «Editar», cambia lo que quieras y «Guardar».
2. Para eliminarla usa el ícono de basura junto a «Editar» y confirma. Sus contactos se quedan, solo sin organización.

### Convertir un contacto en prospecto
1. Abre la ficha del contacto. En «Organización» dice «Sin organización: es un contacto.».
2. Pulsa «Convertir en prospecto»: se abre «Convertir a … en prospecto» como Público en general, con el nombre y el teléfono del contacto. Si es una empresa, cambia el «Tipo» a Empresa y escribe su nombre; revisa y guarda. El contacto ya no tiene un campo «Empresa»: su empresa es esta organización.
3. Si la empresa ya existe, usa «Ligar a una organización existente» y búscala.
4. Desde una conversación: en el panel del contacto, bajo su nombre, sale el botón «Convertirlo en prospecto» si aún no tiene organización (abre la misma ventana). Ya ligado, ahí sale el nombre de su organización; al pulsarlo abre su página.

### Cambiar la etapa
1. En la página de la organización pulsa «Convertir a cliente» o «Regresar a prospecto».
2. Pide confirmarlo («Sí, convertir» o «Sí, regresar»). Solo cambia la etapa; queda en la Bitácora con quién lo hizo.

### Agregar o quitar contactos
1. En la página de la organización, en «Ligar un contacto», busca y elige al contacto. Solo se puede ligar uno que no tenga organización; si ya es de otra, te avisa que uses «Cambiar de organización» en su ficha.
2. Para quitarlo pulsa la «x» («Quitar de la organización») junto a su nombre. Lo suyo que ya está en la organización se queda ahí.
3. Desde la ficha del contacto también puedes usar «Quitar de la organización» en el bloque «Organización».

### Contacto principal
1. En la pestaña «Contactos», junto a cada contacto sale «Hacer principal»; púlsalo y queda marcado «Principal» (vuelve a pulsarlo para quitarlo).
2. El contacto principal recibe los avisos de lo que es de la empresa y no tiene contacto (equipo listo, renovaciones, encuestas, recordatorios). Si no hay principal, se le avisa al contacto que platicó más reciente; si la organización no tiene contactos, no se avisa.

### Lo de la empresa: equipos, contratos y casos sin contacto
1. Lo que das de alta desde la organización es de la empresa y puede no tener contacto; lo que das de alta desde un contacto queda con él y con su organización.
2. «Servicio» › «Equipos»: «Nuevo equipo» con «Contacto»: uno de sus contactos o «Sin contacto (de la empresa)». Con el lápiz se edita y se cambia o quita el contacto. Ahí mismo salen sus mantenimientos.
3. «Ventas» › «Contratos»: «Nuevo contrato» con el mismo «Contacto» (o sin contacto); al editarlo también se cambia.
4. «Servicio» › «Casos» › «Nuevo caso» y «Ventas» › «Oportunidades» › «Nueva oportunidad»: la ventana llega con la organización puesta; el contacto es opcional. Sin contacto, el caso es de la organización (no interno) y en el caso sale «Ligar contacto» para ponérselo después (solo uno de la organización).
5. En la organización se ve y se edita todo (lo de sus contactos y lo de la empresa); en la ficha de un contacto solo lo suyo.
6. Un contacto con historia del negocio (conversaciones, casos, tareas, cotizaciones, contratos, equipos, cobranza…) no se deja borrar: el aviso dice lo que tiene. Si es un duplicado, «Fusionar contacto» pasa todo al otro. Ver [[contacts]].

### Cambiar a un contacto de organización
1. En la ficha del contacto, bloque «Organización», pulsa «Cambiar de organización».
2. «1. ¿A qué organización se va?»: elige la nueva, o «A ninguna (se queda sin organización)».
3. «2. ¿Pasar también lo suyo?»: te dice cuántas oportunidades y casos, cotizaciones, contratos, equipos, mantenimientos y tareas tiene. Elige «Sí, pasar todo a la nueva» (estaba en la equivocada) o «No, que todo se quede» (se cambió de empresa).
4. Si se queda: en «3. ¿Quién queda … en lugar de …?» elige un contacto o «+ Dar de alta uno nuevo» (Nombre, Correo, Teléfono). Esa persona queda como contacto de lo que sigue vivo (casos y oportunidades abiertos, cotizaciones sin decidir, contratos, mantenimientos); los equipos se quedan en la empresa sin contacto, y lo cerrado se queda con quien lo atendió.
5. Pulsa «Cambiar de organización».

### Agrupar los contactos que ya tenías
1. En Clientes › Organizaciones pulsa «Agrupar contactos existentes».
2. Propone organizaciones para los contactos sin organización: «Por el dominio de su correo» (no los de correo gratuito) o «Cliente sin empresa (tiene contrato u oportunidad ganada)» (como Público en general). Si la organización «ya existe», se ligan a ella.
3. Quita o corrige lo que no quieras y pulsa «Aplicar». Nada cambia antes. Si no hay nada que proponer, te lo dice.

### Exportar e importar (CSV)
1. «Exportar» (arriba, junto a «Plantilla CSV» e «Importar») baja las organizaciones de la pestaña y búsqueda que tengas (Todas, Prospectos o Clientes) con todas sus columnas. «Plantilla CSV» baja solo los títulos de las columnas.
2. Corrige o llena en Excel, guárdalo como CSV UTF-8 y súbelo con «Importar». Son las mismas columnas en los dos sentidos: id, nombre, clave, tipo (empresa o publico_en_general), etapa (prospecto o cliente), estatus (activo, credito_suspendido, ventas_suspendidas, moroso, baja), fecha_suspension, motivo_suspension, razon_social, rfc, tipo_cliente, calificacion, giro, origen, zona, telefono, correo, correo_facturas, sitio_web, dominio_correo, el domicilio principal por partes (calle, num_exterior, num_interior, colonia, poblacion, codigo_postal, ciudad, estado, pais), responsable (su correo), respetar_vendedor, cobrador, condicion_pago, moneda (clave, como MXN), limite_credito, uso_cfdi, forma_pago_sat, cobra_impuestos, retiene_impuestos (si/no), notas y contactos (correos o teléfonos separados por «;»).
3. Con «id» se actualiza esa organización; sin «id» se busca por RFC o nombre y, si no existe, se crea (como prospecto, salvo que «etapa» diga cliente). Lo vacío deja lo que ya tenía.
4. Tipo de cliente, calificación, giro, origen, zona y cobrador van por nombre: si no existe en el catálogo, se crea. La condición de pago y la moneda deben existir. La ciudad se busca en su estado (por nombre o abreviatura) y, si no existe, se da de alta; el estado debe existir. Solo se toca el domicilio principal, no los consignatarios.
5. Al terminar te dice cuántas nuevas y cuántas actualizadas, y cada renglón con error y por qué; los renglones buenos se guardan.

### Uso interno
- Las organizaciones que son tu empresa (sucursales, áreas) llevan la etiqueta «Uso interno» en la lista, en su ficha y en sus casos. Se marcan en Ajustes › Tu empresa › «Uso interno» (no aquí). Ver [[tu_empresa]].

### Obligaciones y documentos del cliente
- Con el módulo «Despacho contable» prendido (Ajustes › Tu empresa › Módulos), la página muestra la pestaña «Obligaciones» con «Obligaciones y documentos»: qué obligaciones se le atienden (con su responsable) y qué documentos nos manda cada mes o una vez. Detalle en la guía [[obligaciones]].
- En «Obligaciones › Vencimientos»: su e.firma, su CSD y lo que se le vence (poder notarial, licencia…), con avisos antes de que venza. Detalle en la guía [[obligaciones]].
- En «Obligaciones › Pagos del cliente»: lo que tiene que pagar (con su fecha límite y su línea de captura o archivo), que el cliente paga en su portal subiendo su comprobante. Detalle en la guía [[pagos_clientes]].

### Un contacto que trabaja con varias organizaciones
Una persona puede trabajar con varias empresas (un contador, alguien de compras que atiende a varios clientes, el dueño de dos negocios). Su organización principal sigue siendo una, y además:
1. En la página del contacto, debajo de su organización, en «También trabaja con» pulsa «+ Agregar otra organización», búscala y escribe su papel (contador, compras, dueño…); «Agregar». El papel se cambia en su renglón y ✕ la quita (su organización principal no cambia).
2. En la ficha de cada organización, en «Contactos», sale con la marca «También trabaja aquí · su papel». Desde ahí ✕ solo quita la relación.
3. Al crear un caso, una cotización, un contrato, un equipo o una tarea para esa persona, eliges de cuál de sus organizaciones es: debajo del contacto salen sus otras organizaciones («También trabaja con: Beta (contadora)») para cambiar con un clic. Elegir una organización con la que también trabaja no quita al contacto.
4. Los agentes de IA y Dali lo saben: si no queda claro de cuál empresa habla, el agente le pregunta una vez.
Si una de esas organizaciones pasa a ser su principal, sale sola de «También trabaja con».

## Dudas frecuentes
- ¿Un contacto puede estar en varias organizaciones? Sí: una principal y las demás en «También trabaja con», con su papel.
- ¿Dónde pongo la tarifa por hora de un cliente? Editar la organización › pestaña «Administración» › «Tarifa por hora» (vacía usa la de la cuenta). Al ponerla, «Horas por cobrar» aparece en Ventas. Ver [[horas_cobrables]].
- ¿Y el campo «Empresa» del contacto? Ya no se usa: la empresa del contacto es su organización, y {{empresa}} en campañas y agentes es el nombre de la organización. Los agentes de prospectos y el vendedor de campaña, cuando el cliente dice su empresa, la ligan a su organización (si no existe, la crean como prospecto).
- ¿Pasan solas a prospecto o a cliente? Sí, con las reglas de Ajustes › Casos y etapas › Parámetros de ventas › «Prospectos y clientes automáticos». A prospecto: «Al crear una oportunidad (incluye «Convertido» en el Embudo de contactos)» y «Al enviar una cotización»; si el contacto no tiene organización, se le crea. A cliente: «Al ganar una oportunidad», «Al dar de alta un contrato» y «Al aceptarse una cotización». Vienen encendidas la de oportunidad, la de ganar y la de contrato; las de cotización vienen apagadas. Nunca la regresan a prospecto y queda en la Bitácora con el motivo.
- ¿Si elimino la organización? Sus contactos se quedan, solo sin organización. El ícono de eliminar (junto a «Editar») solo aparece a quien puede editar en Clientes y además tiene el permiso «Borrar» (por omisión, el Administrador).
- ¿Dos con el mismo RFC? No se puede.
- ¿Y las organizaciones de CRM Zeus? Ya viven aquí, con los mismos campos (clave, estatus, tipo de cliente, cobrador, datos fiscales, domicilios y consignatarios); la pantalla vieja de organizaciones de CRM Zeus ya no sale en el menú.

## Quién puede
Con Clientes en «Todo» o «Solo lo suyo» se crean, editan, importan, agrupan y cambian de etapa (los botones «Agrupar contactos existentes», «Exportar», «Plantilla CSV», «Importar», «Nueva organización», «Convertir a cliente» / «Regresar a prospecto», «Editar» y «Ligar un contacto» solo salen así); con «Solo lo suyo» ves las que tienes a tu cargo y las de tus contactos. «Ve todo (sin cambiar)» solo consulta. Las reglas automáticas las cambia el Administrador.
