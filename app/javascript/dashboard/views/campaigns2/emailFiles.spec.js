// Campaña por correo: insertar una imagen (se ve al abrirlo) y adjuntar un archivo, como en Gmail.
import { describe, it, expect } from 'vitest';
import { toMarkdown } from './EmailEditor.vue';
import { adopt, aiWrites, weight, withoutImages } from './emailFiles';
import { visibleSteps } from './wizardSteps';

const photo = { type: 'image', text: 'Foto', file: 7, width: 'small' };

describe('emailFiles', () => {
  it('la imagen va en su lugar del texto, con tamaño y liga', () => {
    const body = toMarkdown([
      { type: 'text', text: 'Hola' },
      { ...photo, link: 'https://ejemplo.com' },
    ]);
    expect(body).toBe('Hola\n\n[![Foto](archivo:7/240)](https://ejemplo.com)');
    expect(withoutImages(body)).toBe('Hola');
  });

  it('con solo imágenes escribe la IA, salvo que vaya sola', () => {
    expect(aiWrites({ blocks: [photo], image_text: 'below' })).toBe(true);
    expect(aiWrites({ blocks: [photo], image_text: 'none' })).toBe(false);
  });

  it('una de antes: las imágenes quedan abajo del texto y lo demás, adjunto', () => {
    const files = [
      { id: 1, image: true, rules: { interest: true }, byte_size: 10 },
      { id: 2, image: false, rules: { first: true }, byte_size: 5 },
      { id: 3, image: true, rules: { ask: true }, byte_size: 1 },
    ];
    const email = adopt({ blocks: [{ type: 'text', text: 'Hola' }] }, files);
    expect(email.files).toEqual([2]);
    expect(email.blocks.map(b => b.type)).toEqual(['text', 'image']);
    expect(weight(email, files)).toBe(15);
  });

  it('en modo rápido por correo, «Imágenes y archivos» solo en los otros tipos', () => {
    const quick = { quick: true, isEmail: true };
    expect(visibleSteps('invite', quick)).not.toContain('files');
    expect(visibleSteps('reactivate', quick)).toContain('files');
    expect(visibleSteps('renew', quick)).not.toContain('files');
    expect(visibleSteps('survey', quick)).not.toContain('files');
    expect(visibleSteps('communicate', { isEmail: true })).not.toContain(
      'files'
    );
  });
});
