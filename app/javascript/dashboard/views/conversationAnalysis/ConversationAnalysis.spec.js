import { periodRange } from './ConversationAnalysis.vue';

// Informes › Análisis de conversaciones: el período elegido en segundos (epoch).
describe('periodRange', () => {
  const now = new Date(2026, 10, 30, 12, 0, 0); // 30 nov 2026, 12:00
  const sec = d => Math.floor(d / 1000);

  it('últimos 7 y 30 días hasta ahora', () => {
    expect(periodRange('7d', now)).toEqual([sec(now) - 7 * 86400, sec(now)]);
    expect(periodRange('30d', now)).toEqual([sec(now) - 30 * 86400, sec(now)]);
  });

  it('este mes y el mes pasado completo', () => {
    expect(periodRange('month', now)).toEqual([
      sec(new Date(2026, 10, 1)),
      sec(now),
    ]);
    expect(periodRange('last_month', now)).toEqual([
      sec(new Date(2026, 9, 1)),
      sec(new Date(2026, 10, 1)),
    ]);
  });
});
