import { newSyncFilters, syncFilterParams } from './crmHelpers';

describe('syncFilterParams', () => {
  const filters = newSyncFilters(new Date(2026, 11, 5, 18, 30));

  it('por omisión: todo lo que no se ha sincronizado hoy', () => {
    expect(filters.date).toBe('2026-12-05');
    expect(syncFilterParams(filters)).toEqual({
      params: { before: new Date(2026, 11, 5).toISOString() },
    });
  });

  it('los primeros N y la clasificación', () => {
    const { params } = syncFilterParams({
      ...filters,
      mode: 'first',
      limit: '20',
      classificationId: '5',
    });
    expect(params).toMatchObject({ limit: 20, classification_id: '5' });
  });

  it('por código no manda la fecha', () => {
    expect(
      syncFilterParams({ ...filters, mode: 'code', code: ' MAC501 ', date: '' })
    ).toEqual({ params: { code: 'MAC501' } });
  });

  it('pide lo que falta', () => {
    expect(syncFilterParams({ ...filters, mode: 'code' }).error).toBe(
      'CODE_REQUIRED'
    );
    expect(syncFilterParams({ ...filters, date: '' }).error).toBe(
      'DATE_REQUIRED'
    );
    expect(
      syncFilterParams({ ...filters, mode: 'first', limit: '0' }).error
    ).toBe('LIMIT_INVALID');
  });
});
