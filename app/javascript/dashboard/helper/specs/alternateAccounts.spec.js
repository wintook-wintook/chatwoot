import {
  alternateBlockedRoute,
  groupAccounts,
  isAlternate,
  markEntered,
} from '../alternateAccounts';

const user = {
  accounts: [
    { id: 9, name: 'Otra' },
    { id: 20, name: 'Demo', parent_account_id: 1 },
    { id: 1, name: 'Principal' },
  ],
};

describe('cuentas alternas', () => {
  beforeEach(() => window.sessionStorage.clear());

  it('pone cada alterna debajo de su principal', () => {
    const rows = groupAccounts(user.accounts);
    expect(rows.map(row => row.id)).toEqual([9, 1, 20]);
    expect(rows[2].alternate).toBe(true);
    expect(rows[1].alternate).toBe(false);
  });

  it('una liga directa a la alterna regresa a la principal', () => {
    expect(isAlternate(user, 20)).toBe(true);
    expect(alternateBlockedRoute(user, 20)).toBe('accounts/1/dashboard');
    expect(alternateBlockedRoute(user, 1)).toBeNull();
  });

  it('entrando desde el selector ya no la regresa', () => {
    markEntered(20);
    expect(alternateBlockedRoute(user, 20)).toBeNull();
  });
});
