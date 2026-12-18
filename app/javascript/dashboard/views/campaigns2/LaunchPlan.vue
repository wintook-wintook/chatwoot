<!--
  Campaña con IA — arriba de «Cuándo y lanzar»: primero la respuesta (cuándo sale de verdad y a cuántos) y debajo lo que
  la cambia: ahora u otra fecha, el horario y los límites. Fuera de horario dice el día y la hora (sends, del servidor).
  .sync: form (start, scheduled_for, ends_at, respect_working_hours, daily_cap, entry_delay_minutes, brief.warmup)
-->
<script>
import StartDate from './StartDate.vue';

export default {
  name: 'LaunchPlan',
  components: { StartDate },
  props: {
    form: { type: Object, required: true },
    // «lunes 14/12 a las 9:00»; vacío = en cuanto se lance.
    sends: { type: String, default: '' },
    // La fecha que eligieron, si por el horario sale en otra.
    asked: { type: String, default: '' },
    checked: { type: Boolean, default: false },
    // A cuántos les llega (null: no se ha contado).
    count: { type: Number, default: null },
    // Fecha mal puesta (falta, ya pasó, termina antes…).
    problem: { type: String, default: '' },
    // Ofrecer con vigencia: «Termina sola cuando vence la promoción».
    note: { type: String, default: '' },
    // Modo rápido: sin los límites.
    quick: { type: Boolean, default: false },
    isEmail: { type: Boolean, default: false },
    // Entran por automatización: se puede esperar antes del primer mensaje.
    continuous: { type: Boolean, default: false },
  },
  emits: ['update:form'],
  computed: {
    title() {
      if (this.problem) return this.problem;
      if (!this.checked) return this.t('CHECKING');
      const when = this.sends
        ? this.t('SENDS_AT', { at: this.sends })
        : this.t('SENDS_NOW');
      return this.count === null
        ? when
        : `${when} ${this.t('TO', { n: this.count })}`;
    },
    // Dijo «ahora», o una fecha, y sale después: es por el horario.
    heldText() {
      if (this.problem || !this.checked || !this.form.respect_working_hours)
        return '';
      if (this.form.start === 'later')
        return this.asked ? this.t('HELD_LATER', { at: this.asked }) : '';
      return this.sends ? this.t('HELD') : '';
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.LAUNCH_PLAN.${key}`, params);
    },
    set(changes) {
      this.$emit('update:form', { ...this.form, ...changes });
    },
    number(event) {
      return event.target.value === '' ? '' : Number(event.target.value);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <section
      class="flex flex-col gap-3 p-4 border rounded-lg border-woot-200 bg-woot-25/40 dark:bg-woot-900/10 dark:border-woot-800"
    >
      <div>
        <p
          class="m-0 text-base font-semibold"
          :class="
            problem ? 'text-red-600' : 'text-slate-800 dark:text-slate-100'
          "
          data-test="launch-when"
        >
          {{ title }}
        </p>
        <p
          v-if="heldText"
          class="m-0 text-xs text-amber-700 dark:text-amber-400"
          data-test="launch-held"
        >
          {{ heldText }}
        </p>
        <p v-if="note" class="m-0 text-xs text-slate-500">{{ note }}</p>
      </div>
      <StartDate
        :start="form.start"
        :at="form.scheduled_for"
        @change="set($event)"
      />
      <label class="flex items-start gap-2 mb-0 text-sm">
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="form.respect_working_hours"
          data-test="working-hours"
          @change="set({ respect_working_hours: $event.target.checked })"
        />
        <span>
          {{ t('HOURS') }}
          <span class="block text-xs text-slate-500">{{
            t('HOURS_HINT')
          }}</span>
        </span>
      </label>
    </section>

    <!-- Lo que falta (LaunchChecklist) va antes que los límites -->
    <slot />

    <section
      v-if="!quick"
      data-test="launch-limits"
      class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <p class="m-0 text-sm font-semibold">{{ t('LIMITS') }}</p>
      <label class="flex flex-wrap items-center gap-2 mb-0 text-sm">
        {{ t('CAP') }}
        <input
          :value="form.daily_cap"
          type="number"
          min="1"
          class="!mb-0 !w-28"
          :placeholder="t('NO_CAP')"
          @change="set({ daily_cap: number($event) })"
        />
      </label>
      <label class="flex flex-wrap items-center gap-2 mb-0 text-sm">
        {{ t('ENDS') }}
        <input
          :value="form.ends_at"
          type="datetime-local"
          class="!mb-0 !w-56"
          @change="set({ ends_at: $event.target.value })"
        />
      </label>
      <p class="m-0 text-xs text-slate-500">{{ t('ENDS_HINT') }}</p>
      <!-- Correo: el tope arranca en 50 y se duplica cada día (hace falta un máximo) -->
      <label
        v-if="isEmail"
        class="flex items-start gap-2 mb-0 text-sm"
        data-test="warmup"
      >
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="form.brief.warmup"
          :disabled="!form.daily_cap"
          @change="
            set({ brief: { ...form.brief, warmup: $event.target.checked } })
          "
        />
        <span>
          {{ $t('CAMPAIGNS2.WHEN.WARMUP') }}
          <span class="block text-xs text-slate-500">
            {{
              $t('CAMPAIGNS2.WHEN.WARMUP_HINT', { cap: form.daily_cap || '—' })
            }}
          </span>
          <span
            v-if="!form.daily_cap"
            class="block text-xs text-amber-700 dark:text-amber-400"
          >
            {{ t('WARMUP_NEEDS_CAP') }}
          </span>
        </span>
      </label>
      <label
        v-if="continuous"
        class="flex flex-wrap items-center gap-2 mb-0 text-sm"
        data-test="delay"
      >
        {{ $t('CAMPAIGNS2.WHEN.DELAY') }}
        <input
          :value="form.entry_delay_minutes"
          type="number"
          min="0"
          class="!mb-0 !w-24"
          @change="set({ entry_delay_minutes: number($event) || 0 })"
        />
        {{ $t('CAMPAIGNS2.WHEN.MINUTES') }}
      </label>
    </section>
  </div>
</template>
