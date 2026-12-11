<!--
  Plan-Encuestas — qué pasa después de contestar: calificación baja → caso de recuperación (tipo, para quién, plazo) y
  promotor → reseña (liga de Google) y referido. Edita settings en su lugar.
-->
<script>
import { mapGetters } from 'vuex';

export default {
  name: 'SurveyAfter',
  props: {
    settings: { type: Object, required: true },
    caseTypes: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
  },
  computed: {
    ...mapGetters({ users: 'agents/getAgents' }),
    low() {
      return this.settings.low;
    },
    promoter() {
      return this.settings.promoter;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    set(target, key, value) {
      this.$set(target, key, value === '' ? null : value);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <section class="flex flex-col gap-2">
      <h3 class="m-0 text-sm font-semibold">{{ t('AFTER.LOW_TITLE') }}</h3>
      <p class="m-0 text-xs text-slate-500">{{ t('AFTER.LOW_HINT') }}</p>
      <label class="text-sm">
        {{ t('AFTER.CASE_TYPE') }}
        <select
          :value="low.case_type_id || ''"
          class="!mb-0"
          :disabled="!canEdit"
          @change="set(low, 'case_type_id', $event.target.value)"
        >
          <option value="">{{ t('AFTER.NO_CASE') }}</option>
          <option v-for="type in caseTypes" :key="type.id" :value="type.id">
            {{ type.name }}
          </option>
        </select>
      </label>
      <template v-if="low.case_type_id">
        <label class="text-sm">
          {{ t('AFTER.ASSIGNEE') }}
          <select
            :value="low.assignee || 'evaluated'"
            class="!mb-0"
            :disabled="!canEdit"
            @change="set(low, 'assignee', $event.target.value)"
          >
            <option
              v-for="key in ['evaluated', 'owner', 'user']"
              :key="key"
              :value="key"
            >
              {{ t(`AFTER.ASSIGNEES.${key}`) }}
            </option>
          </select>
        </label>
        <label v-if="low.assignee === 'user'" class="text-sm">
          {{ t('AFTER.USER') }}
          <select
            :value="low.user_id || ''"
            class="!mb-0"
            :disabled="!canEdit"
            @change="set(low, 'user_id', $event.target.value)"
          >
            <option v-for="user in users" :key="user.id" :value="user.id">
              {{ user.name }}
            </option>
          </select>
        </label>
        <label class="text-sm">
          {{ t('AFTER.HOURS') }}
          <input
            :value="low.hours || 48"
            type="number"
            min="1"
            class="!mb-0 !w-24"
            :disabled="!canEdit"
            @input="set(low, 'hours', $event.target.value)"
          />
        </label>
      </template>
    </section>

    <section class="flex flex-col gap-2">
      <h3 class="m-0 text-sm font-semibold">{{ t('AFTER.PROMOTER_TITLE') }}</h3>
      <label class="text-sm">
        {{ t('AFTER.REVIEW_URL') }}
        <input
          type="text"
          :value="promoter.review_url"
          class="!mb-0"
          :placeholder="t('AFTER.REVIEW_PLACEHOLDER')"
          :disabled="!canEdit"
          @input="set(promoter, 'review_url', $event.target.value)"
        />
      </label>
      <label class="flex items-center gap-2 text-sm">
        <input
          :checked="!!promoter.referral"
          type="checkbox"
          :disabled="!canEdit"
          @change="set(promoter, 'referral', $event.target.checked)"
        />
        {{ t('AFTER.REFERRAL') }}
      </label>
      <label class="text-sm">
        {{ t('FIELDS.EVERY_DAYS') }}
        <input
          :value="settings.every_days"
          type="number"
          min="1"
          class="!mb-0 !w-24"
          :disabled="!canEdit"
          @input="set(settings, 'every_days', $event.target.value)"
        />
      </label>
    </section>
  </div>
</template>
