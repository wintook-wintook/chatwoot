<!--
  Ajustes › Reglas de uso › Reglas a auditar (N-REGLAS): qué se revisa a cada usuario para saber
  si trabaja con orden. Cada regla se prende o apaga y, si tiene, su tolerancia (días, horas o
  veces). Agrupadas por área. Solo administradores (ver UsageRules::Catalog).
-->
<script>
import { mapGetters } from 'vuex';

const T = 'CASE_TICKETS.USAGE_RULES';
const AREAS = ['cases', 'sales', 'agenda', 'conversations'];

export default {
  name: 'UsageRulesConfig',
  data() {
    return { form: {}, isSaving: false };
  },
  computed: {
    ...mapGetters({ settings: 'caseTickets/getCaseSettings' }),
    catalog() {
      return this.settings.usage_rules_catalog || [];
    },
    saved() {
      return this.settings.usage_rules || {};
    },
    loaded() {
      return this.catalog.length > 0;
    },
    groups() {
      return AREAS.map(area => ({
        area,
        rules: this.catalog.filter(r => r.area === area),
      })).filter(g => g.rules.length);
    },
    dirty() {
      return this.catalog.some(r => {
        const f = this.form[r.key] || {};
        const s = this.saved[r.key] || {};
        return f.on !== s.on || Number(f.value) !== Number(s.value);
      });
    },
    isDefault() {
      return this.catalog.every(r => {
        const f = this.form[r.key] || {};
        return f.on === r.on && (!r.unit || Number(f.value) === r.value);
      });
    },
    invalidKeys() {
      return this.catalog
        .filter(r => r.unit && this.form[r.key] && this.form[r.key].on)
        .filter(r => {
          const v = this.form[r.key].value;
          return (
            v === '' || !Number.isInteger(Number(v)) || v < r.min || v > r.max
          );
        })
        .map(r => r.key);
    },
  },
  watch: {
    saved: { immediate: true, handler: 'reset' },
  },
  mounted() {
    this.$store.dispatch('caseTickets/fetchSettings');
  },
  methods: {
    t(key, values) {
      return this.$t(`${T}.${key}`, values);
    },
    reset() {
      const form = {};
      Object.entries(this.saved).forEach(([key, rule]) => {
        form[key] = { on: rule.on, value: rule.value };
      });
      this.form = form;
    },
    restoreDefaults() {
      const form = {};
      this.catalog.forEach(r => {
        form[r.key] = { on: r.on, value: r.unit ? r.value : null };
      });
      this.form = form;
    },
    toggle(key, on) {
      this.form = { ...this.form, [key]: { ...this.form[key], on } };
    },
    async save() {
      if (this.invalidKeys.length || this.isSaving) return;
      this.isSaving = true;
      try {
        const rules = {};
        this.catalog.forEach(r => {
          const f = this.form[r.key] || {};
          rules[r.key] = r.unit
            ? { on: !!f.on, value: Number(f.value) }
            : { on: !!f.on };
        });
        await this.$store.dispatch('caseTickets/updateSettings', {
          usage_rules: rules,
        });
        this.$emitter.emit('newToastMessage', { message: this.t('SAVED') });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.t('SAVE_ERROR'),
        });
      } finally {
        this.isSaving = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col flex-1 min-h-0">
    <div
      class="flex flex-wrap items-center flex-shrink-0 gap-3 px-6 py-3 bg-white border-b dark:bg-slate-900 border-slate-50 dark:border-slate-800/50"
    >
      <p
        class="flex-1 max-w-3xl m-0 text-sm text-slate-600 dark:text-slate-300"
      >
        {{ t('INTRO') }}
      </p>
      <div class="flex items-center gap-2 ml-auto">
        <woot-button
          variant="smooth"
          color-scheme="secondary"
          size="small"
          :disabled="isDefault"
          @click="restoreDefaults"
        >
          {{ t('RESTORE') }}
        </woot-button>
        <woot-button
          size="small"
          :is-loading="isSaving"
          :disabled="!dirty || invalidKeys.length > 0"
          data-test="usage-rules-save"
          @click="save"
        >
          {{ t('SAVE') }}
        </woot-button>
      </div>
    </div>

    <div class="flex flex-col flex-1 gap-5 px-6 py-4 overflow-y-auto">
      <p v-if="!loaded" class="m-0 text-sm text-slate-500">
        {{ t('LOADING') }}
      </p>
      <section v-for="g in groups" :key="g.area" class="max-w-3xl">
        <h2
          class="m-0 mb-2 text-xs font-semibold tracking-wide uppercase text-slate-500 dark:text-slate-400"
        >
          {{ t(`AREAS.${g.area}`) }}
        </h2>
        <div
          class="bg-white border divide-y rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700 divide-slate-100 dark:divide-slate-700"
        >
          <div
            v-for="r in g.rules"
            :key="r.key"
            class="flex flex-wrap items-center gap-3 px-4 py-3"
            :data-test="`usage-rule-${r.key}`"
          >
            <div class="flex-1 min-w-[14rem]">
              <p
                class="m-0 text-sm font-medium"
                :class="
                  form[r.key] && form[r.key].on
                    ? 'text-slate-800 dark:text-slate-100'
                    : 'text-slate-400 dark:text-slate-500'
                "
              >
                {{ t(`RULES.${r.key}.NAME`) }}
              </p>
              <p class="m-0 mt-0.5 text-xs text-slate-500 dark:text-slate-400">
                {{ t(`RULES.${r.key}.DESC`) }}
              </p>
            </div>
            <label
              v-if="r.unit && form[r.key]"
              class="flex items-center gap-2 !mb-0 text-xs text-slate-600 dark:text-slate-300"
            >
              {{ t(`TOLERANCE.${r.unit}`) }}
              <input
                v-model.number="form[r.key].value"
                type="number"
                :min="r.min"
                :max="r.max"
                :disabled="!form[r.key].on"
                class="!mb-0 !w-20 text-sm"
                :class="{ '!border-red-400': invalidKeys.includes(r.key) }"
              />
            </label>
            <woot-switch
              v-if="form[r.key]"
              :value="form[r.key].on"
              @input="on => toggle(r.key, on)"
            />
          </div>
        </div>
      </section>
    </div>
  </div>
</template>
