<!--
  Plan-Organizaciones O2 — «Organización» y «Contacto» juntos para los formularios que
  piden cliente. v-model = contacto; :organization.sync = organización.
  - Elegir organización → el contacto se busca solo entre los suyos (y si el elegido no
    es de ella, se quita).
  - Elegir primero el contacto → su organización se llena sola.
  La organización es opcional: sin ella, el servidor toma la del contacto.
  Un contacto en varias organizaciones (2026-12-09): elegir una con la que también trabaja no lo quita, y si trabaja
  con varias, abajo salen las demás para escoger de cuál es el registro.
-->
<script>
import OrganizationsAPI from 'dashboard/api/organizations';
import ContactPicker from 'dashboard/views/gestorTickets/ContactPicker.vue';
import OrganizationPicker from './OrganizationPicker.vue';

export default {
  name: 'OrganizationContactFields',
  components: { ContactPicker, OrganizationPicker },
  props: {
    value: { type: Object, default: null },
    // Lado a lado (formularios compactos, p. ej. la captura rápida de tareas).
    horizontal: { type: Boolean, default: false },
    organization: { type: Object, default: null },
  },
  emits: ['input', 'update:organization'],
  computed: {
    organizationId() {
      return (this.organization && this.organization.id) || null;
    },
    // Las organizaciones del contacto (la principal y con las que también trabaja), menos la elegida.
    otherOrganizations() {
      const contact = this.value;
      if (!contact || !(contact.related_organizations || []).length) return [];
      const principal = contact.organization_id
        ? [
            {
              id: contact.organization_id,
              name: (contact.organization && contact.organization.name) || '',
            },
          ]
        : [];
      const related = contact.related_organizations.map(link => ({
        id: link.organization_id,
        name: link.name,
        role: link.role,
      }));
      return [...principal, ...related].filter(
        org => org.name && org.id !== this.organizationId
      );
    },
  },
  methods: {
    chooseOrganization(organization) {
      this.$emit('update:organization', organization);
      const contact = this.value;
      if (organization && contact && !this.worksWith(contact, organization.id))
        this.$emit('input', null);
    },
    worksWith(contact, organizationId) {
      const ids = contact.organization_ids || [contact.organization_id];
      return ids.includes(organizationId);
    },
    useOrganization(org) {
      this.$emit('update:organization', { id: org.id, name: org.name });
    },
    async chooseContact(contact) {
      this.$emit('input', contact);
      if (!contact || this.organization || !contact.organization_id) return;
      try {
        const { data } = await OrganizationsAPI.find(contact.organization_id);
        const { id, name, stage } = data.organization;
        this.$emit('update:organization', { id, name, stage });
      } catch {
        // Sin acceso a la organización: el servidor la toma del contacto igual.
      }
    },
  },
};
</script>

<template>
  <div
    :class="horizontal ? 'grid grid-cols-2 gap-3' : 'flex flex-col gap-3 mb-3'"
  >
    <div>
      <span class="text-sm font-medium text-slate-800 dark:text-slate-100">
        {{ $t('ORGANIZATIONS.PICKER.LABEL') }}
      </span>
      <OrganizationPicker :value="organization" @input="chooseOrganization" />
    </div>
    <div>
      <span class="text-sm font-medium text-slate-800 dark:text-slate-100">
        {{ $t('ORGANIZATIONS.PICKER.CONTACT') }}
      </span>
      <ContactPicker
        :value="value"
        :organization-id="organizationId"
        @input="chooseContact"
      />
      <p
        v-if="otherOrganizations.length"
        class="flex flex-wrap items-center gap-1 m-0 mt-1 text-xs text-slate-500"
        data-test="other-organizations"
      >
        {{ $t('ORGANIZATIONS.RELATED.ALSO_WITH') }}
        <button
          v-for="org in otherOrganizations"
          :key="org.id"
          type="button"
          class="px-1.5 rounded bg-slate-100 text-woot-700 hover:bg-woot-50 dark:bg-slate-700 dark:text-woot-200"
          @click="useOrganization(org)"
        >
          {{ org.name }}{{ org.role ? ` (${org.role})` : '' }}
        </button>
      </p>
    </div>
  </div>
</template>
