import {
  flush,
  loadQueue,
  saveQueue,
  loadFailed,
  searchCatalog,
  isNetworkError,
} from './offlineQueue';

const op = (ref, type = 'order') => ({ ref, type, accountId: 1, payload: {} });

describe('offlineQueue (Ruta de hoy sin señal)', () => {
  beforeEach(() => window.localStorage.clear());

  it('busca en el catálogo guardado sin acentos y con todas las palabras', () => {
    const items = [
      { id: 1, name: 'Caja de agua 1 L', sku: 'AG1' },
      { id: 2, name: 'Jamón de pavo', sku: 'JP' },
    ];
    expect(searchCatalog(items, 'jamon').map(i => i.id)).toEqual([2]);
    expect(searchCatalog(items, 'agua caja').map(i => i.id)).toEqual([1]);
    expect(searchCatalog(items, 'ag1').map(i => i.id)).toEqual([1]);
  });

  it('manda en orden; sin señal se detiene y deja el resto para después', async () => {
    saveQueue(1, [op('a'), op('b'), op('c')]);
    const send = vi
      .fn()
      .mockResolvedValueOnce({})
      .mockRejectedValueOnce(new Error('Network Error'));
    const result = await flush(1, send);
    expect(result.sent).toBe(1);
    expect(loadQueue(1).map(o => o.ref)).toEqual(['b', 'c']);
    expect(loadFailed(1)).toEqual([]);
  });

  it('si el servidor lo rechaza pasa a «no se pudieron enviar» y sigue con lo demás', async () => {
    saveQueue(1, [op('a'), op('b')]);
    const send = vi
      .fn()
      .mockRejectedValueOnce({ response: { data: { error: 'Sin productos' } } })
      .mockResolvedValueOnce({});
    await flush(1, send);
    expect(loadQueue(1)).toEqual([]);
    expect(loadFailed(1)).toEqual([
      expect.objectContaining({ ref: 'a', error: 'Sin productos' }),
    ]);
  });

  it('distingue la falta de señal de un error del servidor', () => {
    expect(isNetworkError(new Error('Network Error'))).toBe(true);
    expect(isNetworkError({ response: { status: 422 } })).toBe(false);
  });
});
