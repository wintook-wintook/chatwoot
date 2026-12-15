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

  it('Generar citas: solo «Agendarle una cita» y «Pasarlo», sin cotización ni liga', () => {
    const w = mount({
      quote: 'off',
      brief: { kind: 'appointments', offer_goal: 'appointment' },
    });
    expect(w.find('[data-test=interest-appointment]').exists()).toBe(true);
    expect(w.find('[data-test=interest-relay]').exists()).toBe(true);
    expect(w.find('[data-test=interest-quote]').exists()).toBe(false);
    expect(w.find('[data-test=interest-external]').exists()).toBe(false);
  });

  it('Generar citas con cotización guardada: cuenta como «Pasarlo»', () => {
    const w = mount({ brief: { kind: 'appointments', offer_goal: 'relay' } });
    expect(w.find('[data-test=interest-relay]').element.checked).toBe(true);
  });
});
