<!--
  Cotizaciones › Formatos — botones para insertar variables ({{total_letra}}…) en un texto: al hacer clic se pone
  donde está el cursor del cuadro de texto `target` (su id) y se avisa con un evento «input», así el cuadro guarda
  igual que si se hubiera escrito. Agrupadas por de dónde sale el dato; al pasar el mouse, qué pone.
-->
<script>
const GROUPS = {
  CLIENT: ['cliente', 'empresa_cliente'],
  QUOTE: ['folio', 'vigencia', 'condicion_pago'],
  AMOUNTS: ['total', 'total_letra', 'moneda', 'moneda_nombre'],
  SELLER: ['vendedor', 'vendedor_telefono', 'vendedor_correo'],
  COMPANY: ['empresa'],
};

export default {
  name: 'VariableChips',
  props: {
    // Las que manda el servidor (Quotes::Document::VARIABLES).
    variables: { type: Array, default: () => [] },
    // El id del <textarea> donde se insertan.
    target: { type: String, required: true },
  },
  computed: {
    groups() {
      const known = Object.values(GROUPS).flat();
      const groups = Object.entries(GROUPS)
        .map(([key, names]) => ({
          key,
          names: names.filter(name => this.variables.includes(name)),
        }))
        .filter(group => group.names.length);
      const others = this.variables.filter(name => !known.includes(name));
      return others.length
        ? [...groups, { key: 'OTHER', names: others }]
        : groups;
    },
  },
  methods: {
    token(name) {
      return `{{${name}}}`;
    },
    hint(name) {
      const key = `QUOTE_FORMATS.VARIABLE_HINTS.${name}`;
      return this.$te(key) ? this.$t(key) : this.token(name);
    },
    insert(name) {
      const el = document.getElementById(this.target);
      if (!el) return;
      const text = this.token(name);
      const start = el.selectionStart ?? el.value.length;
      const end = el.selectionEnd ?? start;
      el.value = el.value.slice(0, start) + text + el.value.slice(end);
      el.dispatchEvent(new Event('input', { bubbles: true }));
      el.focus();
      const caret = start + text.length;
      el.setSelectionRange(caret, caret);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-1">
    <span class="text-xs text-slate-500 dark:text-slate-400">
      {{ $t('QUOTE_FORMATS.VARIABLES_INSERT') }}
    </span>
    <div
      v-for="group in groups"
      :key="group.key"
      class="flex flex-wrap items-center gap-1"
    >
      <span class="w-20 text-xs text-slate-500 dark:text-slate-400">
        {{ $t(`QUOTE_FORMATS.VARIABLE_GROUPS.${group.key}`) }}
      </span>
      <button
        v-for="name in group.names"
        :key="name"
        type="button"
        class="px-1.5 py-0.5 text-xs font-mono rounded border border-slate-200 dark:border-slate-600 bg-white dark:bg-slate-800 text-woot-700 dark:text-woot-200 hover:bg-woot-50 dark:hover:bg-slate-700"
        :title="hint(name)"
        @mousedown.prevent
        @click="insert(name)"
      >
        {{ token(name) }}
      </button>
    </div>
  </div>
</template>
