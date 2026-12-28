<script>
// Dali Soporte por canales (docs/dali_soporte_canales_plan.md §5) — PESTAÑA «DALI SOPORTE» DE UNA BANDEJA
// Lo activa y lo desactiva, dice por qué no se puede si otro agente la atiende, y quién ha vinculado su usuario.
import { useAlert } from 'dashboard/composables';
import SettingsSection from 'dashboard/components/SettingsSection.vue';
import DaliSupportAPI from 'dashboard/api/daliSupport';
import { messageTimestamp } from 'shared/helpers/timeHelper';

const T = 'INBOX_MGMT.DALI_SUPPORT';

export default {
  components: { SettingsSection },
  props: {
    inbox: { type: Object, default: () => ({}) },
    // Lo que ya cargó Settings.vue para saber si enseña la pestaña.
    initial: { type: Object, required: true },
  },
  data() {
    return { settings: this.initial, saving: false, unlinking: null };
  },
  computed: {
    vars() {
      return {
        agent: this.settings.agent_name,
        channel: this.settings.channel,
      };
    },
    // Por qué no se puede activar, o por qué activo no está contestando.
    problem() {
      const { blocker, chat_enabled: chatEnabled } = this.settings;
      if (blocker) {
        return this.t(`BLOCKED.${blocker.kind.toUpperCase()}`, {
          name: blocker.name || '',
        });
      }
      return chatEnabled ? '' : this.t('CHAT_OFF');
    },
    canSwitch() {
      return this.settings.active || !this.problem;
    },
    changed() {
      const { changed_by: name, changed_at: at, active } = this.settings;
      if (!name || !at) return '';
      return this.t(active ? 'ACTIVATED_BY' : 'DEACTIVATED_BY', {
        name,
        date: this.when(at),
      });
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    when(time) {
      return messageTimestamp(time, 'd/MM/yyyy h:mm a');
    },
    // Settings.vue guarda lo último: al volver a la pestaña no sale lo de antes.
    keep(settings) {
      this.settings = settings;
      this.$emit('change', settings);
    },
    async toggle() {
      const active = !this.settings.active;
      this.saving = true;
      try {
        const { data } = await DaliSupportAPI.update(this.inbox.id, active);
        this.keep(data);
        useAlert(this.t(active ? 'ACTIVATED' : 'DEACTIVATED', this.vars));
      } catch (e) {
        const settings = e.response?.data?.settings;
        if (settings) this.keep(settings);
        useAlert(this.problem || this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
    async unlink(link) {
      this.saving = true;
      try {
        const { data } = await DaliSupportAPI.unlink(this.inbox.id, link.id);
        this.keep(data);
        this.unlinking = null;
        useAlert(this.t('UNLINKED', { name: link.user }));
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div class="mx-8" data-test="dali-support">
    <SettingsSection :title="t('TITLE', vars)" :sub-title="t('SUBTITLE')">
      <div class="flex flex-col gap-3">
        <div class="flex flex-wrap items-center gap-3">
          <span
            class="px-2 py-0.5 rounded-full text-xs font-medium"
            :class="
              settings.active
                ? 'bg-green-100 text-green-800 dark:bg-green-800 dark:text-green-100'
                : 'bg-slate-100 text-slate-700 dark:bg-slate-700 dark:text-slate-100'
            "
            data-test="dali-support-status"
          >
            {{ t(settings.active ? 'ON' : 'OFF') }}
          </span>
          <woot-button
            size="small"
            :variant="settings.active ? 'smooth' : ''"
            :color-scheme="settings.active ? 'secondary' : 'primary'"
            :is-loading="saving"
            :is-disabled="!canSwitch"
            data-test="dali-support-toggle"
            @click="toggle"
          >
            {{ t(settings.active ? 'DEACTIVATE' : 'ACTIVATE') }}
          </woot-button>
          <span
            v-if="changed"
            class="text-xs text-slate-500 dark:text-slate-400"
          >
            {{ changed }}
          </span>
        </div>
        <p
          v-if="problem"
          class="m-0 text-sm text-amber-800 dark:text-amber-200"
          data-test="dali-support-problem"
        >
          {{ problem }}
        </p>
        <ul
          class="flex flex-col gap-1 p-0 pl-4 m-0 text-sm list-disc text-slate-700 dark:text-slate-200"
        >
          <li>{{ t('HOW.LINKED') }}</li>
          <li>{{ t('HOW.GUESTS') }}</li>
          <li>{{ t('HOW.PEOPLE') }}</li>
          <li>{{ t('HOW.OFF') }}</li>
          <li>{{ t('HOW.ONLY_SUPPORT') }}</li>
        </ul>
      </div>
    </SettingsSection>

    <SettingsSection
      :title="t('LINKS.TITLE', { count: settings.linked })"
      :sub-title="t('LINKS.SUBTITLE', { count: settings.questions_today })"
      :show-border="false"
    >
      <div
        v-if="!settings.links.length"
        class="flex flex-col gap-2 text-sm text-slate-600 dark:text-slate-300"
      >
        <p class="m-0">{{ t('LINKS.EMPTY') }}</p>
        <p class="m-0">{{ t('LINKS.WHY', vars) }}</p>
        <p class="m-0">{{ t('LINKS.HOW') }}</p>
        <a
          :href="settings.link_url"
          target="_blank"
          rel="noopener noreferrer"
          class="font-medium text-woot-600 hover:underline"
          data-test="dali-support-link-url"
        >
          {{ t('LINKS.OPEN') }}
        </a>
      </div>
      <div
        v-for="link in settings.links"
        :key="link.id"
        class="flex flex-wrap items-center justify-between gap-3 py-2 text-sm border-b border-solid border-slate-50 dark:border-slate-800"
        data-test="dali-support-link"
      >
        <div class="min-w-0">
          <p class="m-0 font-medium text-slate-900 dark:text-slate-50">
            {{ link.user }}
          </p>
          <p class="m-0 text-xs text-slate-600 dark:text-slate-300">
            {{ link.email }} · {{ link.channel }} {{ link.who }} ·
            {{ t('LINKS.LAST', { date: when(link.last_used_at) }) }}
          </p>
        </div>
        <div v-if="unlinking === link.id" class="flex items-center gap-2">
          <span>{{ t('LINKS.ASK') }}</span>
          <woot-button
            size="small"
            color-scheme="alert"
            :is-loading="saving"
            data-test="dali-support-unlink-yes"
            @click="unlink(link)"
          >
            {{ t('LINKS.YES') }}
          </woot-button>
          <woot-button
            size="small"
            variant="clear"
            color-scheme="secondary"
            @click="unlinking = null"
          >
            {{ t('LINKS.CANCEL') }}
          </woot-button>
        </div>
        <woot-button
          v-else
          size="small"
          variant="smooth"
          color-scheme="secondary"
          data-test="dali-support-unlink"
          @click="unlinking = link.id"
        >
          {{ t('LINKS.UNLINK') }}
        </woot-button>
      </div>
    </SettingsSection>
  </div>
</template>
