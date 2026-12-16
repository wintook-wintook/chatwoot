import { shallowMount } from '@vue/test-utils';
import AcademyGoal from '../AcademyGoal.vue';

// Objetivo diario de «Mi capacitación» (2026-12-16).
const goal = extra => ({
  minutes: 30,
  options: [15, 30, 60, 120, 240],
  chosen: true,
  today_minutes: 10,
  percent: 33,
  met: false,
  streak: 3,
  week: [{ date: '2026-12-16', minutes: 10 }],
  plan: [
    {
      module_key: 'kontrolya',
      step_key: 'inicio',
      title: 'Inicio',
      kind: 'lesson',
      minutes: 4,
      module_title: 'Kontrolya',
    },
    { kind: 'break', minutes: 10 },
  ],
  review: [
    {
      module_key: 'conversaciones',
      title: 'Conversaciones',
      quiz: 'Hazme 3 preguntas',
      days_ago: 5,
    },
  ],
  ...extra,
});

const mount = props =>
  shallowMount(AcademyGoal, {
    propsData: { goal: goal(props) },
    mocks: {
      $t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
      $i18n: { locale: 'es' },
    },
    stubs: {
      'woot-button': {
        template: '<button @click="$emit(\'click\')"><slot /></button>',
      },
    },
  });

describe('AcademyGoal', () => {
  it('sin objetivo elegido pregunta cuánto tiempo y emite lo que escoge', async () => {
    const w = mount({ chosen: false });
    expect(w.text()).toContain('ACADEMY.GOAL.ASK');
    await w.find('[data-test=goal-30]').trigger('click');
    expect(w.emitted('set')[0]).toEqual([30]);
  });

  it('muestra lo de hoy, la racha, el descanso y abre un paso', async () => {
    const w = mount();
    expect(w.text()).toContain('ACADEMY.GOAL.TODAY');
    expect(w.text()).toContain('ACADEMY.GOAL.STREAK');
    expect(w.text()).toContain('ACADEMY.GOAL.BREAK');
    await w.find('[data-test=goal-plan] button').trigger('click');
    expect(w.emitted('open')[0]).toEqual([
      { module_key: 'kontrolya', step_key: 'inicio' },
    ]);
  });

  it('para repasar le pide a Dali que lo ponga a prueba', async () => {
    const w = mount();
    const quiz = w
      .findAll('button')
      .filter(b => b.text() === 'ACADEMY.QUIZ')
      .at(0);
    await quiz.trigger('click');
    expect(w.emitted('quiz')[0]).toEqual(['Hazme 3 preguntas']);
  });
});
