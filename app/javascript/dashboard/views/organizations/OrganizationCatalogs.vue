<!--
  Migración CRM Zeus F3 — Catálogos › Organizaciones: las listas de la organización (tipo de cliente, calificación,
  giro, origen, zona, cobrador), las monedas y las ubicaciones (países y estados; las ciudades se dan de alta al
  capturar un domicilio). Es la pantalla de catálogos de CRM Zeus con solo esos; los cambia el Administrador.
-->
<script>
import CrmZeusCatalogs from 'dashboard/views/crmZeus/Catalogs.vue';
import { LOOKUP_KINDS } from 'dashboard/views/crmZeus/crmHelpers';

export default {
  name: 'OrganizationCatalogs',
  components: { CrmZeusCatalogs },
  computed: {
    only() {
      // file_category: categorías del expediente del cliente (pestaña «Archivos»).
      return [
        ...LOOKUP_KINDS,
        'file_category',
        'currencies',
        'countries',
        'states',
      ];
    },
  },
};
</script>

<template>
  <CrmZeusCatalogs :only="only" :title="$t('ORGANIZATIONS.CATALOGS_TITLE')" />
</template>
