// Tope por archivo en conversaciones (2026-12-16; el servidor lo cumple en UploadRules). El de la cuenta lo pone el
// Súper Administrador (vacío = 16 MB); el canal manda si acepta menos (WhatsApp de Meta, correo ~25 MB, SMS 5 MB).
// En las notas privadas no sale al cliente: solo el de la cuenta.
export const DEFAULT_CHAT_FILE_MB = 16;

export const CHANNEL_CAPS = {
  whatsapp: { image: 5, audio: 16, video: 16, document: 100 },
  email: { image: 25, audio: 25, video: 25, document: 25 },
  sms: { image: 5, audio: 5, video: 5, document: 5 },
};

export const mediaKind = (type = '') => {
  if (type.startsWith('image/')) return 'image';
  if (type.startsWith('audio/')) return 'audio';
  if (type.startsWith('video/')) return 'video';
  return 'document';
};

// → { mb, channel, kind }: channel/kind solo si el que limita es el canal.
export const chatFileLimit = ({ accountMb, channel, type, isNote }) => {
  const account = Number(accountMb) || DEFAULT_CHAT_FILE_MB;
  const caps = !isNote && channel ? CHANNEL_CAPS[channel] : null;
  const kind = mediaKind(type);
  if (caps && caps[kind] < account) return { mb: caps[kind], channel, kind };
  return { mb: account, channel: null, kind };
};
