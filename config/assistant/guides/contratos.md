---
key: contratos
title: Contratos (servicios recurrentes)
areas: [clients, sales]
keywords: [renovaciones, aviso de renovacion, dias de aviso, oportunidad de renovacion, cotizacion de renovacion, vence este mes, que vence este mes, lo incluido, horas incluidas, bolsa de horas, saldo de la poliza, cuantas horas le quedan, visitas incluidas, casos incluidos, poliza agotada, aviso al 80, recordar vencimiento, recordatorio de pago, avisar que vence, contrato, estado del contrato, al corriente, terminado, suspendido, fin del plazo, equipo ligado, datos propios, monto, ver montos, contratos, nuevo contrato, servicio recurrente, iguala, monitoreo, licencia, poliza, membresia, renovar, renovacion automatica, se renueva solo, plazo, proximo cobro, registrar pago, pago vencido, por renovar, suspender, cancelar contrato, reactivar, precio especial, tipo de contrato, importar contratos, csv]
pages: [contracts, contact, organization, catalog, contract_types, commercial_settings]
sources:
  - app/javascript/dashboard/views/contracts/*.vue
  - app/javascript/dashboard/views/contracts/*.js
  - app/javascript/dashboard/routes/dashboard/contacts/components/ContactContractsTab.vue
  - app/javascript/dashboard/i18n/locale/es/contracts.json
  - app/controllers/api/v1/accounts/contracts_controller.rb
  - app/controllers/api/v1/accounts/contract_types_controller.rb
  - app/models/contract.rb
  - app/services/contracts/csv_import.rb
  - app/services/contracts/renewals.rb
  - app/services/contracts/included.rb
  - app/models/contract_type.rb
reviewed: 2026-12-07
---
## Para qué sirve
Un contrato es lo que un cliente paga o renueva cada cierto tiempo: monitoreos, igualas, licencias, pólizas, membresías… Lleva cuánto se cobra, cada cuánto, el próximo cobro y el plazo.

## Dónde está
- Clientes › Contratos: todos, con pestañas por estado («Todos», «Al corriente», «Por renovar», «Pago vencido», «Terminado», «Suspendido», «Cancelado»), el buscador «Buscar por cliente o concepto» y el filtro «Todos los tipos» (o un tipo).
- Columnas: «Cliente» (púlsalo para abrir su ficha), «Concepto», «Monto», «Próximo cobro», «Fin del plazo» («Sin plazo» si no tiene), «Estado», «Responsable» y el menú «⋯».
- En la ficha del contacto y en la página de la organización: pestaña «Ventas» › «Contratos».
- Los tipos se dan de alta en Catálogos › Tipos de contrato (grupo Ventas).
- Contratos, renovaciones y lo incluido en la póliza vienen para todas las cuentas: no son un módulo.

## Cómo se hace
### Crear un contrato
1. Pulsa «Nuevo contrato» en Clientes › Contratos, en la ficha del contacto › Ventas › «Contratos» o en la página de la organización › Ventas › «Contratos».
2. Elige el cliente: «Organización (opcional)» y «Contacto» (desde la ficha ya viene puesto y no se pregunta). Desde la organización eliges su «Contacto» o «Sin contacto (de la empresa)»: el contrato es de la empresa.
3. Elige el «Tipo de contrato»: se llenan solos cada cuánto se cobra, el plazo y si se renueva solo (los puedes cambiar). Si no hay tipos te dice «Primero da de alta un tipo de contrato en Catálogos › Tipos de contrato.».
4. Si quieres, elige un producto en «Del catálogo (opcional)» y escribe el «Concepto» (ej. Monitoreo 24/7). El cliente (contacto u organización), el tipo y el concepto son obligatorios.
5. «Cantidad», «Precio por periodo» y «Moneda».
6. «Se cobra cada» (número y días, semanas, meses o años), «Inicio» y «Próximo cobro» (vacío = el día de inicio).
7. «Plazo (meses)» (vacío = sin plazo), la casilla «Se renueva solo al terminar el plazo», «Equipo ligado (opcional)», «Responsable» (o «Sin responsable»), los «Datos de …» propios del tipo y «Notas».
8. Pulsa «Guardar». Al editar sale también «Estado»: Activo, Suspendido o Cancelado; si es de una organización, también cambias o quitas su «Contacto».
- Un contrato sin contacto: su renovación, sus avisos y su campaña de renovación van al contacto principal de la organización (ver [[organizaciones]]).

### Precio del catálogo o precio especial
1. Al elegir un producto se marca «Usar el precio del producto»: si el precio cambia en Catálogos › Productos y servicios, el contrato se actualiza solo. El precio del producto es el de su lista predeterminada («Precio de lista»).
2. Desmárcala para darle a este cliente un precio especial.

### Registrar el pago, renovar y demás
1. En el contrato pulsa «⋯» (Acciones).
2. «Registrar pago» (solo si está activo): el próximo cobro avanza un periodo.
3. «Renovar»: le suma otro plazo igual (solo si tiene plazo y no está cancelado).
4. «Suspender» (si está activo), «Reactivar» (si está suspendido o cancelado), «Cancelar contrato» (pide «¿Por qué se cancela? (opcional)») y «Editar».
5. En la ficha del contacto › Ventas › «Contratos», cada contrato muestra su próximo cobro, su plazo, el equipo y, si se canceló, la fecha y el motivo.

### Importar varios
1. Pulsa «Plantilla» para bajar las columnas y llénala (en Excel: Guardar como › CSV UTF-8).
2. Columnas: id, contacto, tipo, concepto, clave_catalogo, cantidad, precio, moneda, cada, periodo (día, semana, mes o año), inicio, proximo_cobro, plazo_meses, renovacion_automatica, responsable, notas y organizacion (RFC o nombre; vacía, toma la del contacto). Los datos propios del tipo van en columnas extra con su nombre. Fechas AAAA-MM-DD o DD/MM/AAAA.
3. Súbela con «Importar». El cliente se busca por correo o teléfono y el tipo por su nombre; si no existe, esa fila se reporta con su número y no se crea.
4. Con la columna «id» se actualiza ese contrato en vez de crear otro.

### Renovaciones automáticas
Viene para todas las cuentas («Renovaciones» es de base).
1. En Catálogos › Tipos de contrato abre el tipo. En «Renovaciones» pon los «Días de aviso antes del fin (separados por coma)» (por omisión 60, 30, 7).
2. Elige qué pasa: «Crear una tarea al responsable en cada aviso», «Crear la oportunidad de renovación con su cotización» y «Mandarle la cotización al cliente por su conversación».
3. Cada mañana, a los contratos activos con plazo que ya entran en un día de aviso: en el primer aviso se crea la oportunidad «Renovación: …» con su cotización (el producto del contrato con su precio de hoy y la cantidad; sin producto, el concepto y el precio del contrato) y se le manda al cliente por su conversación más reciente. En cada aviso le queda una tarea al «Responsable» (si no hay, al responsable del contacto o a un administrador).
4. Cuando el cliente acepta la cotización (queda «Ganada»), el contrato se renueva solo: un plazo más. Si tenía precio especial y la cotización tiene un solo concepto, toma ese precio.
5. En Clientes › Contratos, el botón «Vence este mes: N · $» filtra los que terminan su plazo este mes y dice cuánto suman. En cada contrato sale qué se hizo: «Renovación: ya se avisó al responsable», «cotización lista para mandar», «cotización enviada al cliente» o «Renovado con su cotización».
6. No se repite: cada día de aviso se usa una vez por plazo; al renovarse empieza de cero.

### Lo incluido en la póliza (horas, casos o visitas)
Viene para todas las cuentas (es de base).
1. En el tipo de contrato, en «Lo incluido en la póliza»: «Qué incluye» (horas, casos o visitas), «Cuánto» y «Por» (mes o año). Cada contrato de ese tipo lo trae; en el contrato puedes ponerle otro o dejar «Lo de su tipo».
2. Se descuenta solo con lo que se le trabaja al cliente (sus casos y los de su organización): las horas del tiempo dedicado (menos lo marcado como cobrable o interno), los casos de servicio que abre en el periodo, o las visitas hechas de sus órdenes. El periodo anual corre desde el aniversario del contrato.
3. El saldo se ve en la lista de contratos («Le quedan 6 de 10 h de su póliza») y arriba del detalle de cada caso del cliente (ámbar al 80 %, rojo si ya se pasó).
4. Al 80 % y al 100 % le queda una tarea al responsable («Póliza al 80 %…», «Póliza agotada…»), una vez por periodo. Lo que se pase se cobra aparte.
5. El agente de Atención a clientes contesta «¿cuántas horas me quedan?» con el saldo de sus contratos. Ver [[agentes_atencion_clientes]].

### Recordarle al cliente que le vence
Con una campaña con IA de tipo «Recordar o renovar» (Campañas › Agregar campaña): eliges de qué tipo de contrato (o todos) y cuántos días antes de que venza se le escribe (por omisión 7, 1 y el día). Toma la fecha del «Próximo cobro» de cada contrato; la campaña queda prendida y cada mañana entran los que ya les toca. La IA sabe qué le vence, cuándo y cuánto. Si dice que ya pagó, le queda una tarea al «Responsable» del contrato para verificarlo; el pago se registra aquí. Ver [[campanas_vender_citas]].

## Dudas frecuentes
- ¿Qué significan los estados? «Al corriente»; «Por renovar» (el plazo termina dentro del mayor día de aviso de su tipo; 60 días si no se configuró); «Pago vencido» (ya pasó el próximo cobro); «Terminado» (se acabó el plazo y no se renueva solo); «Suspendido»; «Cancelado».
- ¿Cómo funciona «Se renueva solo»? El plazo se alarga cuando, al registrar un pago, el próximo cobro queda después del fin del plazo. No se renueva solo por la fecha: mientras tanto sale «Por renovar»; puedes usar «Renovar».
- ¿Cuánto es el monto? Cantidad por precio por periodo.
- ¿El contrato hace cliente a la organización? Sí, si está encendida la regla «Al dar de alta un contrato» (viene encendida).
- ¿Cómo doy de alta un tipo? En Catálogos › Tipos de contrato › «Nuevo tipo»: nombre, color, cada cuánto se cobra, plazo por omisión, si se renueva solo y sus «Datos propios» (texto, número o fecha).

## Quién puede
Se ven con acceso a Clientes o a Ventas; se crean y cambian con «Todo» o «Solo lo suyo» en cualquiera de las dos (con «Solo lo suyo», los de tus contactos). Sin eso no salen «Plantilla», «Importar», «Nuevo contrato» ni el menú «⋯». El «Monto», el «Precio por periodo» y la «Moneda» solo los ve y los cambia quien tiene «Ver montos». Los tipos de contrato los da de alta el Administrador.
