import TravelExpenses from './TravelExpenses.vue';

// Ventas › Control de viáticos: pestañas según el permiso y los textos de cada renglón.
describe('TravelExpenses', () => {
  const { tabs, pending } = TravelExpenses.computed;
  const { tabLabel, categoryLine, statusLine } = TravelExpenses.methods;
  const t = key => key;

  it('el vendedor solo ve Registro; quien aprueba ve todo', () => {
    expect(tabs.call({ canApprove: false, canCapture: false })).toEqual([
      'registro',
    ]);
    expect(tabs.call({ canApprove: false, canCapture: true })).toEqual([
      'registro',
      'reportes',
    ]);
    expect(tabs.call({ canApprove: true, canCapture: true })).toEqual([
      'registro',
      'revisar',
      'reembolsos',
      'reportes',
    ]);
  });

  it('cuenta lo pendiente en la pestaña y arma los renglones', () => {
    const vm = {
      t,
      pending: pending.call({
        expenses: [{ status: 'pending' }, { status: 'approved' }],
      }),
    };
    expect(tabLabel.call(vm, 'revisar')).toBe('TABS.revisar (1)');
    expect(categoryLine.call({ t }, { category: 'fuel', invoice: true })).toBe(
      'CATEGORIES.fuel · INVOICE'
    );
    expect(statusLine.call({ t }, { status: 'approved', advance_id: 3 })).toBe(
      'STATUS.approved · WITH_ADVANCE'
    );
  });
});
