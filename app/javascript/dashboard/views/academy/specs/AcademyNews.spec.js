import { shallowMount } from '@vue/test-utils';
import AcademyNews from '../AcademyNews.vue';
import {
  NEWS,
  TRAINING,
  defaultTab,
  newsItems,
  newsVersions,
} from '../academyHelpers';

// Mi capacitación › Novedades (2026-12-16): las lecciones con news: por versión.
const item = (key, seen, extra = {}) => ({
  key,
  module_key: key.split('/')[0],
  step_key: key.split('/')[1],
  module_title: 'Kontrolya',
  title: `Paso ${key}`,
  text: 'Qué cambió',
  kind: 'changed',
  seen,
  ...extra,
});

const news = (corrections = []) => ({
  version: '2026.12.16',
  pending: 1,
  versions: [
    {
      version: '2026.12.16',
      date: '2026-12-16',
      summary: 'Lo principal',
      items: [
        item('kontrolya/capacitacion', false, { kind: 'new', path: 'academy' }),
        item('kontrolya/dali', true),
      ],
      corrections,
    },
    {
      version: '2026.12.10',
      date: '2026-12-10',
      summary: 'Otra',
      items: [item('conversaciones/leer', true)],
      corrections: [],
    },
  ],
});

const mountIt = data =>
  shallowMount(AcademyNews, {
    propsData: { news: data },
    mocks: {
      $t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
    },
    stubs: {
      'fluent-icon': true,
      'woot-button': {
        template: '<button @click="$emit(\'click\')"><slot /></button>',
      },
    },
  });

describe('Novedades', () => {
  it('?tab=news abre la pestaña Novedades', () => {
    expect(defaultTab([], NEWS)).toBe(NEWS);
    expect(defaultTab([], 'otra')).toBe(TRAINING);
  });

  it('«Sin ver» deja solo lo que no ha visto y las versiones que tienen algo', () => {
    const data = news();
    expect(newsVersions(data, 'unseen').map(v => v.version)).toEqual([
      '2026.12.16',
    ]);
    expect(newsItems(data.versions[0], 'unseen').map(i => i.key)).toEqual([
      'kontrolya/capacitacion',
    ]);
    expect(newsVersions(data, 'all')).toHaveLength(2);
  });

  it('abre en «Sin ver», con «Llévame», «Aprender» y «Ya lo vi»', async () => {
    const wrapper = mountIt(news());
    expect(wrapper.text()).toContain('Paso kontrolya/capacitacion');
    expect(wrapper.text()).not.toContain('Paso kontrolya/dali');
    const buttons = wrapper.findAll('button').wrappers;
    const seen = buttons.find(b => b.text() === 'ACADEMY.NEWS.SEEN');
    await seen.trigger('click');
    expect(wrapper.emitted().seen[0][0].key).toBe('kontrolya/capacitacion');
    expect(buttons.some(b => b.text() === 'ACADEMY.NEWS.GO')).toBe(true);
  });

  it('las correcciones solo salen si el servidor las manda, cerradas', async () => {
    expect(mountIt(news()).text()).not.toContain('CORRECTIONS');
    const wrapper = mountIt(news(['Se arregló algo']));
    expect(wrapper.text()).toContain('ACADEMY.NEWS.CORRECTIONS');
    expect(wrapper.text()).not.toContain('Se arregló algo');
    const toggle = wrapper
      .findAll('button')
      .wrappers.find(b => b.text().includes('CORRECTIONS'));
    await toggle.trigger('click');
    expect(wrapper.text()).toContain('Se arregló algo');
  });
});
