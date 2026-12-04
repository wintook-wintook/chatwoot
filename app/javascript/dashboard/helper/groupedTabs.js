// Pestañas por área con sus partes (sub-pestañas), como el menú: la ficha del contacto y la de la organización
// (2026-12-01). En la dirección: ?tab=área&sub=parte; ?tab= con una parte (ligas de antes) abre su área.
//   groups: [{ key: 'sales', subs: ['quotes', 'contracts'] }, { key: 'notes', subs: [] }]

// Solo las partes permitidas; un área que tenía partes y se quedó sin ninguna no sale.
export const visibleGroups = (groups, allowed = () => true) =>
  groups
    .map(group => ({ ...group, subs: group.subs.filter(allowed) }))
    .filter(
      (group, index) => !groups[index].subs.length || group.subs.length > 0
    );

export const activeGroupFor = (groups, query = {}) =>
  groups.find(g => g.key === query.tab) ||
  groups.find(g => g.subs.includes(query.tab)) ||
  groups[0];

// Lo que se ve: la parte elegida del área (o el área, si no tiene partes).
export const activeTabFor = (group, query = {}) => {
  const { subs, key } = group;
  if (!subs.length) return key;
  if (subs.includes(query.sub)) return query.sub;
  return subs.includes(query.tab) ? query.tab : subs[0];
};

// La dirección para abrir un área o una parte (sin la parte de antes).
export const queryFor = (groups, key, query = {}) => {
  const { sub: _sub, ...rest } = query;
  const group = groups.find(g => g.subs.includes(key));
  return group ? { ...rest, tab: group.key, sub: key } : { ...rest, tab: key };
};
