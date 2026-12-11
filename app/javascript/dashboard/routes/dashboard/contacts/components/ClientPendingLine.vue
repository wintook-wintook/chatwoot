<!--
  «Qué onda con sus tareas» en una línea (2026-12-11): 2 vencidas · 1 hoy · 3 próximas · Próxima: Llamar, 15 ene.
  Sin nada pendiente avisa «Sin siguiente paso». Va arriba de «Pendientes», en el Resumen del contacto y al
  entrar a la organización. Con `summary` lo pinta tal cual; sin él lo pide (contactId u organizationId).
  Al hacer clic: `open` (el padre abre la pestaña «Pendientes»).
-->
<script>
import CaseTasksAPI from 'dashboard/api/caseTasks';

const PARTS = ['overdue', 'today', 'upcoming', 'no_due', 'meetings'];

export default {
  name: 'ClientPendingLine',
  props: {
    summary: { type: Object, default: null },
    contactId: { type: Number, default: null },
    organizationId: { type: Number, default: null },
    clickable: { type: Boolean, default: true },
  },
  emits: ['open', 'loaded'],
  data() {
    return { fetched: null };
  },
  computed: {
    data() {
      return this.summary || this.fetched;
    },
    parts() {
      if (!this.data) return [];
      return PARTS.filter(key => this.data[key] > 0).map(key => ({
        key,
        text: this.$t(`CONTACT_PAGE.PENDING.LINE.${key.toUpperCase()}`, {
          n: this.data[key],
        }),
      }));
    },
    empty() {
      return (
        !!this.data &&
        !this.data.total &&
        !this.data.recurring &&
        !this.parts.length
      );
    },
    nextText() {
      const next = this.data && this.data.next;
      if (!next) return '';
      const at = new Date(next.at);
      const options = { day: 'numeric', month: 'short' };
      if (next.kind === 'meeting') {
        options.hour = '2-digit';
        options.minute = '2-digit';
      }
      return this.$t('CONTACT_PAGE.PENDING.LINE.NEXT', {
        title: next.title,
        when: at.toLocaleString(undefined, options),
      });
    },
  },
  watch: {
    contactId: 'fetch',
    organizationId: 'fetch',
  },
  mounted() {
    if (!this.summary) this.fetch();
  },
  methods: {
    async fetch() {
      if (this.summary || !(this.contactId || this.organizationId)) return;
      try {
        const { data } = await CaseTasksAPI.clientPending({
          contact_id: this.contactId || undefined,
          organization_id: this.organizationId || undefined,
        });
        this.fetched = data.pending;
        this.$emit('loaded', data.pending);
      } catch {
        this.fetched = null;
      }
    },
  },
};
</script>

<template>
  <div v-if="data">
    <component
      :is="clickable ? 'button' : 'div'"
      :type="clickable ? 'button' : undefined"
      class="flex flex-wrap items-center w-full gap-x-2 gap-y-1 px-3 py-2 text-sm text-left border rounded-lg"
      :class="[
        empty
          ? 'border-amber-200 bg-amber-50 text-amber-800 dark:border-amber-700 dark:bg-amber-900/30 dark:text-amber-200'
          : 'border-slate-100 bg-white text-slate-700 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200',
        { 'hover:border-woot-300 cursor-pointer': clickable },
      ]"
      data-test="client-pending-line"
      @click="clickable && $emit('open')"
    >
      <fluent-icon
        icon="checkmark-circle"
        size="16"
        class="flex-shrink-0 opacity-70"
      />
      <template v-if="empty">
        <span class="font-medium">{{
          $t('CONTACT_PAGE.PENDING.LINE.NONE')
        }}</span>
        <span class="text-xs">{{
          $t('CONTACT_PAGE.PENDING.LINE.NONE_HINT')
        }}</span>
      </template>
      <template v-else>
        <span
          v-for="(part, index) in parts"
          :key="part.key"
          :class="{
            'font-semibold text-red-600 dark:text-red-400':
              part.key === 'overdue',
            'font-semibold': part.key === 'today',
          }"
        >
          {{ index ? `· ${part.text}` : part.text }}
        </span>
        <span v-if="!parts.length" class="text-slate-500">
          {{ $t('CONTACT_PAGE.PENDING.LINE.ONLY_OTHER') }}
        </span>
        <span v-if="nextText" class="text-slate-500 dark:text-slate-400">
          · {{ nextText }}
        </span>
        <span
          v-if="data.client_waiting"
          class="text-xs text-slate-500 dark:text-slate-400"
        >
          ·
          {{
            $t('CONTACT_PAGE.PENDING.LINE.CLIENT', { n: data.client_waiting })
          }}
        </span>
      </template>
    </component>
  </div>
  <span v-else />
</template>
