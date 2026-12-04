import { todayISO, WEEKDAYS, NO_SALE_REASONS } from './helpers';

describe('routeSales helpers', () => {
  it('fecha de hoy en formato YYYY-MM-DD y la semana de lunes a domingo', () => {
    expect(todayISO()).toMatch(/^\d{4}-\d{2}-\d{2}$/);
    expect(WEEKDAYS).toEqual([1, 2, 3, 4, 5, 6, 0]);
    expect(NO_SALE_REASONS).toContain('has_stock');
  });
});
