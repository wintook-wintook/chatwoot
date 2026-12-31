import { shallowMount } from '@vue/test-utils';
import ProspectAdvisor from './ProspectAdvisor.vue';

// 2026-12-24: el paso al asesor y cuándo pide los datos.
describe('ProspectAdvisor', () => {
  const mount = (value, part) =>
    shallowMount(ProspectAdvisor, {
      propsData: { value, part },
      mocks: { $t: key => key },
    });
  const last = wrapper => wrapper.emitted('input').pop()[0];

  it('sigue contestando después de pasarlo solo si se marca', async () => {
    const wrapper = mount({ name: 'x' }, 'pass');
    const box = wrapper.find('[data-test="after-handoff"]');
    expect(box.element.checked).toBe(false);
    await box.setChecked(true);
    expect(last(wrapper)).toEqual({ name: 'x', after_handoff: 'keep' });
  });

  it('solo dar el contacto: excluye a la otra y avisa si falta el mensaje', async () => {
    const wrapper = mount({ after_handoff: 'keep' }, 'pass');
    await wrapper.find('[data-test="share-contact"]').setChecked(true);
    expect(last(wrapper).after_handoff).toBe('share');
    const missing = value =>
      mount({ after_handoff: 'share', ...value }, 'pass')
        .find('[data-test="share-missing"]')
        .exists();
    expect(missing({})).toBe(true);
    expect(missing({ handoff_message: 'Al 55 6857 4646' })).toBe(false);
  });

  it('cuándo pide los datos solo sale si hay datos que juntar', async () => {
    const none = mount({ required_contact: [] }, 'contact');
    expect(none.find('[data-test="contact-time"]').exists()).toBe(false);
    const wrapper = mount({ required_contact: ['name'] }, 'contact');
    const select = wrapper.find('[data-test="contact-time"]');
    expect(select.element.value).toBe('');
    await select.setValue('before');
    expect(last(wrapper).contact_time).toBe('before');
  });
});
