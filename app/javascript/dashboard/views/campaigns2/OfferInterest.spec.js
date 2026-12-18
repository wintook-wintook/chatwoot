import { shallowMount } from '@vue/test-utils';
import OfferInterest from './OfferInterest.vue';

const mount = ({ brief = {}, quote = 'draft', items = {}, ...props } = {}) =>
  shallowMount(OfferInterest, {
    propsData: {
      brief: { kind: 'offer', offer_goal: 'relay', relay: 'agent', ...brief },
      attend: { settings: { quote: { mode: quote }, attend_hours: 2 } },
      offerItems: items,
      ...props,
    },
    mocks: {
      $t: (key, params) => `${key}${params ? JSON.stringify(params) : ''}`,
    },
  });

const flyer = { 5: { id: 5, catalog_status: 'uncatalogued' } };
const catalog = { 6: { id: 6, catalog_status: 'catalogued' } };

describe('OfferInterest', () => {
  it('sin nada en la oferta, la cotización no se puede elegir', () => {
    const w = mount({ quote: 'off' });
    expect(w.find('[data-test=interest-quote]').attributes('disabled')).toBe(
      'disabled'
    );
    expect(w.find('[data-test=quote-needs-offer]').exists()).toBe(true);
  });

  it('con productos (del Catálogo o de un flyer) sí', () => {
    const w = mount({
      quote: 'off',
      brief: { products: [{ catalog_item_id: 5 }] },
      items: flyer,
    });
    expect(
      w.find('[data-test=interest-quote]').attributes('disabled')
    ).toBeUndefined();
  });

  it('campaña nueva con solo lo de un flyer: empieza en «Pasarlo a una persona»', () => {
    const w = mount({
      autoPick: true,
      brief: { products: [{ catalog_item_id: 5 }] },
      items: flyer,
    });
    expect(w.emitted('update:attend')[0][0].settings.quote.mode).toBe('off');
    expect(w.emitted('picked')).toBeUndefined();
  });

  it('con productos del Catálogo, o si ya eligió, no se cambia sola', () => {
    const products = [{ catalog_item_id: 6 }];
    expect(
      mount({ autoPick: true, brief: { products }, items: catalog }).emitted(
        'update:attend'
      )
    ).toBeUndefined();
    expect(
      mount({
        brief: { products: [{ catalog_item_id: 5 }] },
        items: flyer,
      }).emitted('update:attend')
    ).toBeUndefined();
  });

  it('abajo, el resumen de lo que va a pasar', () => {
    const w = mount({
      brief: { products: [{ catalog_item_id: 6 }] },
      items: catalog,
    });
    expect(w.find('[data-test=interest-summary]').text()).toContain(
      'SUMMARY.quote'
    );
  });

  it('Conseguir prospectos: una sola casilla «Agendarle una cita», sin cotización ni liga', () => {
    const w = mount({
      quote: 'off',
      brief: { kind: 'appointments', offer_goal: 'appointment' },
    });
    expect(w.find('[data-test=interest-appointment]').element.checked).toBe(
      true
    );
    expect(w.find('[data-test=interest-quote]').exists()).toBe(false);
    expect(w.find('[data-test=interest-external]').exists()).toBe(false);
    expect(w.find('[data-test=interest-relay-block]').exists()).toBe(false);
  });

  it('Conseguir prospectos sin la casilla: lo pasa a una persona', async () => {
    const w = mount({ brief: { kind: 'appointments', offer_goal: 'relay' } });
    expect(w.find('[data-test=interest-relay-block]').exists()).toBe(true);
    await w.find('[data-test=interest-appointment]').trigger('change');
    expect(w.emitted('update:brief').pop()[0].offer_goal).toBe('appointment');
  });

  it('Vender productos: casillas; la cotización se junta con la cita', async () => {
    const w = mount({
      quote: 'draft',
      brief: { offer_goal: 'appointment', products: [{ catalog_item_id: 6 }] },
      items: catalog,
    });
    expect(w.find('[data-test=interest-quote]').attributes('type')).toBe(
      'checkbox'
    );
    expect(w.find('[data-test=interest-quote]').element.checked).toBe(true);
    expect(w.find('[data-test=interest-appointment]').element.checked).toBe(
      true
    );
    expect(w.find('[data-test=interest-relay-block]').exists()).toBe(false);
    expect(w.find('[data-test=interest-summary]').text()).toContain(
      'SUMMARY_QUOTE_ALSO'
    );
  });

  it('la cita y la liga van una u otra; sin ninguna, lo pasa a una persona', async () => {
    const w = mount({ quote: 'off', brief: { offer_goal: 'appointment' } });
    await w.find('[data-test=interest-external]').trigger('change');
    expect(w.emitted('update:brief').pop()[0].offer_goal).toBe('external');
    await w.find('[data-test=interest-appointment]').trigger('change');
    expect(w.emitted('update:brief').pop()[0].offer_goal).toBe('relay');
    expect(
      mount({ quote: 'off' }).find('[data-test=interest-relay-block]').exists()
    ).toBe(true);
  });

  it('con cita: después de agendar, quién sigue la conversación (de inicio quien atiende la cita)', async () => {
    const w = mount({
      quote: 'off',
      brief: { kind: 'appointments', offer_goal: 'appointment' },
      users: [{ id: 9, name: 'Ana López' }],
    });
    expect(w.find('[data-test=after-booking-host]').element.checked).toBe(true);
    expect(w.find('[data-test=interest-summary]').text()).toContain(
      'AFTER_BOOKING.SUMMARY'
    );
    await w.find('[data-test=after-booking-person]').trigger('change');
    expect(w.emitted('update:brief').pop()[0].after_booking).toEqual({
      to: 'person',
    });
  });

  it('Conseguir prospectos: el resumen dice las preguntas y la oportunidad', () => {
    const w = mount({
      brief: {
        kind: 'appointments',
        offer_goal: 'relay',
        lead: { ask: true, questions: ['¿Qué?', ''], opportunity: true },
      },
      opportunityTypes: [{ id: 8, name: 'Venta' }],
    });
    const text = w.find('[data-test=interest-summary]').text();
    expect(text).toContain('SUMMARY_ASK_ONE');
    expect(text).toContain('SUMMARY_OPPORTUNITY');
    // 2026-12-18: Vender productos (offer) también las tiene; Reactivar, no.
    expect(mount().find('leadoptions-stub').exists()).toBe(true);
    expect(
      mount({ brief: { kind: 'reactivate' } })
        .find('leadoptions-stub')
        .exists()
    ).toBe(false);
  });
});
