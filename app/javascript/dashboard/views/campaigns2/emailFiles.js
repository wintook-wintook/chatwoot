// Campaña por correo — insertar (se ve al abrirlo) y adjuntar, como en Gmail (TrackingCampaigns::EmailFiles).
// Todos los tipos con correo menos los de antes (2026-12-15: también Recordar y Encuesta).
export const RICH_KINDS = [
  'communicate',
  'invite',
  'offer',
  'appointments',
  'renew',
  'survey',
];
export const WIDTHS = { small: 240, medium: 480, full: 600 };
export const MAX_BYTES = 10 * 1024 * 1024;
const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/gif'];

const IMAGE = '!\\[[^\\]]*\\]\\(archivo:\\d+(?:/\\d+)?\\)';
const ANY = new RegExp(`\\[${IMAGE}\\]\\([^)\\s]+\\)|${IMAGE}`, 'g');

// El bloque «Imagen» con un archivo subido, como va en el texto.
export const imageMarkdown = block => {
  const alt = (block.text || '').replace(/[[\]"]/g, '').trim() || 'Imagen';
  const image = `![${alt}](archivo:${block.file}/${
    WIDTHS[block.width] || WIDTHS.medium
  })`;
  const link = (block.link || '').trim();
  return /^https?:\/\/\S+$/.test(link) ? `[${image}](${link})` : image;
};

export const withoutImages = text =>
  (text || '')
    .replace(ANY, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();

export const isInserted = block => block.type === 'image' && !!block.file;

// Solo hay imágenes: falta decir quién pone el texto.
export const onlyImages = blocks =>
  (blocks || []).length > 0 && blocks.every(isInserted);

export const aiWrites = email =>
  !(email.blocks || []).length ||
  (onlyImages(email.blocks) && email.image_text !== 'none');

export const newImage = file => ({
  type: 'image',
  text: '',
  url: '',
  file: file.id,
  width: 'medium',
  link: '',
});

export const mb = bytes => Math.max(bytes / (1024 * 1024), 0.1).toFixed(1);

// Lo que pesa un correo: sus adjuntos y sus imágenes (una repetida cuenta una vez).
export const weight = (email, files) => {
  const ids = new Set([
    ...(email.files || []),
    ...(email.blocks || []).filter(isInserted).map(b => b.file),
  ]);
  return files
    .filter(f => ids.has(f.id))
    .reduce((sum, f) => sum + (f.byte_size || 0), 0);
};

// Qué no se puede subir: 'IMAGE_TYPE' | 'TOO_BIG' | 'ONLY_IMAGES' | ''.
export const uploadProblem = (file, { image = false } = {}) => {
  const isImage = file.type.startsWith('image/');
  if (image && !isImage) return 'ONLY_IMAGES';
  if (isImage && !IMAGE_TYPES.includes(file.type)) return 'IMAGE_TYPE';
  return file.size > MAX_BYTES ? 'TOO_BIG' : '';
};

// Una campaña de antes (o recién creada con los archivos del agente): lo que salía con el primer correo. Las imágenes
// quedan donde se veían, abajo del texto; los demás, adjuntos.
export const adopt = (email, files) => {
  const first = files.filter(
    f => !f.rules?.email && (f.rules?.first || f.rules?.interest)
  );
  const images = first.filter(f => f.image).map(newImage);
  const own = email.blocks || [];
  return {
    ...email,
    blocks: [...own, ...images],
    files: first.filter(f => !f.image).map(f => f.id),
    ...(images.length && !own.length ? { image_text: 'above' } : {}),
  };
};
