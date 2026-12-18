<script>
// Reglas de envío de campañas (2026-12-15) — PESTAÑA DE UNA BANDEJA DE WHATSAPP O CORREO
// Las buenas prácticas de envío por canal, cada una con por qué y lo recomendado (para explicárselo al cliente). Cada
// campaña NUEVA de esta bandeja nace con ellas; en la campaña se pueden cambiar solo para ella
// (TrackingCampaigns::SendRules). Las ve todos; las guarda el Administrador.
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import SettingsSection from 'dashboard/components/SettingsSection.vue';
import CampaignRulesAPI from 'dashboard/api/campaignRules';

const T = 'INBOX_MGMT.CAMPAIGN_RULES';

export default {
  components: { SettingsSection },
  props: {
    inbox: { type: Object, default: () => ({}) },
  },
  setup() {
    const { isAdmin } = useAdmin();
    return { isAdmin };
  },
  data() {
    return { form: null, kinds: [], email: false, saving: false };
  },
  computed: {
    channel() {
      return this.email ? 'EMAIL' : 'WHATSAPP';
    },
  },
  watch: {
    inbox: 'load',
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      try {
        const { data } = await CampaignRulesAPI.show(this.inbox.id);
        this.form = {
          ...data.rules,
          rest_exempt: [...(data.rules.rest_exempt || [])],
        };
        this.kinds = data.kinds;
        this.email = data.email;
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      }
    },
    exempt(kind) {
      return this.form.rest_exempt.includes(kind);
    },
    toggleExempt(kind) {
      this.form.rest_exempt = this.exempt(kind)
        ? this.form.rest_exempt.filter(k => k !== kind)
        : [...this.form.rest_exempt, kind];
    },
    async save() {
      this.saving = true;
      try {
        const { data } = await CampaignRulesAPI.update(this.inbox.id, {
          ...this.form,
          daily_cap: this.form.daily_cap || null,
        });
        this.form = {
          ...data.rules,
          rest_exempt: [...(data.rules.rest_exempt || [])],
        };
        useAlert(this.t('SAVED'));
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div class="mx-8">
    <SettingsSection :title="t('TITLE')" :sub-title="t('SUBTITLE')">
      <p v-if="!form" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
      <div v-else class="flex flex-col gap-4" data-test="campaign-rules-form">
        <!-- Descanso entre campañas -->
        <section
          class="flex flex-col gap-2 p-3 rounded-lg bg-slate-50 dark:bg-slate-800"
        >
          <h4 class="m-0 text-sm font-semibold">{{ t('REST.TITLE') }}</h4>
          <label class="flex flex-wrap items-center gap-2 mb-0 text-sm">
            {{ t('REST.LABEL') }}
            <input
              v-model.number="form.rest_days"
              type="number"
              min="0"
              max="90"
              class="!mb-0 !w-20"
              :disabled="!isAdmin"
              data-test="rules-rest-days"
            />
            {{ t('REST.DAYS') }}
          </label>
          <label class="flex items-center gap-2 mb-0 text-sm">
            <input
              v-model="form.rest_all_channels"
              type="checkbox"
              :disabled="!isAdmin"
            />
            {{ t('REST.ALL_CHANNELS') }}
          </label>
          <span class="text-xs text-slate-600 dark:text-slate-300">
            {{ t('REST.EXEMPT') }}
          </span>
          <div class="flex flex-wrap gap-3">
            <label
              v-for="kind in kinds"
              :key="kind"
              class="flex items-center gap-1 mb-0 text-sm"
            >
              <input
                type="checkbox"
                :checked="exempt(kind)"
                :disabled="!isAdmin"
                :data-test="`rules-exempt-${kind}`"
                @change="toggleExempt(kind)"
              />
              {{ $t(`CAMPAIGNS2.KINDS.${kind}.TITLE`) }}
            </label>
          </div>
          <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
            {{ t('REST.WHY') }}
          </p>
          <p class="m-0 text-xs text-woot-600" data-test="rules-rest-tip">
            {{ t(`TIPS.${channel}.REST`) }}
          </p>
        </section>

        <!-- Horario hábil -->
        <section
          class="flex flex-col gap-2 p-3 rounded-lg bg-slate-50 dark:bg-slate-800"
        >
          <label class="flex items-center gap-2 mb-0 text-sm font-semibold">
            <input
              v-model="form.working_hours"
              type="checkbox"
              :disabled="!isAdmin"
            />
            {{ t('HOURS.TITLE') }}
          </label>
          <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
            {{ t('HOURS.WHY') }}
          </p>
          <p class="m-0 text-xs text-woot-600">
            {{ t(`TIPS.${channel}.HOURS`) }}
          </p>
        </section>

        <!-- Tope por día -->
        <section
          class="flex flex-col gap-2 p-3 rounded-lg bg-slate-50 dark:bg-slate-800"
        >
          <h4 class="m-0 text-sm font-semibold">{{ t('CAP.TITLE') }}</h4>
          <label class="flex flex-wrap items-center gap-2 mb-0 text-sm">
            {{ t('CAP.LABEL') }}
            <input
              v-model.number="form.daily_cap"
              type="number"
              min="1"
              class="!mb-0 !w-28"
              :placeholder="t('CAP.NONE')"
              :disabled="!isAdmin"
              data-test="rules-daily-cap"
            />
          </label>
          <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
            {{ t('CAP.WHY') }}
          </p>
          <p class="m-0 text-xs text-woot-600">
            {{ t(`TIPS.${channel}.CAP`) }}
          </p>
        </section>

        <!-- Correo: calentar el dominio -->
        <section
          v-if="email"
          class="flex flex-col gap-2 p-3 rounded-lg bg-slate-50 dark:bg-slate-800"
        >
          <label class="flex items-center gap-2 mb-0 text-sm font-semibold">
            <input
              v-model="form.warmup"
              type="checkbox"
              :disabled="!isAdmin || !form.daily_cap"
              data-test="rules-warmup"
            />
            {{ t('WARMUP.TITLE') }}
          </label>
          <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
            {{ t('WARMUP.WHY') }}
          </p>
          <p v-if="!form.daily_cap" class="m-0 text-xs text-amber-700">
            {{ t('WARMUP.NEEDS_CAP') }}
          </p>
        </section>

        <ul
          class="flex flex-col gap-1 p-0 pl-4 m-0 text-xs list-disc text-slate-600 dark:text-slate-300"
        >
          <li>{{ t('HOW.NEW') }}</li>
          <li>{{ t('HOW.OWN') }}</li>
          <li>{{ t('HOW.OLD') }}</li>
        </ul>

        <woot-button
          v-if="isAdmin"
          class="self-start"
          :is-loading="saving"
          data-test="rules-save"
          @click="save"
        >
          {{ t('SAVE') }}
        </woot-button>
        <p v-else class="m-0 text-xs text-slate-500">{{ t('ONLY_ADMIN') }}</p>
      </div>
    </SettingsSection>
  </div>
</template>
