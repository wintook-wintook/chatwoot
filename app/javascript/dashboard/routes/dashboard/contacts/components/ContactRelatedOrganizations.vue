<!--
  Un contacto en varias organizaciones (2026-12-09) — página del contacto › «También trabaja con»: las otras
  organizaciones con las que trabaja, además de la principal (ContactOrganization), con su papel (contador,
  compras, dueño…). Se agregan con el buscador de organizaciones, el papel se cambia en su renglón y se quitan con ✕.
  Con esto sus casos, cotizaciones, contratos y equipos pueden ser de cualquiera de ellas.
-->
<script>
import { useAlert } from 'dashboard/composables';
import ContactAPI from 'dashboard/api/contacts';
import OrganizationPicker from 'dashboard/views/organizations/OrganizationPicker.vue';

export default {
  name: 'ContactRelatedOrganizations',
  components: { OrganizationPicker },
  props: {
    contact: { type: Object, required: true },
  },
  data() {
    return { links: [], adding: false, pick: null, role: '', saving: false };
  },
  watch: {
    'contact.related_organizations': {
      immediate: true,
      handler(value) {
        this.links = value || [];
      },
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`ORGANIZATIONS.RELATED.${key}`, params);
    },
    refreshContact() {
      this.$store.dispatch('contacts/show', { id: this.contact.id });
    },
    async add() {
      if (!this.pick) return;
      this.saving = true;
      try {
        const { data } = await ContactAPI.addOrganizationLink(
          this.contact.id,
          this.pick.id,
          this.role
        );
        this.links = data.related_organizations;
        this.adding = false;
        this.pick = null;
        this.role = '';
        this.refreshContact();
      } catch (e) {
        useAlert(e?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.saving = false;
      }
    },
    async saveRole(link, role) {
      if ((link.role || '') === role.trim()) return;
      try {
        const { data } = await ContactAPI.updateOrganizationLink(
          this.contact.id,
          link.id,
          role
        );
        this.links = data.related_organizations;
      } catch {
        useAlert(this.t('ERROR'));
      }
    },
    async remove(link) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('REMOVE_CONFIRM', { name: link.name })))
        return;
      try {
        const { data } = await ContactAPI.removeOrganizationLink(
          this.contact.id,
          link.id
        );
        this.links = data.related_organizations;
        this.refreshContact();
      } catch {
        useAlert(this.t('ERROR'));
      }
    },
    open(link) {
      this.$router.push({
        name: 'organization_detail',
        params: {
          accountId: this.$route.params.accountId,
          organizationId: link.organization_id,
        },
      });
    },
  },
};
</script>

<template>
  <section data-test="related-organizations">
    <h3
      class="mb-2 text-xs font-semibold tracking-wide uppercase text-slate-500 dark:text-slate-400"
    >
      {{ t('TITLE') }}
    </h3>
    <p v-if="!links.length && !adding" class="m-0 mb-2 text-xs text-slate-500">
      {{ t('EMPTY') }}
    </p>
    <ul class="flex flex-col gap-2 p-0 m-0 list-none">
      <li
        v-for="link in links"
        :key="link.id"
        class="flex items-center gap-2 text-sm"
        data-test="related-organization"
      >
        <button
          type="button"
          class="font-medium truncate text-woot-600 hover:underline"
          @click="open(link)"
        >
          {{ link.name }}
        </button>
        <input
          :value="link.role || ''"
          type="text"
          maxlength="60"
          class="!mb-0 !py-0.5 !px-2 text-xs w-28"
          :placeholder="t('ROLE_PLACEHOLDER')"
          @change="saveRole(link, $event.target.value)"
        />
        <woot-button
          class="ml-auto"
          size="tiny"
          variant="clear"
          color-scheme="secondary"
          icon="dismiss"
          :title="t('REMOVE')"
          @click="remove(link)"
        />
      </li>
    </ul>
    <div v-if="adding" class="flex flex-col gap-2 mt-2" data-test="related-add">
      <OrganizationPicker v-model="pick" />
      <input
        v-model="role"
        type="text"
        maxlength="60"
        class="!mb-0 text-sm"
        :placeholder="t('ROLE_PLACEHOLDER')"
      />
      <div class="flex gap-2">
        <woot-button size="small" :is-loading="saving" @click="add">
          {{ t('ADD') }}
        </woot-button>
        <woot-button size="small" variant="clear" @click="adding = false">
          {{ t('CANCEL') }}
        </woot-button>
      </div>
    </div>
    <button
      v-else
      type="button"
      class="mt-2 text-xs text-woot-600 hover:underline"
      data-test="related-start"
      @click="adding = true"
    >
      + {{ t('ADD_LINK') }}
    </button>
  </section>
</template>
