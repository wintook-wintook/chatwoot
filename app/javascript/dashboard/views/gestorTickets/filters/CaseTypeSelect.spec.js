// 2026-12-17 — el selector de tipo avisa su tipo al crearse (antes del mounted de la pantalla). Si la pantalla
// recupera lo guardado en created, el valor ya coincide y no avisa: no se pisa lo guardado.
import { mount } from '@vue/test-utils';
import CaseTypeSelect from './CaseTypeSelect.vue';
import { loadCaseState, saveCaseState } from 'dashboard/helper/caseClasses';

const screen = hook => ({
  components: { CaseTypeSelect },
  template:
    '<CaseTypeSelect case-class="commercial" :value="type" @input="onType" />',
  data: () => ({ type: '', committed: false }),
  methods: {
    restore() {
      const st = loadCaseState(1, 'commercial');
      this.type = st.type;
      this.committed = st.committed;
    },
    onType(id) {
      this.type = id;
      saveCaseState(1, 'commercial', { type: id, committed: this.committed });
    },
  },
  [hook]() {
    this.restore();
  },
});

const open = hook => {
  saveCaseState(1, 'commercial', { type: 5, committed: true });
  mount(screen(hook), {
    mocks: {
      $t: x => x,
      $store: {
        getters: {
          'caseTickets/getTypes': [
            { id: 5, name: 'Big', case_class: 'commercial' },
          ],
          getCurrentAccountId: 1,
        },
      },
    },
  });
  return loadCaseState(1, 'commercial').committed;
};

describe('CaseTypeSelect', () => {
  it('recuperando en created no se pierde lo guardado (en mounted, sí)', () => {
    expect(open('created')).toBe(true);
    expect(open('mounted')).toBe(false);
  });
});
