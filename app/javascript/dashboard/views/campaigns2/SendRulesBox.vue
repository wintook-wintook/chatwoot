<!--
  Campaña con IA — «Reglas de envío» (2026-12-17): las cuatro juntas en un solo recuadro, en «Pruébalo y lanza» (antes el
  descanso iba en «A quién» y lo demás aquí). La campaña nace con las de su bandeja (TrackingCampaigns::SendRules,
  Ajustes › Bandejas › Reglas de envío) y aquí se cambian solo para ella: cada una distinta a la bandeja dice «Solo esta
  campaña» con «Regresar al de la bandeja», y «Usar todas las de la bandeja» las regresa juntas (también si la bandeja
  cambió después de crearla).
    form (.sync): brief.rest_days, brief.rest_all_channels, respect_working_hours, daily_cap, brief.warmup
    rules: las de la bandeja (null: sin bandeja o un canal que no las tiene) · inboxName · kind (sus tipos sin descanso)
    quick: modo rápido, solo el resumen
-->
<script>
export const KEYS = ['rest', 'hours', 'cap', 'warmup'];

export default {
  name: 'SendRulesBox',
  props: {
    form: { type: Object, required: true },
    rules: { type: Object, default: null },
    inboxName: { type: String, default: '' },
    kind: { type: String, default: '' },
    isEmail: { type: Boolean, default: false },
    quick: { type: Boolean, default: false },
  },
  emits: ['update:form'],
  computed: {
    brief() {
      return this.form.brief || {};
    },
    // Lo que trae la bandeja para este tipo de campaña (como CampaignWizard#applyInboxRules).
    inbox() {
      const r = this.rules;
      if (!r) return null;
      const exempt = (r.rest_exempt || []).includes(this.kind);
      return {
        rest: exempt ? 0 : Number(r.rest_days) || 0,
        all: !!r.rest_all_channels,
        hours: r.working_hours !== false,
        cap: r.daily_cap || '',
        warmup: this.isEmail && !!r.warmup && !!r.daily_cap,
      };
    },
    current() {
      return {
        rest: Number(this.brief.rest_days) || 0,
        all: !!this.brief.rest_all_channels,
        hours: !!this.form.respect_working_hours,
        cap: this.form.daily_cap || '',
        warmup: this.isEmail && !!this.brief.warmup,
      };
    },
    // Las que esta campaña tiene distintas a su bandeja.
    changed() {
      if (!this.inbox) return [];
      const a = this.current;
      const b = this.inbox;
      return KEYS.filter(key => {
        if (key === 'rest')
          return a.rest !== b.rest || (a.rest > 0 && a.all !== b.all);
        if (key === 'cap') return String(a.cap) !== String(b.cap);
        if (key === 'warmup') return this.isEmail && a.warmup !== b.warmup;
        return a[key] !== b[key];
      });
    },
    summary() {
      const c = this.current;
      // En modo rápido el horario va aparte, con su casilla (lo que más cambia cuándo sale).
      const parts = [
        c.rest
          ? this.t(c.all ? 'REST_ALL' : 'REST_CHANNEL', { days: c.rest })
          : this.t('NO_REST'),
        this.quick ? '' : this.t(c.hours ? 'HOURS_ON' : 'HOURS_OFF'),
        c.cap ? this.t('CAP', { n: c.cap }) : this.t('NO_CAP'),
      ].filter(Boolean);
      if (c.warmup) parts.push(this.t('WARMUP'));
      return parts.join(' · ');
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.SEND_RULES.${key}`, params);
    },
    plan(key, params) {
      return this.$t(`CAMPAIGNS2.LAUNCH_PLAN.${key}`, params);
    },
    set(changes, briefChanges = {}) {
      this.$emit('update:form', {
        ...this.form,
        ...changes,
        brief: { ...this.brief, ...briefChanges },
      });
    },
    // Una regla (o todas) como en la bandeja.
    reset(key) {
      const b = this.inbox;
      if (!b) return;
      if (key === 'rest')
        this.set({}, { rest_days: b.rest, rest_all_channels: b.all });
      if (key === 'hours') this.set({ respect_working_hours: b.hours });
      if (key === 'cap') this.set({ daily_cap: b.cap });
      if (key === 'warmup') this.set({}, { warmup: b.warmup });
    },
    resetAll() {
      const b = this.inbox;
      if (!b) return;
      this.set(
        { respect_working_hours: b.hours, daily_cap: b.cap },
        { rest_days: b.rest, rest_all_channels: b.all, warmup: b.warmup }
      );
    },
    inboxValue(key) {
      const b = this.inbox;
      if (key === 'rest')
        return b.rest
          ? this.t('REST_CHANNEL', { days: b.rest })
          : this.t('NO_REST');
      if (key === 'hours') return this.t(b.hours ? 'HOURS_ON' : 'HOURS_OFF');
      if (key === 'cap')
        return b.cap ? this.t('CAP', { n: b.cap }) : this.t('NO_CAP');
      return b.warmup ? this.t('WARMUP') : this.t('NO_WARMUP');
    },
    isChanged(key) {
      return this.changed.includes(key);
    },
    number(event) {
      return event.target.value === '' ? '' : Number(event.target.value);
    },
  },
};
</script>

<template>
  <section
    data-test="send-rules-box"
    class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
  >
    <p class="m-0 text-sm font-semibold">{{ t('BOX_TITLE') }}</p>
    <p class="m-0 text-xs text-slate-500" data-test="send-rules-from">
      {{
        inbox
          ? t(quick ? 'FROM_QUICK' : 'FROM_INBOX', { inbox: inboxName })
          : t('OWN_ONLY')
      }}
    </p>
    <p
      v-if="quick"
      class="m-0 text-sm text-slate-700 dark:text-slate-200"
      data-test="send-rules"
    >
      {{ summary }}
    </p>
    <!-- Horario -->
    <div class="flex flex-col gap-1" data-test="rule-hours">
      <label class="flex items-start gap-2 mb-0 text-sm">
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="form.respect_working_hours"
          data-test="working-hours"
          @change="set({ respect_working_hours: $event.target.checked })"
        />
        <span>
          {{ plan('HOURS') }}
          <span class="block text-xs text-slate-500">{{
            plan('HOURS_HINT')
          }}</span>
        </span>
      </label>
      <span
        v-if="isChanged('hours')"
        class="text-xs text-amber-700 dark:text-amber-400"
      >
        {{ t('OWN') }} ·
        <button
          type="button"
          class="underline"
          data-test="reset-hours"
          @click="reset('hours')"
        >
          {{ t('BACK', { value: inboxValue('hours') }) }}
        </button>
      </span>
    </div>
    <template v-if="!quick">
      <!-- Descanso entre campañas -->
      <div class="flex flex-col gap-1" data-test="rule-rest">
        <label class="flex flex-wrap items-center gap-2 mb-0 text-sm">
          {{ plan('REST') }}
          <input
            :value="brief.rest_days"
            type="number"
            min="0"
            max="90"
            class="!mb-0 !w-20"
            data-test="rest-days"
            @change="set({}, { rest_days: number($event) || 0 })"
          />
          {{ plan('REST_DAYS') }}
        </label>
        <label
          v-if="current.rest > 0"
          class="flex items-center gap-2 mb-0 text-sm"
          data-test="rest-all-channels"
        >
          <input
            type="checkbox"
            :checked="current.all"
            @change="set({}, { rest_all_channels: $event.target.checked })"
          />
          {{ t('ALL_CHANNELS') }}
        </label>
        <span
          v-if="isChanged('rest')"
          class="text-xs text-amber-700 dark:text-amber-400"
        >
          {{ t('OWN') }} ·
          <button
            type="button"
            class="underline"
            data-test="reset-rest"
            @click="reset('rest')"
          >
            {{ t('BACK', { value: inboxValue('rest') }) }}
          </button>
        </span>
      </div>
      <!-- Tope por día -->
      <div class="flex flex-col gap-1" data-test="rule-cap">
        <label class="flex flex-wrap items-center gap-2 mb-0 text-sm">
          {{ plan('CAP') }}
          <input
            :value="form.daily_cap"
            type="number"
            min="1"
            class="!mb-0 !w-28"
            :placeholder="plan('NO_CAP')"
            data-test="daily-cap"
            @change="set({ daily_cap: number($event) })"
          />
        </label>
        <span
          v-if="isChanged('cap')"
          class="text-xs text-amber-700 dark:text-amber-400"
        >
          {{ t('OWN') }} ·
          <button
            type="button"
            class="underline"
            data-test="reset-cap"
            @click="reset('cap')"
          >
            {{ t('BACK', { value: inboxValue('cap') }) }}
          </button>
        </span>
      </div>
      <!-- Correo: el tope arranca en 50 y se duplica cada día (hace falta un máximo) -->
      <div v-if="isEmail" class="flex flex-col gap-1" data-test="warmup">
        <label class="flex items-start gap-2 mb-0 text-sm">
          <input
            type="checkbox"
            class="!m-0 mt-1"
            :checked="brief.warmup"
            :disabled="!form.daily_cap"
            @change="set({}, { warmup: $event.target.checked })"
          />
          <span>
            {{ $t('CAMPAIGNS2.WHEN.WARMUP') }}
            <span class="block text-xs text-slate-500">
              {{
                $t('CAMPAIGNS2.WHEN.WARMUP_HINT', {
                  cap: form.daily_cap || '—',
                })
              }}
            </span>
            <span
              v-if="!form.daily_cap"
              class="block text-xs text-amber-700 dark:text-amber-400"
            >
              {{ plan('WARMUP_NEEDS_CAP') }}
            </span>
          </span>
        </label>
        <span
          v-if="isChanged('warmup')"
          class="text-xs text-amber-700 dark:text-amber-400"
        >
          {{ t('OWN') }} ·
          <button
            type="button"
            class="underline"
            data-test="reset-warmup"
            @click="reset('warmup')"
          >
            {{ t('BACK', { value: inboxValue('warmup') }) }}
          </button>
        </span>
      </div>
    </template>
    <p
      v-if="changed.length"
      class="flex flex-wrap items-center gap-2 m-0 text-xs text-slate-600 dark:text-slate-300"
      data-test="send-rules-changed"
    >
      {{ t('DIFFERS', { n: changed.length }) }}
      <button
        v-if="!quick"
        type="button"
        class="font-medium underline text-woot-600"
        data-test="reset-all"
        @click="resetAll"
      >
        {{ t('USE_INBOX') }}
      </button>
    </p>
  </section>
</template>
