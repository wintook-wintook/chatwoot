import { chatFileLimit } from '../chatFileLimit';

// Tope por archivo en conversaciones (2026-12-16): el de la cuenta, salvo que el canal acepte menos.
describe('chatFileLimit', () => {
  it('sin tope en la cuenta son 16 MB', () => {
    expect(chatFileLimit({ type: 'application/pdf' }).mb).toBe(16);
  });

  it('con 50 MB en la cuenta: un PDF por WhatsApp sí, un video o una imagen no', () => {
    const base = { accountMb: 50, channel: 'whatsapp' };
    expect(chatFileLimit({ ...base, type: 'application/pdf' })).toEqual({
      mb: 50,
      channel: null,
      kind: 'document',
    });
    expect(chatFileLimit({ ...base, type: 'video/mp4' }).mb).toBe(16);
    expect(chatFileLimit({ ...base, type: 'image/png' })).toEqual({
      mb: 5,
      channel: 'whatsapp',
      kind: 'image',
    });
  });

  it('el correo topa en 25 MB y la nota privada solo usa el de la cuenta', () => {
    expect(
      chatFileLimit({
        accountMb: 50,
        channel: 'email',
        type: 'application/pdf',
      }).mb
    ).toBe(25);
    expect(
      chatFileLimit({
        accountMb: 50,
        channel: 'whatsapp',
        type: 'image/png',
        isNote: true,
      }).mb
    ).toBe(50);
  });
});
