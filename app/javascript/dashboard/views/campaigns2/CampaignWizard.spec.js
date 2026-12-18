import { mount } from '@vue/test-utils';
import CampaignWizard from './CampaignWizard.vue';
import CampaignTalk from './CampaignTalk.vue';
import InviteEvent from './InviteEvent.vue';
import { fixStepOf, stepsOf } from './wizardSteps';
import CampaignResults from './CampaignResults.vue';
import { toMarkdown } from './EmailEditor.vue';

const options = {
  attend: {
    display_name: 'Ana',
    sources: ['catalog'],
    email_signature: '',
    settings: { tone: 'empresa', price_source: 'catalog' },
  },
  sources: [{ key: 'catalog', kind: 'catalog', name: 'Catálogo' }],
  calendar_users: [],
  inboxes: [
    {
      id: 3,
      name: 'WhatsApp Ventas',
      channel_type: 'Channel::Whatsapp',
      templates: [{ name: 'promo', body: 'Hola {{1}}, tenemos una promo' }],
    },
    { id: 4, name: 'Correo', channel_type: 'Channel::Email', templates: [] },
  ],
  events: [],
};

vi.mock('dashboard/api/motor2Campaigns', () => ({
  default: {
    formOptions: () => Promise.resolve({ data: options }),
    show: vi.fn(() => Promise.reject(new Error('caché'))),
    create: vi.fn(() => Promise.resolve({ data: { id: 99, name: 'x' } })),
    update: vi.fn(() => Promise.resolve({ data: { id: 15, name: 'x' } })),
    results: () =>
      Promise.resolve({
        data: {
          channel: 'whatsapp',
          campaign: {
            id: 9,
            name: 'Promo',
            status: 'running',
            brief: { kind: 'offer' },
          },
          funnel: {
            enrolled: 10,
            sent: 10,
            delivered: 9,
            read: 6,
            replied: 4,
            interested: 2,
          },
          exits: {},
          kind: {},
          money: {},
          reasons: [],
        },
      }),
  },
}));

const mocks = {
  $t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
  $te: () => true,
  $route: { params: {}, query: {} },
  $router: { push: vi.fn() },
  $store: {
    getters: {
      'labels/getLabels': [{ id: 1, title: 'vip' }],
      'customViews/getCustomViewsByFilterType': () => [],
    },
    dispatch: vi.fn(() => Promise.resolve()),
  },
};
const stubs = {
  WootButton: { template: '<button><slot /></button>' },
  WootSidemenuIcon: true,
  FluentIcon: true,
  WootTabs: { template: '<div><slot /></div>' },
  WootTabsItem: true,
  CampaignChat: true,
};
const flush = () =>
  new Promise(r => {
    setTimeout(r);
  });

describe('CampaignWizard', () => {
  it('Ofrecer va con las pestañas de Comunicar más «Cuando le interesa» y empieza como tu empresa', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    // No hereda el nombre ni el tono de la última campaña; sus fuentes y precios, sí.
    expect(w.vm.form.attend).toMatchObject({
      display_name: '',
      sources: ['catalog'],
      settings: { tone: 'empresa', price_source: 'catalog' },
    });
    const quick = [
      'campaign',
      'audience',
      'messages',
      'interest',
      'knows',
      'talk',
      'review',
    ];
    expect(w.vm.steps).toEqual(quick);
    w.vm.quick = false;
    expect(w.vm.steps).toEqual([
      ...quick.slice(0, 6),
      'files',
      'business',
      'review',
    ]);
    await w.vm.$nextTick();
    expect(w.vm.form.brief.offer_what).toBe('');
    w.vm.form.audience.source = { type: 'label', label: 'vip' };
    expect(w.vm.body().audience.filter_payload[0]).toMatchObject({
      attribute_key: 'labels',
      values: ['vip'],
    });
  });

  it('Mensajes sin canal: se elige ahí mismo y salen los mensajes', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    w.vm.go('messages');
    await w.vm.$nextTick();
    expect(w.find('[data-test="display-name"]').exists()).toBe(false);
    await w.find('[data-test="channel"] select').setValue('3');
    expect(w.vm.form.inbox_id).toBe(3);
    expect(w.find('[data-test="display-name"]').exists()).toBe(true);
    expect(w.find('[data-test="channel"]').exists()).toBe(false);
  });

  it('Ofrecer: «Corregir» lleva a donde quedó cada cosa, aunque no salga en modo rápido', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    w.vm.form.inbox_id = 3;
    expect(w.vm.fixStep('validity')).toBe('campaign');
    expect(w.vm.fixStep('facts')).toBe('knows');
    expect(w.vm.fixStep('links')).toBe('interest');
    expect(w.vm.fixStep('relay')).toBe('interest');
    w.vm.form.brief.offer_goal = 'appointment';
    expect(w.vm.fixStep('relay')).toBe('talk');
    w.vm.form.brief.products = [{ catalog_item_id: 1 }];
    expect(w.vm.hiddenFacts).toContain('price');

    expect(w.vm.messageTabs).not.toContain('silent');
    w.vm.goFix('messages', 'seller_template_aviso');
    await w.vm.$nextTick();
    expect(w.vm.currentMessageTab).toBe('silent');
  });

  it('Invitar: las mismas pestañas con «Cómo confirma»; cuándo y dónde salen del evento', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    w.vm.form.brief.kind = 'invite';
    await w.vm.$nextTick();
    expect(w.vm.steps).toEqual([
      'campaign',
      'audience',
      'messages',
      'confirm',
      'knows',
      'talk',
      'review',
    ]);
    expect(w.vm.form.attend.display_name).toBe('');
    expect(w.vm.hiddenFacts).toEqual(['when', 'place']);
    expect(w.vm.messageTabs).not.toContain('silent');
    expect(
      ['offer', 'links', 'facts', 'relay', 'seller'].map(w.vm.fixStep)
    ).toEqual(['campaign', 'confirm', 'knows', 'talk', 'business']);
    w.vm.form.inbox_id = 3;
    w.vm.goFix('messages', 'reminders');
    await w.vm.$nextTick();
    expect(w.vm.currentMessageTab).toBe('reminders');
  });

  it('InviteEvent: el evento y cómo confirma, cada uno en su pestaña', () => {
    const make = part =>
      mount(InviteEvent, {
        propsData: {
          part,
          brief: { offer_goal: 'external' },
          goals: ['confirm', 'external'],
        },
        mocks,
        stubs: { ...stubs, EventForm: true },
      }).text();
    expect(make('event')).toContain('EVENT_TITLE');
    expect(make('event')).not.toContain('CONFIRM_TITLE');
    expect(make('confirm')).toContain('REGISTRATION_URL');
    expect(make('confirm')).not.toContain('EVENT_TITLE');
  });

  it('todos los tipos llevan las mismas pestañas, con la suya antes de «Qué sabe»', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    const own = { reactivate: 'interest', renew: 'pay', survey: 'low' };
    Object.entries(own).forEach(([kind, step]) => {
      expect(stepsOf(kind)).toEqual([
        'campaign',
        'audience',
        'messages',
        step,
        'knows',
        'talk',
        'files',
        'business',
        'review',
      ]);
    });
    expect(stepsOf('communicate')).toHaveLength(7); // sin «Imágenes y archivos»
    w.vm.form.brief.kind = 'renew';
    await w.vm.$nextTick();
    expect(w.vm.hiddenFacts).toEqual(['what_due']);
    expect(w.vm.form.brief.not_found).toBe('advisor');
    expect(w.vm.form.attend.display_name).toBe('');
    expect(w.vm.form.touches.attempts).toBe(3);
  });

  it('«Corregir» en cada tipo: la liga, la palabra clave y a quién se pasa', () => {
    expect(fixStepOf('keyword', 'renew', 'external')).toBe('pay');
    expect(fixStepOf('relay', 'renew', 'done')).toBe('talk');
    expect(fixStepOf('relay', 'renew', 'relay')).toBe('pay');
    expect(fixStepOf('relay', 'reactivate', 'relay')).toBe('interest');
    expect(fixStepOf('offer', 'survey', 'answers')).toBe('campaign');
    expect(fixStepOf('ai', 'offer', 'relay')).toBe('');
  });

  describe('«Cómo platica»', () => {
    const talk = (brief, props = {}) =>
      mount(CampaignTalk, {
        propsData: {
          brief: { relay: 'agent', replies: {}, labels: {}, ...brief },
          attend: { settings: {} },
          ...props,
        },
        mocks,
        stubs,
      });

    it('en modo rápido, lo esencial; con todos los ajustes, lo demás', () => {
      const brief = { kind: 'offer', offer_goal: 'relay' };
      const quick = talk(brief, { quick: true });
      expect(quick.find('[data-test="not-found"]').exists()).toBe(true);
      expect(quick.find('[data-test="off-topic"]').exists()).toBe(false);
      const all = talk(brief);
      ['off-topic', 'reply-wait', 'handoff-message'].forEach(key =>
        expect(all.find(`[data-test="${key}"]`).exists()).toBe(true)
      );
      expect(all.text()).toContain('INSTRUCTIONS');
      expect(talk({ kind: 'communicate' }).text()).not.toContain(
        'INSTRUCTIONS'
      );
    });

    it('las opciones de cada tipo y a quién se pasa', async () => {
      const optionsOf = kind =>
        talk({ kind, offer_goal: 'done' })
          .findAll('[data-test="not-found"] input')
          .wrappers.map(x => x.element.value);
      expect(optionsOf('renew')).toEqual(['advisor', 'silent']);
      expect(optionsOf('communicate')).toEqual(['handoff', 'silent']);
      expect(optionsOf('survey')).toEqual([]);

      // Va al agente de la bandeja: a quién se pasa el que pide una persona se elige aquí.
      const picker = '[data-test="person-picker"]';
      const interested = { kind: 'offer', offer_goal: 'relay' };
      expect(talk(interested).find(picker).exists()).toBe(true);
      expect(
        talk({ ...interested, relay: 'person' })
          .find(picker)
          .exists()
      ).toBe(false);
      const online = talk({ kind: 'offer', offer_goal: 'external' });
      expect(online.find(picker).exists()).toBe(true);
      await online
        .find('[data-test="handoff-message"] textarea')
        .setValue('Te escribe {{asesor}}.');
      expect(
        online.emitted('update:brief').slice(-1)[0][0].handoff_message
      ).toBe('Te escribe {{asesor}}.');
    });
  });

  it('WhatsApp: el primer mensaje de «Probar» es la plantilla del primer toque', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    w.vm.form.inbox_id = 3;
    w.vm.setTemplate(1, 'promo');
    expect(w.vm.opener).toBe('Hola Mario, tenemos una promo');
  });

  it('más toques agregan su correo; los bloques salen como markdown', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    w.vm.form.touches.attempts = 3;
    await w.vm.$nextTick();
    expect(w.vm.form.touches.emails).toHaveLength(3);
    expect(
      toMarkdown([
        { type: 'heading', text: 'Promo' },
        { type: 'text', text: 'Hola {{contacto}}' },
        { type: 'button', text: 'Ver', url: 'https://x.com' },
      ])
    ).toBe('## Promo\n\nHola {{contacto}}\n\n[Ver](https://x.com)');
  });
});

describe('CampaignWizard › Editar', () => {
  it('editando, «Guardar» modifica esa campaña aunque no haya cargado su número todavía', async () => {
    const API = (await import('dashboard/api/motor2Campaigns')).default;
    const w = mount(CampaignWizard, {
      mocks: { ...mocks, $route: { params: { campaignId: '15' }, query: {} } },
      stubs,
    });
    await flush();
    // No se pudo cargar: no guarda (crearía otra campaña).
    expect(await w.vm.save()).toBe(false);
    w.vm.loadFailed = false;
    await w.vm.save();
    expect(API.update).toHaveBeenCalledWith(15, expect.any(Object));
    expect(API.create).not.toHaveBeenCalled();
  });
});

describe('CampaignWizard › Revisar', () => {
  it('«Más tarde» sin fecha futura o fin antes del inicio no deja lanzar', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    w.vm.form.start = 'later';
    expect(w.vm.scheduleProblem).toContain('WHEN.NEEDS_FUTURE');
    w.vm.form.scheduled_for = new Date(Date.now() + 86400000).toISOString();
    w.vm.form.ends_at = new Date(Date.now() + 3600000).toISOString();
    expect(w.vm.scheduleProblem).toContain('WHEN.ENDS_BEFORE');
    w.vm.form.ends_at = '';
    expect(w.vm.scheduleProblem).toBe('');
  });

  it('en una encuesta no hay relevo «al agente»: queda a una persona', async () => {
    const w = mount(CampaignWizard, { mocks, stubs });
    await flush();
    w.vm.form.brief.relay = 'agent';
    w.vm.form.brief.kind = 'survey';
    await w.vm.$nextTick();
    expect(w.vm.form.brief.relay).toBe('person');
  });
});

describe('CampaignResults', () => {
  it('el embudo con % sobre lo enviado (WhatsApp: leídos)', async () => {
    const w = mount(CampaignResults, {
      mocks: { ...mocks, $route: { params: { campaignId: '9' } } },
      stubs,
    });
    await flush();
    const read = w.vm.steps.find(s => s.key === 'read');
    expect(read).toMatchObject({ value: 6, pct: 60, group: 'not_read' });
    expect(w.vm.steps.find(s => s.key === 'clicked')).toBeUndefined();
  });
});
