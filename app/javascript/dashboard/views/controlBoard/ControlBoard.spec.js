// Tablero de control (2026-12-11) — el editor de meta y reglas, y la tarjeta de un indicador del dashboard generado.
import { shallowMount } from '@vue/test-utils';
import ControlEditor from './ControlEditor.vue';
import IndicatorCard from './IndicatorCard.vue';
import { formatValue } from './format';

const mocks = { $t: (x, p) => (p ? `${x} ${JSON.stringify(p)}` : x) };
const stubs = { FluentIcon: true, Sparkline: true };

describe('ControlEditor', () => {
  const metric = { unit: 'seconds', better: 'down', kind: 'flow', goal: null };

  it('arma el control: meta fija en minutos (se guarda en segundos) y acciones por color', async () => {
    const wrapper = shallowMount(ControlEditor, {
      propsData: { value: null, metric },
      mocks,
    });
    wrapper.vm.form.mode = 'goal';
    wrapper.vm.form.goal = 15;
    wrapper.vm.emit();
    const [control] = wrapper.emitted('input').pop();
    expect(control).toMatchObject({
      mode: 'goal',
      goal: { source: 'fixed', value: 900 },
      actions: { yellow: 'notify', red: 'task' },
      pace: false,
    });
  });

  it('sin modo es informativo (null) y lee un control guardado', () => {
    const wrapper = shallowMount(ControlEditor, {
      propsData: {
        value: { mode: 'vs_previous', drop: { yellow: 5, red: 15 } },
        metric,
      },
      mocks,
    });
    expect(wrapper.vm.form).toMatchObject({
      mode: 'vs_previous',
      dropYellow: 5,
      dropRed: 15,
    });
    wrapper.vm.form.mode = '';
    wrapper.vm.emit();
    expect(wrapper.emitted('input').pop()).toEqual([null]);
  });

  it('la meta del presupuesto solo se ofrece en las métricas que la tienen', () => {
    const sales = shallowMount(ControlEditor, {
      propsData: {
        value: null,
        metric: { unit: 'money', better: 'up', kind: 'flow', goal: 'budget' },
      },
      mocks,
    });
    expect(sales.vm.sources).toEqual(['fixed', 'budget', 'suggested']);
  });
});

describe('IndicatorCard', () => {
  const card = {
    id: 7,
    title: 'Cotizaciones sin respuesta',
    color: 'learning',
    state: 'learning',
    chart: 'table',
    metric: { unit: 'count', better: 'down' },
    result: {
      value: 3,
      rows: [
        {
          label: 'COT-1 · Acme',
          detail: 'Ana · 5 días',
          value: 1200,
          currency: 'MXN',
        },
      ],
    },
    evaluation: { reason: 'Está en 60% del tope', goal: 5, pct: 60 },
    doing: { id: 9, status: 'proposed', title: 'Revisar: cotizaciones' },
  };

  it('pinta el número, la lista del «quién», aprendiendo y la propuesta para aprobar', async () => {
    const wrapper = shallowMount(IndicatorCard, {
      propsData: { card },
      mocks,
      stubs,
    });
    const text = wrapper.text();
    expect(text).toContain('Cotizaciones sin respuesta');
    expect(text).toContain('CONTROL_BOARD.LEARNING');
    expect(text).toContain('COT-1 · Acme');
    expect(text).toContain('CONTROL_BOARD.CAP_IS');
    const approve = wrapper
      .findAll('button')
      .filter(b => b.text() === 'CONTROL_BOARD.APPROVE');
    await approve.at(0).trigger('click');
    expect(wrapper.emitted('approve')[0][0].id).toBe(9);
  });

  it('formatea por unidad', () => {
    expect(formatValue(125, 'seconds')).toBe('2 min');
    expect(formatValue(45.5, 'percent')).toBe('45.5%');
    expect(formatValue(null, 'count')).toBe('—');
  });
});
