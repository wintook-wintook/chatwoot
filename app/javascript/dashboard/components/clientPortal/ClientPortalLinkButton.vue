<!--
  Portal del cliente en un botón (2026-12-09, como el «⋯» de la cotización): en la fila de botones de arriba en lugar
  del cuadro (ClientPortalLinkCard), que ocupaba mucho en la página del contacto. Con enlace: copiar, abrir, renovar y
  desactivar; sin enlace: crearlo. `owner`: { organization_id } o { contact_id } (con organización, el de ella).
-->
<script>
import { useAlert } from 'dashboard/composables';
import ClientPortalLinksAPI from 'dashboard/api/clientPortalLinks';
import { copyTextToClipboard } from 'shared/helpers/clipboard';

const T = 'CLIENT_PORTAL_LINK';

export default {
  name: 'ClientPortalLinkButton',
  props: {
    owner: { type: Object, default: null },
    canEdit: { type: Boolean, default: true },
  },
  data() {
    return { link: null, loaded: false, busy: false, open: false };
  },
  computed: {
    // El contacto se refresca seguido y llega como objeto nuevo: solo se recarga si cambia de dueño
    // (si no, el botón se escondía y los de junto brincaban).
    ownerKey() {
      if (!this.owner) return '';
      return this.owner.organization_id
        ? `o${this.owner.organization_id}`
        : `c${this.owner.contact_id}`;
    },
    lastUsed() {
      if (!this.link) return '';
      if (!this.link.last_used_at) return this.t('NEVER_USED');
      return this.t('LAST_USED', {
        date: new Date(this.link.last_used_at).toLocaleDateString(),
      });
    },
  },
  watch: {
    ownerKey: { immediate: true, handler: 'load' },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      this.loaded = false;
      this.link = null;
      if (!this.owner) return;
      try {
        const { data } = await ClientPortalLinksAPI.show(this.owner);
        this.link = data.link;
      } finally {
        this.loaded = true;
      }
    },
    async run(action, confirmKey) {
      this.open = false;
      // eslint-disable-next-line no-alert
      if (confirmKey && !window.confirm(this.t(confirmKey))) return;
      this.busy = true;
      try {
        const { data } = await ClientPortalLinksAPI[action](this.owner);
        this.link = data.link;
        if (action === 'create' && this.link) await this.copy();
      } finally {
        this.busy = false;
      }
    },
    async copy() {
      this.open = false;
      await copyTextToClipboard(this.link.url);
      useAlert(this.t('COPIED'));
    },
    openLink() {
      this.open = false;
      window.open(this.link.url, '_blank', 'noopener,noreferrer');
    },
  },
};
</script>

<template>
  <div
    v-on-clickaway="() => (open = false)"
    class="relative"
    data-test="portal-button"
  >
    <woot-button
      v-if="owner"
      size="small"
      variant="smooth"
      color-scheme="secondary"
      icon="link"
      :is-loading="busy"
      :is-disabled="!loaded"
      :title="t('TITLE')"
      @click="open = !open"
    >
      {{ t('TITLE') }}
    </woot-button>
    <ul
      v-if="open"
      class="absolute right-0 z-50 w-56 p-1 m-0 mt-1 list-none bg-white border rounded-md shadow-xl top-full dark:bg-slate-800 border-slate-50 dark:border-slate-700"
      data-test="portal-menu"
    >
      <template v-if="link">
        <li class="px-3 py-1 text-xs text-slate-500">{{ lastUsed }}</li>
        <li>
          <button
            type="button"
            class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
            data-test="portal-copy"
            @click="copy"
          >
            {{ t('COPY') }}
          </button>
        </li>
        <li>
          <button
            type="button"
            class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
            @click="openLink"
          >
            {{ t('OPEN') }}
          </button>
        </li>
        <template v-if="canEdit">
          <li>
            <button
              type="button"
              class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
              @click="run('renew', 'RENEW_CONFIRM')"
            >
              {{ t('RENEW') }}
            </button>
          </li>
          <li>
            <button
              type="button"
              class="w-full px-3 py-2 text-sm text-left text-red-600 rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
              @click="run('disable', 'DISABLE_CONFIRM')"
            >
              {{ t('DISABLE') }}
            </button>
          </li>
        </template>
      </template>
      <template v-else>
        <li class="px-3 py-1 text-xs text-slate-500">{{ t('NONE') }}</li>
        <li v-if="canEdit">
          <button
            type="button"
            class="w-full px-3 py-2 text-sm text-left rounded-md hover:bg-slate-50 dark:hover:bg-slate-700"
            data-test="portal-create"
            @click="run('create')"
          >
            {{ t('CREATE') }}
          </button>
        </li>
      </template>
    </ul>
  </div>
</template>
