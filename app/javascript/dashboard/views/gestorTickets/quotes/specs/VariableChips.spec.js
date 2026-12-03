// Cotizaciones › Formatos — los botones de variables: agrupadas y se insertan donde está el cursor.
import { mount } from '@vue/test-utils';
import VariableChips from '../VariableChips.vue';

const mountChips = (variables, onInput) => {
  const textarea = document.createElement('textarea');
  textarea.id = 'texto';
  textarea.value = 'Total: ';
  textarea.addEventListener('input', onInput);
  document.body.appendChild(textarea);
  const wrapper = mount(VariableChips, {
    propsData: { variables, target: 'texto' },
    mocks: { $t: x => x, $te: () => false },
    attachTo: document.body,
  });
  return { wrapper, textarea };
};

describe('VariableChips', () => {
  afterEach(() => {
    document.body.innerHTML = '';
  });

  it('agrupa las variables y deja al final las que no conoce', () => {
    const { wrapper } = mountChips(
      ['cliente', 'total', 'total_letra', 'moneda', 'nueva'],
      () => {}
    );
    expect(wrapper.vm.groups).toEqual([
      { key: 'CLIENT', names: ['cliente'] },
      { key: 'AMOUNTS', names: ['total', 'total_letra', 'moneda'] },
      { key: 'OTHER', names: ['nueva'] },
    ]);
  });

  it('inserta {{variable}} donde está el cursor y avisa con «input»', async () => {
    const onInput = vi.fn();
    const { wrapper, textarea } = mountChips(['total_letra'], onInput);
    textarea.setSelectionRange(7, 7);
    await wrapper.find('button').trigger('click');
    expect(textarea.value).toBe('Total: {{total_letra}}');
    expect(onInput).toHaveBeenCalled();
    expect(textarea.selectionStart).toBe(22);
  });
});
