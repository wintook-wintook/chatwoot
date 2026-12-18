<script>
// CrmZeus E4 — en la ficha: la liga con Kontrolya CRM Administrativo (#CLIENTE_ID y último envío) y, si el último envío
// falló, el mensaje de CRMZeus con «Reintentar» (POST /organizations/:id/crmzeus_sync). La ficha lo muestra con liga o error.
import { useAlert } from 'dashboard/composables';
import OrganizationsAPI from 'dashboard/api/organizations';

export default {
  name: 'CrmzeusLinkCard',
  props: {
    organization: { type: Object, required: true },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['synced'],
  data() {
    return { retrying: false };
  },
  computed: {
    link() {
      return this.organization.crmzeus || {};
    },
    syncedAt() {
      const value = this.link.crmzeus_synced_at;
      return value
        ? new Date(value).toLocaleString(undefined, {
            day: '2-digit',
            month: 'short',
            year: 'numeric',
            hour: '2-digit',
            minute: '2-digit',
          })
        : '';
    },
    // Solo un cliente se manda a CRMZeus (el servidor ignora a los prospectos).
    canRetry() {
      return (
        this.canEdit &&
        !!this.link.crmzeus_error &&
        this.organization.stage === 'customer'
      );
    },
  },
  methods: {
    async retry() {
      this.retrying = true;
      try {
        const { data } = await OrganizationsAPI.syncCrmzeus(
          this.organization.id
        );
        this.$emit('synced', { key: data.key, crmzeus: data.crmzeus });
        if (!data.synced) useAlert(this.$t('ORGANIZATIONS.CRMZEUS.DISABLED'));
        else if (data.crmzeus_notes?.length)
          useAlert(
            this.$t('ORGANIZATIONS.CRMZEUS_NOTES', {
              notes: data.crmzeus_notes.join('; '),
            })
          );
        else useAlert(this.$t('ORGANIZATIONS.CRMZEUS.RETRIED'));
      } catch (error) {
        const data = error?.response?.data || {};
        if (data.crmzeus)
          this.$emit('synced', { key: data.key, crmzeus: data.crmzeus });
        useAlert(data.error || this.$t('ORGANIZATIONS.ERROR'));
      } finally {
        this.retrying = false;
      }
    },
  },
};
</script>

<template>
  <section
    class="p-3 mt-4 text-sm border rounded-md border-slate-100 dark:border-slate-700"
    data-test="crmzeus-link"
  >
    <h3
      class="mb-1 text-xs font-semibold tracking-wide uppercase text-slate-500 dark:text-slate-400"
    >
      {{ $t('ORGANIZATIONS.CRMZEUS.TITLE') }}
    </h3>
    <p
      v-if="link.crmzeus_id"
      class="m-0 text-slate-800 dark:text-slate-100"
      data-test="crmzeus-linked"
    >
      {{ $t('ORGANIZATIONS.CRMZEUS.LINKED', { id: link.crmzeus_id }) }}
    </p>
    <p
      v-else
      class="m-0 text-slate-600 dark:text-slate-300"
      data-test="crmzeus-unlinked"
    >
      {{ $t('ORGANIZATIONS.CRMZEUS.NOT_LINKED') }}
    </p>
    <p
      v-if="syncedAt"
      class="m-0 text-xs text-slate-500 dark:text-slate-400"
      data-test="crmzeus-synced-at"
    >
      {{ $t('ORGANIZATIONS.CRMZEUS.LAST_SYNC', { date: syncedAt }) }}
    </p>
    <div
      v-if="link.crmzeus_error"
      class="p-2 mt-2 rounded bg-red-50 dark:bg-red-900/30"
      data-test="crmzeus-error"
    >
      <p
        class="m-0 text-xs font-medium break-words text-red-700 dark:text-red-200"
      >
        {{ $t('ORGANIZATIONS.CRMZEUS.ERROR', { message: link.crmzeus_error }) }}
      </p>
      <woot-button
        v-if="canRetry"
        class="mt-2"
        size="tiny"
        variant="smooth"
        color-scheme="alert"
        icon="arrow-clockwise"
        :is-loading="retrying"
        data-test="crmzeus-retry"
        @click="retry"
      >
        {{ $t('ORGANIZATIONS.CRMZEUS.RETRY') }}
      </woot-button>
    </div>
  </section>
</template>
