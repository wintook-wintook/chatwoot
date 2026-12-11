---
key: dashboard_clientes
title: Dashboard de clientes
areas: [clients]
keywords: [dashboard de clientes, tablero de clientes, prospectos hoy, clientes hoy, prospectos nuevos, clientes nuevos, conversion, conversion a cliente, tasa de conversion, dias de prospecto a cliente, cuanto tardan en comprar, llegadas por mes, informe de clientes, cuantos clientes tengo, cuantos prospectos]
pages: [reports, organizations, clients_dashboard, organization, commercial_settings]
sources:
  - app/javascript/dashboard/views/organizations/OrganizationsDashboard.vue
  - app/services/organizations/metrics.rb
  - app/controllers/api/v1/accounts/organizations_controller.rb
reviewed: 2026-12-09
---
## Para qué sirve
Muestra tus prospectos y clientes: cuántos hay hoy, cuántos llegaron en el periodo, qué porcentaje de prospectos ya compró y cuántos días tardan en pasar de prospecto a cliente. Cuenta organizaciones (no contactos sueltos).

## Dónde está
Informes › Dashboard de clientes ([[clients_dashboard]]), después de Rentabilidad en el menú de Informes.

## Cómo se hace
### Ver el tablero
1. Entra a Informes › Dashboard de clientes.
2. Elige el periodo arriba a la derecha: «Últimos 3 meses», «Últimos 6 meses» (el que sale primero) o «Últimos 12 meses». El periodo empieza el día 1 del mes más viejo y cuenta el mes en curso hasta hoy.
3. Lee los seis cuadros y, abajo, «Llegadas por mes».

### Qué dice cada cuadro
1. «Prospectos hoy» y «Clientes hoy»: cuántas organizaciones están hoy en cada etapa.
2. «Prospectos nuevos»: las organizaciones que se dieron de alta en el periodo (toda organización nace con su fecha de prospecto, aunque se haya creado ya como cliente).
3. «Clientes nuevos»: las que se hicieron clientes por primera vez en el periodo.
4. «Conversión a cliente»: de las que entraron como prospecto en el periodo, qué porcentaje ya es cliente.
5. «Días de prospecto a cliente»: el promedio de días entre que fue prospecto y se hizo cliente, de las que pasaron a cliente en el periodo. Si no hay ninguna sale «—».
6. «Llegadas por mes»: una barra por mes con los prospectos nuevos y los clientes nuevos.

## Dudas frecuentes
- ¿De dónde salen las fechas? De la página de cada organización: «Prospecto desde» (cuando se dio de alta) y «Cliente desde» (la primera vez que se marcó como cliente). Si una organización regresa a prospecto, conserva su fecha de «Cliente desde».
- ¿Cuenta los cambios automáticos? Sí: si las reglas de Ajustes › Casos y etapas › Parámetros de ventas ([[commercial_settings]]) la pasan a prospecto o a cliente, cuenta igual que a mano.
- Mis números no cuadran con los de mi jefe. Cada quien ve solo las organizaciones que su rol le deja ver: con «Solo lo suyo» en Clientes, solo las que tienes a tu cargo y las de tus contactos.
- Para ver la lista de cada etapa ve a Clientes › Organizaciones ([[organizations]]) (pestañas Prospectos y Clientes).

## Quién puede
Hace falta entrar a Informes (para ver la opción en el menú) y a Clientes (los números salen de las organizaciones). Si tu rol no entra a Clientes, el tablero no carga y sale un aviso de error: por eso el rol Consulta, que por omisión solo tiene Informes, no lo ve. Quien tiene Clientes en «Todo» o «Ve todo (sin cambiar)» ve toda la empresa.
