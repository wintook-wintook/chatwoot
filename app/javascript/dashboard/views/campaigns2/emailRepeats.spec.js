import { repeats, sourceOf, subjectOf } from './emailRepeats';

const emails = [
  { body: 'Uno' },
  { repeat: true, subject: '¿Lo viste?' },
  { repeat: true },
  { body: 'Cuatro' },
];

describe('emailRepeats', () => {
  it('el que repite sale como el primero hacia atrás que no repite', () => {
    expect([1, 2, 3, 4].map(n => sourceOf(emails, n, 'offer'))).toEqual([
      1, 1, 1, 4,
    ]);
  });

  it('el asunto: el suyo, el del que repite o el de la campaña', () => {
    expect(
      [1, 2, 3, 4].map(n => subjectOf(emails, n, 'offer', 'Promo'))
    ).toEqual(['Promo', '¿Lo viste?', '¿Lo viste?', 'Promo']);
  });

  it('solo en Ofrecer, y el primero nunca', () => {
    expect(repeats(emails, 2, 'invite')).toBe(false);
    expect(repeats([{ repeat: true }], 1, 'offer')).toBe(false);
  });
});
