---
key: responsable_fijo
title: Responsable fijo del contacto
areas: [clients]
keywords: [responsable fijo, responsable, dueno, dueno del cliente, ejecutivo de cuenta, vendedor asignado, asignar contacto, siempre le llega, sus conversaciones, casos nuevos, reglas de asignacion, reasignar, responsable de la organizacion, heredar, sin responsable fijo, asignar a otra persona, vendedor, vendedor responsable, no es miembro de la bandeja, no esta en la bandeja, reglas normales, aviso amarillo, agregar a la bandeja]
pages: [contact, organization, contacts, organizations]
sources:
  - app/javascript/dashboard/routes/dashboard/conversation/contact/ContactOwnerField.vue
  - app/controllers/api/v1/accounts/contacts/owners_controller.rb
  - app/models/concerns/contact_owner_assignment.rb
  - app/javascript/dashboard/views/organizations/OrganizationForm.vue
  - app/services/access/grant.rb
reviewed: 2026-12-17
---
## Para qué sirve
El responsable fijo es la persona que atiende siempre a un contacto. Sus conversaciones y sus casos nuevos le llegan a ella, por encima de la asignación por turnos, las automatizaciones, las reglas de asignación y los Agentes IA.

## Dónde está
- En la ficha del contacto (Clientes › Contactos, [[contacts]]), arriba, en «Responsable fijo» (al pasar el mouse explica: «Sus conversaciones y casos nuevos van siempre con esta persona, sin importar las reglas de asignación.»).
- En la organización, en su campo «Vendedor (responsable)», pestaña «General» del formulario (al crearla o con «Editar»). También sale como «Responsable» en la columna de Clientes › Organizaciones ([[organizations]]) y en los «Datos» de su página.

## Cómo se hace
### Ponerle responsable fijo a un contacto
1. Abre la ficha del contacto (Clientes › Contactos y pulsa su nombre).
2. En «Responsable fijo» elige a la persona. Para quitarlo elige «Sin responsable fijo».
3. Se guarda solo («Responsable fijo actualizado»).
4. Si debajo sale en amarillo «… no es miembro de la bandeja …», revisa el siguiente apartado.

### Se pone solo al crear un contacto
Si tu rol tiene Clientes en «Solo lo suyo» (Vendedor, Técnico, Distribuidor), el contacto que creas (en Clientes, en una conversación o con Dali) queda contigo como responsable fijo. Así lo sigues viendo y sus conversaciones te llegan. Con Clientes en «Todo» no se pone nadie. Para pasarlo a otra persona se necesita «Asignar a otra persona» (Administrador o Supervisor).

### Ponerlo para toda una organización
1. Abre la organización en Clientes › Organizaciones y pulsa «Editar».
2. En la pestaña «General», elige el «Vendedor (responsable)» (o «Sin responsable») y pulsa «Guardar».
3. Sus contactos que no tienen responsable fijo propio usan este. El propio del contacto gana sobre el de la organización.

### El aviso «… no es miembro de la bandeja …»
Sale en la ficha del contacto, debajo de «Responsable fijo», cuando el contacto escribe por una bandeja de la que el responsable no es miembro. Por ejemplo: «Ana no es miembro de la bandeja Ventas WhatsApp: lo que llegue por ahí no se le asigna. Agrégala a la bandeja si debe atenderlo».
- Qué significa: las conversaciones de ese contacto que lleguen por esa bandeja no van con el responsable fijo, porque no la vería. Ahí se asignan como cualquier otra conversación: por turnos, por las automatizaciones o por el Agente IA de la bandeja; si la bandeja no tiene ninguna regla, quedan sin asignar.
- En las bandejas donde sí es miembro, el responsable fijo funciona igual.
- Si el contacto no tiene responsable propio, el aviso habla del responsable de su organización.
- Para quitarlo, si esa persona debe atenderlo: un administrador la agrega en Ajustes › Bandejas de entrada › esa bandeja › Colaboradores. Desde entonces, las conversaciones de ese contacto que se abran o se reabran por ahí le llegan a ella.
- Si no le toca esa bandeja, déjalo así: es solo un aviso, no un error.

## Qué pasa con las conversaciones
- Cuando una conversación del contacto se abre (nueva o reabierta) se le asigna al responsable fijo, y queda una nota: «Asignada a … (responsable fijo del contacto)».
- Si algo automático la cambia de persona, regresa al responsable fijo.
- Si la conversación está pendiente porque la atiende un bot, no se toca; se asigna cuando pasa a abierta.
- Una persona sí puede reasignarla a mano en esa conversación (desde la conversación o en lote). La siguiente vez que se abra vuelve al responsable fijo.

## Qué pasa con los casos
- Un caso nuevo del contacto que se crea sin responsable queda con el responsable fijo, y las reglas de asignación de casos no lo cambian.
- Al crear un caso a mano para el contacto, el campo «Responsable» ya sale con su responsable fijo (el suyo o el de su organización). Si lo cambias, gana lo que elijas.
- Los casos que ya existían no cambian de responsable.

## Dudas frecuentes
- Antes el aviso decía «No está en …: ahí siguen las reglas normales». Es el mismo aviso del apartado anterior.
- En la ficha dice «Sin responsable fijo» y debajo «Aplica el de su organización …»: el contacto no tiene uno propio y usa el «Responsable» de su organización.
- No puedo cambiarlo, solo veo el nombre: tu rol no tiene «Asignar a otra persona». Si sale «No se pudo cambiar el responsable fijo», intenta de nuevo o revisa tu permiso.
- Al fusionar dos contactos, si el que se queda no tiene responsable fijo, toma el del que se elimina.
- ¿Y el Distribuidor? La organización que da de alta queda con él como «Vendedor (responsable)» y no puede cambiarlo (ver [[distribuidores]]).
- ¿Ver solo lo mío incluye a estos contactos? Sí: con «Solo lo suyo» en Clientes ves los contactos de los que eres responsable fijo y los de las organizaciones a tu cargo.

## Quién puede
Lo ve cualquiera que vea al contacto. Lo cambia quien tiene el permiso «Asignar a otra persona» (por omisión Administrador y Supervisor) y puede cambiar contactos en Clientes; los demás lo ven sin poder cambiarlo. El «Vendedor (responsable)» de una organización lo cambia quien puede editar la organización (Clientes en «Todo» o «Solo lo suyo»).
