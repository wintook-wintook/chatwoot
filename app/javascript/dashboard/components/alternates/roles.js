// Cuentas alternas: el nombre del rol (los mismos textos de Ajustes › Roles).
export const roleLabel = (t, key) =>
  key ? t(`ACCESS_ROLES.ROLES.${String(key).toUpperCase()}`) : '';

export const roleHint = (t, key) => {
  const hint = `ACCESS_ROLES.ROLE_HINTS.${String(key).toUpperCase()}`;
  return key === 'administrator' ? t('ACCESS_ROLES.ADMIN_NOTE') : t(hint);
};
