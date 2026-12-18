// Cuentas alternas (2026-12-18): cuentas de práctica o demo que dependen de una principal.
// Solo se entra desde el selector de empresa, escogiendo el rol: una liga directa o abrirla en otra pestaña
// regresa a la principal. La marca de «entró desde el selector» vive en la pestaña (sessionStorage).
const ENTRY_KEY = 'kontrolya_alternate_entry';

const storage = () => {
  try {
    return window.sessionStorage;
  } catch (e) {
    return null;
  }
};

export const findAccount = (user, accountId) =>
  ((user && user.accounts) || []).find(
    account => account.id === Number(accountId)
  );

export const parentOf = (user, accountId) => {
  const account = findAccount(user, accountId);
  return account && account.parent_account_id
    ? account.parent_account_id
    : null;
};

export const isAlternate = (user, accountId) => !!parentOf(user, accountId);

export const markEntered = accountId => {
  const store = storage();
  if (store) store.setItem(`${ENTRY_KEY}_${accountId}`, '1');
};

export const hasEntered = accountId => {
  const store = storage();
  return !!(store && store.getItem(`${ENTRY_KEY}_${accountId}`));
};

// La ruta a la que se manda si abrió una alterna sin pasar por el selector; null si puede seguir.
export const alternateBlockedRoute = (user, accountId) => {
  const parentId = parentOf(user, accountId);
  if (!parentId || hasEntered(accountId)) return null;
  return `accounts/${parentId}/dashboard`;
};

// Las cuentas del selector: cada principal con sus alternas debajo (las que no tienen su principal en la lista
// van al final, también marcadas).
export const groupAccounts = (accounts = []) => {
  const ids = accounts.map(account => account.id);
  const result = [];
  accounts
    .filter(
      account =>
        !account.parent_account_id || !ids.includes(account.parent_account_id)
    )
    .forEach(account => {
      result.push({ ...account, alternate: !!account.parent_account_id });
      accounts
        .filter(child => child.parent_account_id === account.id)
        .forEach(child => result.push({ ...child, alternate: true }));
    });
  return result;
};
