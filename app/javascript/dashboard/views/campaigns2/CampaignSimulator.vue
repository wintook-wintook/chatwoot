<!--
  Campaña con Vendedor IA — «Simular»: la campaña completa para un contacto (o para ti), sin mandar nada.
  Cada toque con su espera y su texto ya personalizado; «Contesta aquí» abre el chat con el vendedor desde ese
  toque, y bajo cada decisión dice qué pasaría en la campaña (relevo, cita, sale de la campaña…).
  POST motor2_campaigns/:id/simulate (TrackingCampaigns::Motor2Simulation).
-->
<script>
import Motor2CampaignsAPI from 'dashboard/api/motor2Campaigns';
import ContactAPI from 'dashboard/api/contacts';
import CampaignChat from './CampaignChat.vue';
import WaText from './waText';

export default {
  name: 'CampaignSimulator',
  components: { CampaignChat, WaText },
  props: {
    campaignId: { type: [Number, String], default: null },
    // Guarda la campaña antes de simular (lo que está en pantalla); true si quedó guardada.
    save: { type: Function, required: true },
    payload: { type: Function, required: true },
    disabled: { type: Boolean, default: false },
    isCommunicate: { type: Boolean, default: false },
  },
  data() {
    return {
      query: '',
      found: [],
      contact: null,
      sim: null,
      loading: false,
      error: '',
      replyTo: null,
    };
  },
  computed: {
    // Comunicar: las repeticiones salen en su fecha, conteste o no (touch.wait.at).
    byDate() {
      return (this.sim?.touches || []).some(x => x.wait && 'at' in x.wait);
    },
    opener() {
      const touch = this.sim?.touches.find(t => t.n === this.replyTo);
      return touch?.text || '';
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.SIM.${key}`, params);
    },
    async search() {
      const q = this.query.trim();
      if (q.length < 2) {
        this.found = [];
        return;
      }
      try {
        const { data } = await ContactAPI.search(q);
        this.found = (data.payload || []).slice(0, 6);
      } catch (e) {
        this.found = [];
      }
    },
    pick(contact) {
      this.contact = contact;
      this.found = [];
      this.query = '';
      this.run();
    },
    asMe() {
      this.contact = null;
      this.run();
    },
    async run() {
      if (this.disabled) return;
      this.loading = true;
      this.error = '';
      this.replyTo = null;
      try {
        if (!(await this.save())) throw new Error('save');
        const { data } = await Motor2CampaignsAPI.simulate(
          this.campaignId,
          this.contact?.id
        );
        this.sim = data;
      } catch (e) {
        this.error = e.response?.data?.error || this.t('ERROR');
      } finally {
        this.loading = false;
      }
    },
    waitText(touch) {
      if (!touch.wait) return this.t('FIRST');
      if (this.byDate)
        return touch.wait.at
          ? new Date(touch.wait.at).toLocaleString([], {
              dateStyle: 'medium',
              timeStyle: 'short',
            })
          : '—';
      return this.t('AFTER', {
        n: touch.wait.value,
        unit: this.t(`UNITS.${touch.wait.unit}`),
      });
    },
    sourceText(touch) {
      if (touch.source === 'template')
        return this.t('FROM_TEMPLATE', { name: touch.template });
      if (touch.source === 'campaign') return this.t('FROM_CAMPAIGN');
      return touch.channel === 'whatsapp'
        ? this.t('FROM_AI_WHATSAPP')
        : this.t('FROM_AI');
    },
    // Comunicar lo dice con sus palabras.
    outcomeKey(o) {
      if (o.unknown) return 'handoff_unknown';
      return this.isCommunicate && o.kind === 'opt_out'
        ? 'opt_out_communicate'
        : o.kind;
    },
    outcomeText(o) {
      const text = this.t(`OUTCOMES.${this.outcomeKey(o)}`, {
        to: o.to || this.t('NOBODY'),
        n: o.attempts,
        keyword: o.keyword || '',
        goal: o.goal ? this.t(`GOALS.${o.goal}`) : '',
        yes: o.yes_label || '—',
        no: o.no_label || '—',
      });
      return o.label && o.kind !== 'not_now'
        ? `${text} ${this.t('LABEL', { label: o.label })}`
        : text;
    },
    warningText(w) {
      return this.t(`WARNINGS.${w.kind}`, {
        // El mensaje 1 es la apertura; los demás, toque 1, 2…
        touches: (w.touches || [])
          .map(n => (n === 1 ? this.t('OPENER_TITLE') : n - 1))
          .join(', '),
      });
    },
    // La decisión del vendedor en el chat → lo que pasaría en la campaña.
    explain(kind) {
      const outcomes = this.sim?.outcomes || [];
      const map = {
        relay: ['appointment', 'relay_agent', 'relay_person'],
        discarded: ['discarded'],
        handoff: ['handoff'],
        later: ['later'],
        done: ['done', 'achieved'],
        achieved: ['achieved'],
        not_now: ['not_now'],
        future_yes: ['not_now'],
        opt_out: ['opt_out'],
        unsubscribe: ['unsubscribe'],
      };
      const o = outcomes.find(x => (map[kind] || []).includes(x.kind));
      return o ? this.outcomeText(o) : '';
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <div class="flex flex-col gap-1">
      <p class="m-0 text-xs text-slate-600 dark:text-slate-300">
        {{ t(isCommunicate ? 'INTRO_COMMUNICATE' : 'INTRO') }}
      </p>
      <div class="flex gap-2">
        <input
          v-model="query"
          type="text"
          class="flex-1 !mb-0"
          :placeholder="t('SEARCH')"
          :disabled="disabled"
          @input="search"
        />
        <woot-button
          size="small"
          variant="smooth"
          :is-loading="loading && !contact"
          :disabled="disabled"
          @click="asMe"
        >
          {{ t('AS_ME') }}
        </woot-button>
      </div>
      <ul
        v-if="found.length"
        class="m-0 overflow-hidden list-none border rounded-md border-slate-100 dark:border-slate-700"
      >
        <li v-for="c in found" :key="c.id">
          <button
            type="button"
            class="w-full px-2 py-1 text-sm text-left hover:bg-slate-50 dark:hover:bg-slate-700"
            @click="pick(c)"
          >
            {{ c.name }}
            <span class="text-xs text-slate-500">
              {{ c.email || c.phone_number }}
            </span>
          </button>
        </li>
      </ul>
      <p v-if="disabled" class="m-0 text-xs text-amber-700">
        {{ t('NEEDS_SETUP') }}
      </p>
      <p v-if="error" class="m-0 text-xs text-red-600">{{ error }}</p>
    </div>

    <p v-if="loading" class="m-0 text-xs text-slate-500">{{ t('LOADING') }}</p>

    <template v-if="sim && !loading">
      <p class="m-0 text-sm font-medium">
        {{
          t('FOR', {
            name: sim.contact.name || '—',
            address: sim.contact.address || t('NO_ADDRESS'),
          })
        }}
      </p>
      <ul v-if="sim.warnings.length" class="flex flex-col gap-1 m-0 list-none">
        <li
          v-for="w in sim.warnings"
          :key="w.kind"
          class="flex items-start gap-1 text-xs text-amber-700 dark:text-amber-400"
        >
          <fluent-icon icon="warning" size="14" class="mt-0.5" />
          <span>{{ warningText(w) }}</span>
        </li>
      </ul>

      <ol class="flex flex-col gap-2 m-0 list-none">
        <li
          v-for="touch in sim.touches"
          :key="touch.n"
          class="p-2 border rounded-md border-slate-100 dark:border-slate-700"
        >
          <div class="flex items-center justify-between gap-2">
            <span class="text-xs font-medium text-woot-700 dark:text-woot-300">
              {{
                touch.n === 1
                  ? t('OPENER_TITLE')
                  : t(byDate ? 'REPEAT' : 'TOUCH', { n: touch.n - 1 })
              }}
              · {{ waitText(touch) }}
            </span>
            <button
              v-if="touch.text"
              type="button"
              class="text-xs text-woot-600 hover:underline"
              @click="replyTo = touch.n"
            >
              {{ t('REPLY_HERE') }}
            </button>
          </div>
          <p class="m-0 text-[11px] text-slate-500">{{ sourceText(touch) }}</p>
          <p v-if="touch.subject" class="m-0 mt-1 text-xs font-medium">
            {{ t('SUBJECT', { subject: touch.subject }) }}
          </p>
          <p
            v-if="touch.text"
            class="m-0 mt-1 text-sm text-slate-800 dark:text-slate-100"
          >
            <WaText :text="touch.text" />
          </p>
          <p v-else class="m-0 mt-1 text-xs italic text-slate-500">
            {{ t('AI_WRITES') }}
          </p>
          <p
            v-if="touch.opener"
            class="m-0 mt-1 text-xs whitespace-pre-line text-slate-600 dark:text-slate-300"
          >
            {{ t('OPENER', { text: touch.opener }) }}
          </p>
          <p
            v-if="(touch.files || []).length"
            class="m-0 mt-1 text-[11px] text-slate-600 dark:text-slate-300"
          >
            {{ t('FILES', { names: touch.files.join(', ') }) }}
          </p>
        </li>
      </ol>
      <p
        v-if="sim.touches.length > 1 || !isCommunicate"
        class="m-0 text-xs text-slate-500"
      >
        {{ isCommunicate ? t('REPEATS_GO_ON') : t('STOPS_ON_REPLY') }}
      </p>

      <div
        v-if="sim.info"
        class="p-2 border rounded-md border-woot-100 dark:border-woot-700"
      >
        <span class="text-xs font-medium text-woot-700 dark:text-woot-300">
          {{ t('INFO') }}
        </span>
        <p v-if="sim.info.files.length" class="m-0 text-[11px] text-slate-600">
          {{ t('FILES', { names: sim.info.files.join(', ') }) }}
        </p>
        <p class="m-0 mt-1 text-sm"><WaText :text="sim.info.text" /></p>
      </div>

      <div class="flex flex-col gap-1">
        <p class="m-0 text-xs font-medium text-slate-600 dark:text-slate-300">
          {{ t('OUTCOMES_TITLE') }}
        </p>
        <ul class="flex flex-col gap-1 m-0 text-xs list-disc ltr:pl-4 rtl:pr-4">
          <li v-for="o in sim.outcomes" :key="o.kind">
            {{ outcomeText(o) }}
            <span v-if="(o.files || []).length" class="text-slate-500">
              {{ t('FILES', { names: o.files.join(', ') }) }}
            </span>
          </li>
        </ul>
      </div>

      <CampaignChat
        v-if="replyTo"
        :payload="payload"
        :opener="opener"
        :explain="explain"
      />
    </template>
  </div>
</template>
