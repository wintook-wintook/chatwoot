// Tipo de cambio en la cotización (2026-12-08; igual que Quotes::Exchange en el servidor). Un tipo por moneda
// extranjera: cuántos de la moneda LOCAL vale uno. La cotización guarda los suyos (exchange_rates); si no, los del
// catálogo de Monedas («tipo de cambio fijo»).

const round2 = n => Math.round((Number(n) + Number.EPSILON) * 100) / 100;

// { USD: 17.5 } de las monedas extranjeras activas con tipo de cambio en el catálogo.
export const catalogRates = currencies =>
  (currencies || []).reduce((out, c) => {
    if (
      c.iso_code &&
      !c.is_local &&
      c.active &&
      Number(c.fixed_exchange_rate) > 0
    )
      out[c.iso_code.toUpperCase()] = Number(c.fixed_exchange_rate);
    return out;
  }, {});

export const localCode = (currencies, fallback = 'MXN') => {
  const row = (currencies || []).find(c => c.is_local && c.iso_code);
  return (row && row.iso_code.toUpperCase()) || fallback;
};

// amount de la moneda from a la to; null si falta un tipo de cambio.
export const convert = (amount, from, to, rates, local) => {
  const a = (from || local).toUpperCase();
  const b = (to || local).toUpperCase();
  if (a === b) return round2(amount);
  const rateOf = code => (code === local ? 1 : Number((rates || {})[code]));
  const ra = rateOf(a);
  const rb = rateOf(b);
  if (!(ra > 0) || !(rb > 0)) return null;
  return round2((Number(amount) * ra) / rb);
};

// Las monedas extranjeras que entran en la cotización: la suya y las de origen de sus partidas.
export const neededCodes = (quoteCode, items, local) => {
  const codes = new Set();
  if (quoteCode && quoteCode !== local) codes.add(quoteCode);
  (items || []).forEach(item => {
    const code = (item.source_currency || '').toUpperCase();
    if (code && code !== local) codes.add(code);
  });
  return [...codes];
};
