import { catalogRates, convert, localCode, neededCodes } from './quoteExchange';

describe('quoteExchange', () => {
  const currencies = [
    { iso_code: 'MXN', is_local: true, active: true },
    {
      iso_code: 'USD',
      is_local: false,
      active: true,
      fixed_exchange_rate: 17.5,
    },
    {
      iso_code: 'EUR',
      is_local: false,
      active: true,
      fixed_exchange_rate: null,
    },
  ];

  it('toma la moneda local y los tipos de cambio del catálogo', () => {
    expect(localCode(currencies)).toBe('MXN');
    expect(catalogRates(currencies)).toEqual({ USD: 17.5 });
  });

  it('convierte entre la local y la extranjera, en los dos sentidos', () => {
    const rates = { USD: 17.5 };
    expect(convert(1750, 'MXN', 'USD', rates, 'MXN')).toBe(100);
    expect(convert(100, 'USD', 'MXN', rates, 'MXN')).toBe(1750);
    expect(convert(100, 'MXN', 'MXN', rates, 'MXN')).toBe(100);
  });

  it('sin tipo de cambio no convierte (null)', () => {
    expect(convert(100, 'EUR', 'MXN', { USD: 17.5 }, 'MXN')).toBeNull();
  });

  it('las monedas extranjeras que entran: la de la cotización y las de origen', () => {
    expect(
      neededCodes(
        'USD',
        [{ source_currency: 'MXN' }, { source_currency: 'EUR' }],
        'MXN'
      )
    ).toEqual(['USD', 'EUR']);
  });
});
