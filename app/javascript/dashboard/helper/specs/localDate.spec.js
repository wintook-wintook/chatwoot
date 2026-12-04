import { localDateISO } from '../localDate';

// La fecha es la del navegador, no la de UTC: en México, después de las 18:00, UTC ya es «mañana».
describe('localDateISO', () => {
  afterEach(() => vi.useRealTimers());

  it('a las 23:30 del 3 de diciembre (hora local) sigue siendo el 3', () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date(2026, 11, 3, 23, 30));
    expect(localDateISO()).toBe('2026-12-03');
  });

  it('con una fecha dada, rellena mes y día', () => {
    expect(localDateISO(new Date(2026, 0, 5, 0, 1))).toBe('2026-01-05');
  });
});
