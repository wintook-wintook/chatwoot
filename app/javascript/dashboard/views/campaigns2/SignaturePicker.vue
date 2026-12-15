<!--
  Campaña por correo — la firma que llevan sus correos: una del catálogo (Catálogos › Firmas de correo) o ninguna.
  value: el id, 'none' o '' (una campaña de antes, con su firma de texto) · signatures: [{ id, name, principal, html }]
-->
<script>
export default {
  name: 'SignaturePicker',
  props: {
    value: { type: [Number, String], default: '' },
    signatures: { type: Array, default: () => [] },
    hasText: { type: Boolean, default: false }, // tiene firma de texto, de antes
  },
  emits: ['input'],
  computed: {
    selected() {
      if (this.value) return String(this.value);
      return this.hasText ? 'text' : 'none';
    },
    catalog() {
      return { name: 'email_signatures', params: this.$route.params };
    },
  },
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.EMAIL.SIGNATURE_PICKER.${key}`);
    },
    pick(value) {
      if (value === 'text') this.$emit('input', '');
      else this.$emit('input', value === 'none' ? value : Number(value));
    },
  },
};
</script>

<template>
  <div class="flex flex-wrap items-center gap-x-3 gap-y-1 text-sm">
    <label class="flex items-center gap-2 mb-0">
      {{ t('LABEL') }}
      <select
        class="!mb-0 !w-auto"
        :value="selected"
        data-test="signature-picker"
        @change="pick($event.target.value)"
      >
        <option v-for="s in signatures" :key="s.id" :value="String(s.id)">
          {{ s.principal ? `${s.name} (${t('PRINCIPAL')})` : s.name }}
        </option>
        <option v-if="hasText" value="text">{{ t('TEXT') }}</option>
        <option value="none">{{ t('NONE') }}</option>
      </select>
    </label>
    <router-link
      :to="catalog"
      target="_blank"
      class="text-xs text-woot-600 hover:underline"
    >
      {{ t(signatures.length ? 'MANAGE' : 'CREATE') }}
    </router-link>
  </div>
</template>
