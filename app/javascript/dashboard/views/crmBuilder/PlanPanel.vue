<!--
  Plan-Constructor-CRM — «Así va quedando tu Kontrolya»: el plano por secciones con «Nuevo» (se crea al construir) o
  «Ya lo tienes»; se puede quitar algo o prender / apagar un módulo a mano (emite save con el plano entero). Abajo, lo que
  hará «Construir», el botón y lo de la última construcción con «Deshacer».
-->
<script>
// Los mismos colores que pone Cases::QuickSetup a las etapas.
const STAGE_COLORS = [
  '#3b82f6',
  '#8b5cf6',
  '#06b6d4',
  '#f59e0b',
  '#10b981',
  '#ef4444',
];

// 2026-12-09: las piezas de catálogo (CrmBuilder::ExtraPieces).
const EXTRA_KEYS = [
  'products',
  'canned_responses',
  'labels',
  'contract_types',
  'obligation_types',
  'contact_fields',
  'teams',
  'campaigns',
];

const WITH_ITEMS = [
  'case_types',
  'task_outcomes',
  'unit_types',
  'equipment_types',
  'surveys',
  'survey_forms',
  'appointment_types',
  'agents',
  'requests',
  'features',
  ...EXTRA_KEYS,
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
        !this.plan.working_hours &&
        !this.plan.escalation &&
        !this.plan.company_tone &&
        !this.plan.format_notes &&
        !this.plan.examples
      );
    },
    // Igual que CrmBuilder::Diff#required_modules: los tipos de unidad o de equipo NUEVOS necesitan su módulo prendido
    // (los que la cuenta ya tiene no).
    requiredModules() {
      const now = this.state.snapshot || {};
      const fresh = key =>
        (this.plan[key] || []).filter(p => !(now[key] || []).includes(p))
          .length;
      const haveTypes = (now.appointment_types || []).map(a =>
        a.name.toLowerCase()
      );
      return {
        unit_sales: !!fresh('unit_types'),
        workshop: !!fresh('equipment_types'),
        surveys:
          !!fresh('surveys') ||
          (this.state.changes || []).some(c => c.area === 'survey_forms'),
        // Un tipo de cita nuevo con página de reservas prende Agenda avanzada.
        booking_pro: (this.plan.appointment_types || []).some(
          a => a.public && !haveTypes.includes(a.name.toLowerCase())
        ),
      };
    },
    // Al construir se activa el taller y nadie ha dicho qué equipos recibe: sin eso no podrá recibir.
    workshopNeedsTypes() {
      const setup = (this.state.changes || []).some(
        c => c.area === 'workshop_setup'
      );
      const now = (this.state.snapshot && this.state.snapshot.workshop) || {};
      return (
        setup &&
        !(this.plan.equipment_types || []).length &&
        !now.equipment_types
      );
    },
    accountId() {
      return this.$route.params.accountId;
    },
    // «Tus siguientes 3 pasos»: después de construir y mientras falte alguno.
    pendingSteps() {
      const steps = this.state.next_steps || [];
      return steps.length > 0 && steps.some(step => !step.done);
    },
    extraKeys() {
      return EXTRA_KEYS;
    },
    moduleKeys() {
      return Object.keys(this.state.modules || {});
    },
    // 2026-12-09: el tono de «Cómo habla tu empresa».
    companyTone() {
      const tone = this.plan.company_tone;
      return tone ? this.t(`TONES.${tone}`) : '';
    },
    escalation() {
      const times = this.plan.escalation;
      if (!times) return '';
      return this.t('ESCALATION_TEXT', {
        one: times.level1_minutes,
        two: times.level2_minutes,
      });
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
    // Encuesta con preguntas propias (2026-12-18): se crea, se actualiza o ya la tiene igual.
    formStatus(form) {
      const change = (this.state.changes || []).find(
        c =>
          c.area === 'survey_forms' &&
          String(c.name).toLowerCase() === form.name.toLowerCase()
      );
      if (!change) return 'HAVE';
      return change.action === 'update' ? 'UPDATE' : 'NEW';
    },
    isNew(area, key) {
      return !!this.newNames[`${area}:${String(key).toLowerCase()}`];
    },
    // Las plantillas con su nombre («Autos», no «car»).
    presetName(area, key) {
      return (this.state.presets?.[area] || {})[key] || key;
    },
    // Cómo se llama un renglón de una pieza de catálogo (igual que CrmBuilder::ExtraPieces name).
    extraName(area, row) {
      if (typeof row === 'string') return this.presetName(area, row);
      return row.name || row.question || '';
    },
    extraDetail(area, row) {
      if (area === 'products') {
        const price =
          Number(row.price) > 0 ? `$${row.price}` : this.t('NO_PRICE');
        return row.minutes ? `${price} · ${row.minutes} min` : price;
      }
      if (area === 'canned_responses') return row.answer;
      if (area === 'campaigns') return this.t(`CAMPAIGN_KINDS.${row.kind}`);
      return '';
    },
    dropExamples() {
      this.$emit('save', { ...this.plan, examples: false });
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
    // Las de espera y resultado que agrega la clase (Ganada, Perdida…), para la vista de tablero.
    fixedStages(type) {
      return (this.state.fixed_stages || {})[type.case_class] || [];
    },
    stageColor(index) {
      return STAGE_COLORS[index % STAGE_COLORS.length];
    },
    // Prendido: lo pide una pieza, el plano o ya lo tiene (salvo que lo haya apagado aquí a mano).
    moduleOn(key) {
      if (this.requiredModules[key]) return true;
      if ((this.plan.modules_off || []).includes(key)) return false;
      const now = (this.state.snapshot && this.state.snapshot.modules) || {};
      return !!((this.plan.modules && this.plan.modules[key]) || now[key]);
    },
    moduleTitle(key) {
      const about = this.state.modules[key].about;
      return this.requiredModules[key]
        ? `${about} ${this.t('REQUIRED')}`
        : about;
    },
    // Apagarlo a mano queda anotado (modules_off): es lo único que «Construir» apaga.
    toggleModule(key) {
      const on = !this.moduleOn(key);
      const modules = { ...(this.plan.modules || {}), [key]: on };
      const off = (this.plan.modules_off || []).filter(k => k !== key);
      if (!on) off.push(key);
      this.$emit('save', { ...this.plan, modules, modules_off: off });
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
    appointmentLabel(type) {
      const parts = [
        type.services.length
          ? this.t('BY_SERVICES')
          : this.t('MINUTES', { n: type.minutes }),
      ];
      if (type.hosts.length) parts.push(type.hosts.join(', '));
      if (type.public) parts.push(this.t('BOOKING_PAGE'));
      return parts.join(' · ');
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

    <!-- Después de construir: lo que falta para que ya le sirva -->
    <div
      v-if="pendingSteps"
      class="p-3 border rounded-lg bg-woot-25 border-woot-100 dark:bg-woot-900/20 dark:border-woot-800"
    >
      <h3 class="m-0 mb-1 text-sm font-semibold">
        {{ t('NEXT_STEPS.TITLE') }}
      </h3>
      <router-link
        v-for="step in state.next_steps"
        :key="step.key"
        :to="`/app/accounts/${accountId}/${step.path}`"
        class="flex items-start gap-2 py-1 text-sm text-slate-700 dark:text-slate-200 hover:text-woot-600"
      >
        <fluent-icon
          :icon="step.done ? 'checkmark-circle' : 'arrow-right'"
          size="16"
          class="flex-shrink-0 mt-0.5"
          :class="step.done ? 'text-green-600' : 'text-woot-500'"
        />
        <span :class="step.done ? 'line-through text-slate-400' : ''">
          {{ t(`NEXT_STEPS.${step.key}`) }}
        </span>
      </router-link>
    </div>

    <!-- Módulos -->
    <div>
      <h3 class="m-0 text-sm font-medium">{{ t('SECTIONS.modules') }}</h3>
      <p class="m-0 mb-1 text-xs text-slate-500">{{ t('MODULES_HINT') }}</p>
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
        <span class="flex-1 min-w-0">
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
          <!-- Así se verá su tablero: las etapas del avance y, en gris, las de espera y resultado que van solas -->
          <span class="flex max-w-full gap-1 pb-1 mt-1 overflow-x-auto">
            <span
              v-for="(stage, n) in type.stages"
              :key="`s${n}`"
              class="flex-shrink-0 px-2 py-1 text-xs border-t-2 rounded bg-slate-50 dark:bg-slate-700 min-w-[5.5rem]"
              :style="{ borderTopColor: stageColor(n) }"
            >
              {{ stage }}
            </span>
            <span
              v-for="stage in fixedStages(type)"
              :key="`f${stage}`"
              class="flex-shrink-0 px-2 py-1 text-xs rounded text-slate-400 bg-slate-25 dark:bg-slate-800 min-w-[5rem]"
            >
              {{ stage }}
            </span>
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
        'surveys',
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

    <!-- Encuestas con sus preguntas (2026-12-18) -->
    <div v-if="(plan.survey_forms || []).length" data-test="plan-survey_forms">
      <h3 class="m-0 mb-1 text-sm font-medium">
        {{ t('SECTIONS.survey_forms') }}
      </h3>
      <div
        v-for="(form, i) in plan.survey_forms"
        :key="form.name"
        class="flex items-start justify-between gap-2 py-1 text-sm border-b border-slate-50 dark:border-slate-700"
      >
        <span class="flex-1 min-w-0">
          <span class="font-medium">{{ form.name }}</span>
          <span
            class="ml-1 text-xs"
            :class="
              formStatus(form) === 'HAVE' ? 'text-slate-500' : 'text-green-700'
            "
          >
            {{ t(formStatus(form)) }}
          </span>
          <span class="block text-xs text-slate-500">
            {{ t('QUESTIONS_COUNT', { n: form.questions.length }) }}
          </span>
        </span>
        <button
          type="button"
          class="text-xs text-slate-400 hover:text-red-600"
          @click="remove('survey_forms', i)"
        >
          {{ t('REMOVE') }}
        </button>
      </div>
    </div>

    <!-- Tipos de cita (con sus servicios y quién atiende) -->
    <div v-if="(plan.appointment_types || []).length">
      <h3 class="m-0 mb-1 text-sm font-medium">
        {{ t('SECTIONS.appointment_types') }}
      </h3>
      <div
        v-for="(type, i) in plan.appointment_types"
        :key="type.name"
        class="flex items-start justify-between gap-2 py-1 text-sm border-b border-slate-50 dark:border-slate-700"
      >
        <span class="flex-1 min-w-0">
          <span class="font-medium">{{ type.name }}</span>
          <span
            class="ml-1 text-xs"
            :class="
              isNew('appointment_types', type.name)
                ? 'text-green-700'
                : 'text-slate-500'
            "
          >
            {{ isNew('appointment_types', type.name) ? t('NEW') : t('HAVE') }}
          </span>
          <span class="block text-xs text-slate-500">
            {{ appointmentLabel(type) }}
          </span>
          <span
            v-if="type.services.length"
            class="block text-xs text-slate-500"
          >
            {{ type.services.join(', ') }}
          </span>
        </span>
        <button
          type="button"
          class="text-xs text-slate-400 hover:text-red-600"
          @click="remove('appointment_types', i)"
        >
          {{ t('REMOVE') }}
        </button>
      </div>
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

    <!-- Piezas de catálogo (2026-12-09): productos, respuestas, etiquetas, contratos, obligaciones, datos, equipos, campañas -->
    <div
      v-for="area in extraKeys"
      v-show="(plan[area] || []).length"
      :key="area"
      :data-test="`plan-${area}`"
    >
      <h3 class="m-0 mb-1 text-sm font-medium">{{ t(`SECTIONS.${area}`) }}</h3>
      <div
        v-for="(row, i) in plan[area] || []"
        :key="extraName(area, row)"
        class="flex items-start justify-between gap-2 py-0.5 text-sm"
      >
        <span class="flex-1 min-w-0">
          {{ extraName(area, row) }}
          <span
            class="ml-1 text-xs"
            :class="
              isNew('extras', extraName(area, row))
                ? 'text-green-700'
                : 'text-slate-500'
            "
          >
            {{ isNew('extras', extraName(area, row)) ? t('NEW') : t('HAVE') }}
          </span>
          <span
            v-if="extraDetail(area, row)"
            class="block text-xs truncate text-slate-500"
          >
            {{ extraDetail(area, row) }}
          </span>
        </span>
        <button
          type="button"
          class="text-xs text-slate-400 hover:text-red-600"
          @click="remove(area, i)"
        >
          {{ t('REMOVE') }}
        </button>
      </div>
    </div>

    <!-- El ejemplo para aprender -->
    <div v-if="plan.examples" data-test="plan-examples">
      <h3 class="m-0 mb-1 text-sm font-medium">{{ t('SECTIONS.examples') }}</h3>
      <div class="flex items-start justify-between gap-2 text-sm">
        <span>{{ t('EXAMPLES_TEXT') }}</span>
        <button
          type="button"
          class="text-xs text-slate-400 hover:text-red-600"
          @click="dropExamples"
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

    <!-- Escalamiento (2026-12-08) -->
    <div v-if="escalation">
      <h3 class="m-0 mb-1 text-sm font-medium">
        {{ t('SECTIONS.escalation') }}
      </h3>
      <p class="m-0 text-sm">{{ escalation }}</p>
    </div>

    <!-- Tono de la empresa (2026-12-09) -->
    <div v-if="companyTone" data-test="plan-company-tone">
      <h3 class="m-0 mb-1 text-sm font-medium">
        {{ t('SECTIONS.company_tone') }}
      </h3>
      <p class="m-0 text-sm">{{ companyTone }}</p>
    </div>

    <!-- Formato de los mensajes (2026-12-09) -->
    <div v-if="plan.format_notes" data-test="plan-format-notes">
      <h3 class="m-0 mb-1 text-sm font-medium">
        {{ t('SECTIONS.format_notes') }}
      </h3>
      <p class="m-0 text-sm">{{ plan.format_notes }}</p>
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
      <p
        v-if="workshopNeedsTypes"
        class="m-0 mb-2 text-xs text-amber-700"
        data-test="workshop-needs-types"
      >
        {{ t('WORKSHOP_NEEDS_TYPES', { name }) }}
      </p>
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
