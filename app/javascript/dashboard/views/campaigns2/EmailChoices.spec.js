import { shallowMount } from '@vue/test-utils';
import EmailChoices from './EmailChoices.vue';
import OfferInterest from './OfferInterest.vue';

const $t = (key, params) => `${key}${params ? JSON.stringify(params) : ''}`;
const mount = props =>
  shallowMount(EmailChoices, {
    propsData: { value: { book: true, doubts: true, no: true }, ...props },
    mocks: { $t },
  });

describe('EmailChoices', () => {
  it('sin tipo de cita público avisa que «Agendar mi cita» no sale', () => {
    expect(
      mount().find('[data-test=email-choice-book-problem]').text()
    ).toContain('BOOK_NO_TYPE');
    const w = mount({
      appointmentType: { name: 'Diagnóstico', public: false },
    });
    expect(w.find('[data-test=email-choice-book-problem]').text()).toContain(
      'BOOK_NOT_PUBLIC'
    );
    const ok = mount({
      appointmentType: { name: 'Diagnóstico', public: true },
    });
    expect(ok.find('[data-test=email-choice-book-problem]').exists()).toBe(
      false
    );
  });

  it('apagar un botón y cambiar su texto', async () => {
    const w = mount();
    await w.find('[data-test=email-choice-no-on]').setChecked(false);
    expect(w.emitted('input')[0][0]).toMatchObject({ no: false, book: true });
    const input = w.find('[data-test=email-choice-book] input[type=text]');
    await input.setValue('Quiero mi cita');
    expect(w.emitted('input')[1][0].texts).toEqual({ book: 'Quiero mi cita' });
  });

  it('«Tengo dudas» deja elegir a quién se le asigna', () => {
    expect(mount().find('[data-test=email-choice-doubts-who]').exists()).toBe(
      true
    );
  });

  it('en «Cuando le interesa» solo sale en Generar citas por correo', () => {
    const interest = (brief, isEmail) =>
      shallowMount(OfferInterest, {
        propsData: { brief, attend: { settings: {} }, isEmail },
        mocks: { $t },
      });
    const appt = { kind: 'appointments', offer_goal: 'appointment' };
    expect(interest(appt, true).findComponent(EmailChoices).exists()).toBe(
      true
    );
    expect(interest(appt, false).findComponent(EmailChoices).exists()).toBe(
      false
    );
    expect(
      interest({ kind: 'offer', offer_goal: 'relay' }, true)
        .findComponent(EmailChoices)
        .exists()
    ).toBe(false);
  });
});
