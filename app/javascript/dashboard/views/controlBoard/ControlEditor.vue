<!--
  Tablero de control — «Ajustar meta o regla» de un indicador (el control de Bi::Controls::Evaluate): sin control es
  informativo (gris); con meta (fija, la del presupuesto o la sugerida con su historia) o sin meta (contra el periodo
  anterior, el año pasado o la tendencia), cuándo es amarillo y rojo, y qué hace en cada color (avisar o proponer una
  tarea). Los tiempos se capturan en minutos.
-->
<script>
const MODES = ['', 'goal', 'vs_previous', 'vs_last_year', 'trend'];
const ACTIONS = ['notify', 'task', 'none'];

export default {
  name: 'ControlEditor',
  props: {
    value: { type: Object, default: null },
    metric: { type: Object, default: null },
    suggested: { type: Number, default: null },
  },
  emits: ['input'],
  data() {
    return { form: this.toForm(this.value) };
  },
  computed: {
    modes() {
      return MODES;
    },
    actions() {
      return ACTIONS;
    },
    sources() {
      const list = ['fixed', 'suggested'];
      if (this.metric && this.metric.goal === 'budget')
        list.splice(1, 0, 'budget');
      return list;
    },
    flow() {
      return this.metric && this.metric.kind === 'flow';
    },
    minutes() {
      return this.metric && this.metric.unit === 'seconds';
    },
    down() {
      return this.metric && this.metric.better === 'down';
    },
  },
  watch: {
    value(next) {
      if (JSON.stringify(next) !== JSON.stringify(this.toControl()))
        this.form = this.toForm(next);
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTROL_BOARD.CONTROL.${key}`, params);
    },
    toForm(control) {
      const c = control || {};
      const goal = c.goal || {};
      const drop = c.drop || {};
      const actions = c.actions || {};
      const isMinutes = this.metric && this.metric.unit === 'seconds';
      let goalValue =
        goal.value === undefined || goal.value === null ? '' : goal.value;
      if (isMinutes && goalValue !== '') goalValue = Math.round(goalValue / 60);
      return {
        mode: c.mode || (control ? 'goal' : ''),
        source: goal.source || 'fixed',
        goal: goalValue,
        pace: !!c.pace,
        yellow: c.yellow || 90,
        red: c.red || 75,
        dropYellow: drop.yellow || 10,
        dropRed: drop.red || 20,
        actionYellow: actions.yellow || 'notify',
        actionRed: actions.red || 'task',
        frequency: c.frequency || 'daily',
      };
    },
    toControl() {
      const f = this.form;
      if (!f.mode) return null;
      const control = {
        mode: f.mode,
        actions: { yellow: f.actionYellow, red: f.actionRed },
        frequency: f.frequency,
      };
      if (f.mode === 'goal') {
        const goal = { source: f.source };
        if (f.source === 'fixed' && f.goal !== '') {
          goal.value = this.minutes ? Number(f.goal) * 60 : Number(f.goal);
        }
        control.goal = goal;
        control.yellow = Number(f.yellow);
        control.red = Number(f.red);
        if (this.flow) control.pace = f.pace;
      }
      if (f.mode.startsWith('vs_')) {
        control.drop = { yellow: Number(f.dropYellow), red: Number(f.dropRed) };
      }
      return control;
    },
    emit() {
      this.$emit('input', this.toControl());
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3 text-sm">
    <label class="flex flex-col gap-1">
      <span class="font-medium">{{ t('MODE') }}</span>
      <select v-model="form.mode" class="!mb-0" @change="emit">
        <option v-for="mode in modes" :key="mode" :value="mode">
          {{ t(`MODES.${mode || 'none'}`) }}
        </option>
      </select>
    </label>

    <template v-if="form.mode === 'goal'">
      <div class="grid grid-cols-2 gap-2">
        <label class="flex flex-col gap-1">
          <span class="font-medium">{{ t('SOURCE') }}</span>
          <select v-model="form.source" class="!mb-0" @change="emit">
            <option v-for="source in sources" :key="source" :value="source">
              {{ t(`SOURCES.${source}`) }}
            </option>
          </select>
        </label>
        <label v-if="form.source === 'fixed'" class="flex flex-col gap-1">
          <span class="font-medium">
            {{ minutes ? t('GOAL_MINUTES') : down ? t('CAP') : t('GOAL') }}
          </span>
          <input
            v-model="form.goal"
            type="number"
            min="0"
            class="!mb-0"
            @change="emit"
          />
        </label>
      </div>
      <p v-if="form.source === 'suggested'" class="m-0 text-xs text-slate-500">
        {{
          suggested !== null
            ? t('SUGGESTED_IS', { value: suggested })
            : t('SUGGESTED_HINT')
        }}
      </p>
      <label v-if="flow" class="flex items-center gap-2">
        <input
          v-model="form.pace"
          type="checkbox"
          class="!mb-0"
          @change="emit"
        />
        {{ t('PACE') }}
      </label>
      <p v-if="down" class="m-0 text-xs text-slate-500">{{ t('DOWN_HINT') }}</p>
      <div v-else class="grid grid-cols-2 gap-2">
        <label class="flex flex-col gap-1">
          <span class="font-medium">{{ t('YELLOW_UP') }}</span>
          <input
            v-model="form.yellow"
            type="number"
            min="0"
            max="100"
            class="!mb-0"
            @change="emit"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="font-medium">{{ t('RED_UP') }}</span>
          <input
            v-model="form.red"
            type="number"
            min="0"
            max="100"
            class="!mb-0"
            @change="emit"
          />
        </label>
      </div>
    </template>

    <div
      v-if="form.mode === 'vs_previous' || form.mode === 'vs_last_year'"
      class="grid grid-cols-2 gap-2"
    >
      <label class="flex flex-col gap-1">
        <span class="font-medium">{{ t('DROP_YELLOW') }}</span>
        <input
          v-model="form.dropYellow"
          type="number"
          min="0"
          class="!mb-0"
          @change="emit"
        />
      </label>
      <label class="flex flex-col gap-1">
        <span class="font-medium">{{ t('DROP_RED') }}</span>
        <input
          v-model="form.dropRed"
          type="number"
          min="0"
          class="!mb-0"
          @change="emit"
        />
      </label>
    </div>

    <template v-if="form.mode">
      <div class="grid grid-cols-2 gap-2">
        <label class="flex flex-col gap-1">
          <span class="font-medium">{{ t('ON_YELLOW') }}</span>
          <select v-model="form.actionYellow" class="!mb-0" @change="emit">
            <option v-for="action in actions" :key="action" :value="action">
              {{ t(`ACTIONS.${action}`) }}
            </option>
          </select>
        </label>
        <label class="flex flex-col gap-1">
          <span class="font-medium">{{ t('ON_RED') }}</span>
          <select v-model="form.actionRed" class="!mb-0" @change="emit">
            <option v-for="action in actions" :key="action" :value="action">
              {{ t(`ACTIONS.${action}`) }}
            </option>
          </select>
        </label>
      </div>
      <label class="flex flex-col gap-1">
        <span class="font-medium">{{ t('FREQUENCY') }}</span>
        <select v-model="form.frequency" class="!mb-0" @change="emit">
          <option value="daily">{{ t('DAILY') }}</option>
          <option value="hourly">{{ t('HOURLY') }}</option>
        </select>
      </label>
      <p class="m-0 text-xs text-slate-500">{{ t('LEARNING_HINT') }}</p>
    </template>
    <p v-else class="m-0 text-xs text-slate-500">{{ t('INFORMATIVE_HINT') }}</p>
  </div>
</template>
