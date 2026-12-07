<!--
  Plan-Constructor-CRM — «Así va quedando tu Kontrolya»: el plano por secciones con «Nuevo» (se crea al construir) o
  «Ya lo tienes»; se puede quitar algo o prender / apagar un módulo a mano (emite save con el plano entero). Abajo, lo que
  hará «Construir», el botón y lo de la última construcción con «Deshacer».
-->
<script>
const WITH_ITEMS = [
  'case_types',
  'task_outcomes',
  'unit_types',
  'equipment_types',
  'agents',
  'requests',
  'features',
];

export default {
  name: 'PlanPanel',
  props: {
    state: { type: Object, required: true },
    name: { type: String, default: 'Dali' },
    building: { type: Boolean, default: false },
    lastResult: { type: Object, default: null },
  },
  emits: ['save', 'build', 'undo'],
  computed: {
    plan() {
      return this.state.plan || {};
    },
    // Lo que se crearía, por área y nombre (para la etiqueta «Nuevo»).
    newNames() {
      const map = {};
      (this.state.changes || []).forEach(change => {
        const key = change.name || change.key;
        map[`${change.area}:${String(key).toLowerCase()}`] = true;
      });
      return map;
    },
    // En la plantilla no va «?.»: el webpack del servidor no lo entiende ahí (la pantalla no abría).
    hasReasons() {
      const reasons = this.plan.reasons || {};
      return !!((reasons.won || []).length || (reasons.lost || []).length);
    },
    isEmpty() {
      return (
        !WITH_ITEMS.some(key => (this.plan[key] || []).length) &&
        !this.hasReasons &&
        !this.plan.working_hours
      );
    },
    // Igual que CrmBuilder::Diff#required_modules: los tipos de unidad o de equipo NUEVOS necesitan su módulo prendido
    // (los que la cuenta ya tiene no).
    requiredModules() {
      const now = this.state.snapshot || {};
      const fresh = key =>
        (this.plan[key] || []).filter(p => !(now[key] || []).includes(p))
          .length;
      return {
        unit_sales: !!fresh('unit_types'),
        workshop: !!fresh('equipment_types'),
      };
    },
    moduleKeys() {
      return Object.keys(this.state.modules || {});
    },
    hours() {
      const hours = this.plan.working_hours;
      if (!hours) return '';
      const days = hours.days.map(d => this.t(`DAYS.D${d}`)).join(', ');
      return `${days} · ${hours.open} – ${hours.close}`;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CRM_BUILDER.${key}`, params);
    },
    isNew(area, key) {
      return !!this.newNames[`${area}:${String(key).toLowerCase()}`];
    },
    // Las plantillas con su nombre («Autos», no «car»).
    presetName(area, key) {
      return (this.state.presets?.[area] || {})[key] || key;
    },
    remove(area, index) {
      const list = [...(this.plan[area] || [])];
      list.splice(index, 1);
      this.$emit('save', { ...this.plan, [area]: list });
    },
    removeReason(outcome, index) {
      const list = [...(this.plan.reasons?.[outcome] || [])];
      list.splice(index, 1);
      this.$emit('save', {
        ...this.plan,
        reasons: { ...this.plan.reasons, [outcome]: list },
      });
    },
    moduleOn(key) {
      return !!(
        (this.plan.modules && this.plan.modules[key]) ||
        this.requiredModules[key]
      );
    },
    moduleTitle(key) {
      const about = this.state.modules[key].about;
      return this.requiredModules[key]
        ? `${about} ${this.t('REQUIRED')}`
        : about;
    },
    toggleModule(key) {
      const modules = { ...(this.plan.modules || {}) };
      modules[key] = !modules[key];
      this.$emit('save', { ...this.plan, modules });
    },
    moduleChange(key) {
      return (this.state.changes || []).find(
        c => c.area === 'modules' && c.key === key
      );
    },
    // Lo que ya existe en Kontrolya: su nombre y dónde se usa (state.features, del servidor).
    featureInfo(key) {
      return (this.state.features || {})[key] || { title: key };
    },
    agentLabel(agent) {
      return `${agent.name} · ${this.t(`AGENT_KINDS.${agent.kind}`)}`;
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col min-h-0 gap-3 p-4 overflow-y-auto bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
  >
    <div>
      <h2 class="m-0 text-base font-semibold">{{ t('PLAN') }}</h2>
      <p class="m-0 text-xs text-slate-500">{{ t('PLAN_HINT') }}</p>
    </div>

    <!-- Módulos -->
    <div>
      <h3 class="m-0 mb-1 text-sm font-medium">{{ t('SECTIONS.modules') }}</h3>
      <div class="flex flex-wrap gap-2">
        <button
          v-for="key in moduleKeys"
          :key="key"
          type="button"
          class="px-3 py-1 text-xs border rounded-full"
          :class="
            moduleOn(key)
              ? 'bg-woot-500 text-white border-woot-500'
              : 'border-slate-200 text-slate-600 dark:border-slate-600 dark:text-slate-300'
          "
          :title="moduleTitle(key)"
          @click="toggleModule(key)"
        >
          {{ state.modules[key].name }}
          <span v-if="moduleChange(key)" class="ml-1 font-semibold">
            ·
            {{
              moduleChange(key).action === 'on' ? t('TURNS_ON') : t('TURNS_OFF')
            }}
          </span>
        </button>
      </div>
    </div>

    <p v-if="isEmpty" class="m-0 text-sm text-slate-500">
      {{ t('EMPTY', { name }) }}
    </p>

    <!-- Procesos -->
    <div v-if="(plan.case_types || []).length">
      <h3 class="m-0 mb-1 text-sm font-medium">
        {{ t('SECTIONS.case_types') }}
      </h3>
      <div
        v-for="(type, i) in plan.case_types"
        :key="type.name"
        class="flex items-start justify-between gap-2 py-1 text-sm border-b border-slate-50 dark:border-slate-700"
      >
        <span>
          <span class="font-medium">{{ type.name }}</span>
          <span
            class="ml-1 text-xs"
            :class="
              isNew('case_types', type.name)
                ? 'text-green-700'
                : 'text-slate-500'
            "
          >
            {{ isNew('case_types', type.name) ? t('NEW') : t('HAVE') }}
          </span>
          <span class="block text-xs text-slate-500">
            {{ type.stages.join(' → ') }}
          </span>
        </span>
        <button
          type="button"
          class="text-xs text-slate-400 hover:text-red-600"
          @click="remove('case_types', i)"
        >
          {{ t('REMOVE') }}
        </button>
      </div>
    </div>

    <!-- Motivos -->
    <div v-if="hasReasons">
      <h3 class="m-0 mb-1 text-sm font-medium">{{ t('SECTIONS.reasons') }}</h3>
      <div v-for="outcome in ['won', 'lost']" :key="outcome" class="text-sm">
        <span class="text-xs text-slate-500">
          {{ outcome === 'won' ? t('WON') : t('LOST') }}:
        </span>
        <span
          v-for="(label, i) in plan.reasons[outcome] || []"
          :key="label"
          class="inline-flex items-center gap-1 px-2 m-0.5 text-xs rounded-full bg-slate-50 dark:bg-slate-700"
        >
          {{ label }}
          <span v-if="isNew('reasons', label)" class="text-green-700">•</span>
          <button
            type="button"
            class="text-slate-400 hover:text-red-600"
            :title="t('REMOVE')"
            @click="removeReason(outcome, i)"
          >
            <fluent-icon icon="dismiss" size="10" />
          </button>
        </span>
      </div>
    </div>

    <!-- Listas simples -->
    <div
      v-for="area in [
        'task_outcomes',
        'unit_types',
        'equipment_types',
        'requests',
      ]"
      v-show="(plan[area] || []).length"
      :key="area"
    >
      <h3 class="m-0 mb-1 text-sm font-medium">{{ t(`SECTIONS.${area}`) }}</h3>
      <span
        v-for="(item, i) in plan[area] || []"
        :key="item"
        class="inline-flex items-center gap-1 px-2 m-0.5 text-xs rounded-full bg-slate-50 dark:bg-slate-700"
      >
        {{ presetName(area, item) }}
        <span v-if="isNew(area, item)" class="text-green-700">•</span>
        <button
          type="button"
          class="text-slate-400 hover:text-red-600"
          :title="t('REMOVE')"
          @click="remove(area, i)"
        >
          <fluent-icon icon="dismiss" size="10" />
        </button>
      </span>
    </div>

    <!-- Agentes -->
    <div v-if="(plan.agents || []).length">
      <h3 class="m-0 mb-1 text-sm font-medium">{{ t('SECTIONS.agents') }}</h3>
      <div
        v-for="(agent, i) in plan.agents"
        :key="agent.name"
        class="flex items-start justify-between gap-2 text-sm"
      >
        <span>
          {{ agentLabel(agent) }}
          <span
            v-if="isNew('agents', agent.name)"
            class="block text-xs text-slate-500"
          >
            {{ t('NEW') }}: {{ t('AGENT_OFF') }}
          </span>
        </span>
        <button
          type="button"
          class="text-xs text-slate-400 hover:text-red-600"
          @click="remove('agents', i)"
        >
          {{ t('REMOVE') }}
        </button>
      </div>
    </div>

    <!-- Ya existe en Kontrolya (no se construye: se usa en su pantalla) -->
    <div v-if="(plan.features || []).length">
      <h3 class="m-0 mb-1 text-sm font-medium">{{ t('SECTIONS.features') }}</h3>
      <div
        v-for="(key, i) in plan.features"
        :key="key"
        class="flex items-start justify-between gap-2 text-sm"
      >
        <span>
          {{ featureInfo(key).title }}
          <span
            v-if="featureInfo(key).where"
            class="block text-xs text-slate-500"
          >
            {{ t('FEATURE_WHERE', { where: featureInfo(key).where }) }}
          </span>
        </span>
        <button
          type="button"
          class="text-xs text-slate-400 hover:text-red-600"
          @click="remove('features', i)"
        >
          {{ t('REMOVE') }}
        </button>
      </div>
    </div>

    <!-- Horario -->
    <div v-if="hours">
      <h3 class="m-0 mb-1 text-sm font-medium">
        {{ t('SECTIONS.working_hours') }}
      </h3>
      <p class="m-0 text-sm">{{ hours }}</p>
    </div>

    <!-- Construir -->
    <div
      class="p-3 mt-auto rounded-lg bg-slate-25 dark:bg-slate-900 border border-slate-100 dark:border-slate-700"
    >
      <h3 class="m-0 mb-1 text-sm font-semibold">{{ t('CHANGES') }}</h3>
      <p v-if="!state.changes.length" class="m-0 text-xs text-slate-500">
        {{ t('NO_CHANGES') }}
      </p>
      <ul
        v-else
        class="m-0 mb-2 pl-4 text-xs text-slate-700 dark:text-slate-200"
      >
        <li v-for="change in state.changes" :key="change.label">
          {{ change.label }}
        </li>
      </ul>
      <woot-button
        :disabled="!state.changes.length"
        :is-loading="building"
        @click="$emit('build')"
      >
        {{ t('BUILD') }}
      </woot-button>

      <div
        v-if="lastResult"
        class="mt-3 text-xs"
        :class="
          lastResult.kind === 'built' ? 'text-green-800' : 'text-slate-700'
        "
      >
        <p class="m-0 font-medium">
          {{ lastResult.kind === 'built' ? t('BUILT') : t('UNDONE') }}
        </p>
        <ul class="m-0 pl-4">
          <li v-for="line in lastResult.done || []" :key="line">{{ line }}</li>
        </ul>
        <p
          v-for="line in lastResult.skipped || []"
          :key="line"
          class="m-0 text-amber-700"
        >
          {{ t('SKIPPED') }}: {{ line }}
        </p>
      </div>
      <div v-if="state.last_built" class="flex items-center gap-2 mt-3">
        <span class="text-xs text-slate-500">
          {{
            t('LAST_BUILT', {
              date: new Date(state.last_built.built_at).toLocaleString(),
            })
          }}
        </span>
        <woot-button
          size="small"
          variant="clear"
          color-scheme="alert"
          :is-loading="building"
          @click="$emit('undo')"
        >
          {{ t('UNDO') }}
        </woot-button>
      </div>
    </div>
  </section>
</template>
