<script>
// Escalamiento por bandeja (2026-12-08) — PESTAÑA «ESCALAMIENTO» DE UNA BANDEJA
// Si el cliente escribió (o la IA lo entregó a una persona) y nadie le contesta:
//   nivel 1 → aviso al responsable; nivel 2 → aviso a quien atiende lo escalado (persona o equipo) y, si se marca,
//   se le asigna. Cuenta en horario laboral si la bandeja lo tiene. Sin IA (Conversations::Escalation::Runner).
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import SettingsSection from 'dashboard/components/SettingsSection.vue';
import EscalationSettingsAPI from 'dashboard/api/escalationSettings';

const T = 'INBOX_MGMT.ESCALATION';

export default {
  components: { SettingsSection },
  props: {
    inbox: { type: Object, default: () => ({}) },
  },
  data() {
    return {
      form: null,
      defaults: null,
      members: [],
      saving: false,
    };
  },
  computed: {
    ...mapGetters({ teams: 'teams/getTeams' }),
    targets() {
      return this.form && this.form.target_type === 'team'
        ? this.teams
        : this.members;
    },
    hoursOn() {
      return !!this.inbox.working_hours_enabled;
    },
  },
  watch: {
    inbox: 'load',
  },
  mounted() {
    this.$store.dispatch('teams/get');
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      try {
        const [{ data }, members] = await Promise.all([
          EscalationSettingsAPI.show(this.inbox.id),
          this.$store.dispatch('inboxMembers/get', { inboxId: this.inbox.id }),
        ]);
        this.form = { ...data.settings };
        this.defaults = data.defaults;
        this.members = members?.data?.payload || [];
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      }
    },
    changeType() {
      this.form.target_id = null;
    },
    useDefaults() {
      this.form.level1_minutes = this.defaults.level1_minutes;
      this.form.level2_minutes = this.defaults.level2_minutes;
    },
    async save() {
      this.saving = true;
      try {
        const { data } = await EscalationSettingsAPI.update(this.inbox.id, {
          ...this.form,
          target_id: this.form.target_id || null,
        });
        this.form = { ...data.settings };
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
      <div v-else class="flex flex-col gap-4" data-test="escalation-form">
        <label class="flex items-center gap-2">
          <input
            v-model="form.enabled"
            type="checkbox"
            data-test="escalation-enabled"
          />
          <span class="text-sm font-medium">{{ t('ENABLED') }}</span>
        </label>

        <div class="grid gap-4 md:grid-cols-2">
          <div
            class="flex flex-col gap-2 p-3 rounded-lg bg-slate-50 dark:bg-slate-800"
          >
            <h4 class="m-0 text-sm font-semibold">{{ t('LEVEL1.TITLE') }}</h4>
            <label class="text-xs text-slate-600 dark:text-slate-300">
              {{ t('MINUTES') }}
              <input
                v-model.number="form.level1_minutes"
                type="number"
                min="1"
                class="!mb-0 !w-28"
                data-test="escalation-level1"
              />
            </label>
            <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
              {{ t('LEVEL1.WHO') }}
            </p>
          </div>

          <div
            class="flex flex-col gap-2 p-3 rounded-lg bg-slate-50 dark:bg-slate-800"
          >
            <h4 class="m-0 text-sm font-semibold">{{ t('LEVEL2.TITLE') }}</h4>
            <label class="text-xs text-slate-600 dark:text-slate-300">
              {{ t('MINUTES') }}
              <input
                v-model.number="form.level2_minutes"
                type="number"
                min="1"
                class="!mb-0 !w-28"
                data-test="escalation-level2"
              />
            </label>
            <label class="text-xs text-slate-600 dark:text-slate-300">
              {{ t('LEVEL2.TARGET') }}
              <div class="flex gap-2">
                <select
                  v-model="form.target_type"
                  class="!mb-0 !w-32"
                  @change="changeType"
                >
                  <option value="user">{{ t('LEVEL2.PERSON') }}</option>
                  <option value="team">{{ t('LEVEL2.TEAM') }}</option>
                </select>
                <select
                  v-model="form.target_id"
                  class="!mb-0 flex-1 min-w-0"
                  data-test="escalation-target"
                >
                  <option :value="null">{{ t('LEVEL2.CHOOSE') }}</option>
                  <option v-for="x in targets" :key="x.id" :value="x.id">
                    {{ x.available_name || x.name }}
                  </option>
                </select>
              </div>
            </label>
            <p
              v-if="form.target_type === 'user'"
              class="m-0 text-xs text-slate-500 dark:text-slate-400"
            >
              {{ t('LEVEL2.ONLY_MEMBERS') }}
            </p>
            <label class="flex items-center gap-2 text-sm">
              <input v-model="form.reassign" type="checkbox" />
              {{ t('LEVEL2.REASSIGN') }}
            </label>
            <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
              {{ t('LEVEL2.FIXED_OWNER') }}
            </p>
          </div>
        </div>

        <ul
          class="flex flex-col gap-1 p-0 pl-4 m-0 text-xs list-disc text-slate-600 dark:text-slate-300"
        >
          <li>{{ t('HOW.FROM') }}</li>
          <li>{{ hoursOn ? t('HOW.HOURS_ON') : t('HOW.HOURS_OFF') }}</li>
          <li>{{ t('HOW.AI') }}</li>
          <li>{{ t('HOW.NOTICE') }}</li>
        </ul>

        <div class="flex items-center gap-3">
          <woot-button
            :is-loading="saving"
            data-test="escalation-save"
            @click="save"
          >
            {{ t('SAVE') }}
          </woot-button>
          <woot-button
            v-if="defaults"
            variant="clear"
            color-scheme="secondary"
            size="small"
            @click="useDefaults"
          >
            {{
              t('DEFAULTS', {
                one: defaults.level1_minutes,
                two: defaults.level2_minutes,
              })
            }}
          </woot-button>
        </div>
      </div>
    </SettingsSection>
  </div>
</template>
