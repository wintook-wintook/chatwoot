<!--
  Cotizaciones › Formatos — el diseñador: a la izquierda el formato (marca, bloques prendidos y en orden, sus
  opciones y textos) y los datos de la empresa (una sola vez para todos); a la derecha la vista previa en vivo
  con una cotización real o de ejemplo (la misma vista que la liga del cliente y el PDF: Quotes::Document).
  Varios formatos; uno es el de por omisión. Lo cambia quien edita el catálogo; los demás solo lo ven.
-->
<script>
import { useAlert } from 'dashboard/composables';
import QuoteFormatsAPI from 'dashboard/api/quoteFormats';
import Spinner from 'shared/components/Spinner.vue';
import VariableChips from './VariableChips.vue';

const clone = value => JSON.parse(JSON.stringify(value || {}));
const COMPANY_FIELDS = [
  'legal_name',
  'tax_id',
  'address',
  'phone',
  'email',
  'website',
];
const CLIENT_FIELDS = ['name', 'organization', 'tax_id', 'email', 'phone'];
const SELLER_FIELDS = ['name', 'phone', 'email'];
// Los de la cotización bajo el folio y la fecha (QuoteFormat::QUOTE_FIELDS).
const QUOTE_FIELDS = ['valid_until', 'payment_term'];
// Lo que dice cada firma bajo la línea (QuoteFormat::SELLER_SIGNATURE_FIELDS…).
const SIGNATURE_OPTIONS = {
  sellerFields: ['name', 'phone', 'email', 'company'],
  clientNames: ['acceptance', 'contact', 'organization', 'both'],
  clientFields: ['tax_id', 'phone', 'email'],
  // Espacio para firmar arriba de las líneas (QuoteFormat::SIGNATURE_SPACES).
  spaces: ['normal', 'small', 'medium', 'large', 'xlarge'],
};
const TEXT_BLOCKS = ['intro', 'terms', 'bank', 'footer'];
// Columnas calculadas: ejemplos listos para agregar (la etiqueta sale de BLOCKS.items.PRESETS).
const FORMULA_PRESETS = {
  discounted_price: 'precio * (1 - descuento / 100)',
  saving: 'importe - subtotal',
  price_with_tax: 'precio_con_iva',
  line_tax: 'monto_iva',
};
// Tamaño del logo: por alto (como siempre) o por ancho de la hoja. min: los px de ancho para que no se vea borroso.
const LOGO_HEIGHTS = ['small', 'medium', 'large'];
const LOGO_WIDTHS = { third: 800, half: 1200, two_thirds: 1600, full: 2000 };

export default {
  name: 'QuoteFormats',
  components: { Spinner, VariableChips },
  data() {
    return {
      loading: true,
      saving: false,
      data: null,
      selectedId: null,
      name: '',
      isDefault: false,
      settings: null,
      company: {},
      companyDirty: false,
      dirty: false,
      // Exportar: las opciones de la ventanita (null = cerrada).
      exportOptions: null,
      openBlock: null,
      previewHtml: '',
      // El error de cada columna calculada con fórmula, en orden (los manda la vista previa; null = bien).
      formulaErrors: [],
      formulaPresets: FORMULA_PRESETS,
      totalLabelKeys: [
        'subtotal',
        'discount',
        'tax',
        'withholdings',
        'total',
        'amount_in_words',
      ],
      previewLoading: false,
      pdfLoading: false,
      timer: null,
      companyFields: COMPANY_FIELDS,
      clientFields: CLIENT_FIELDS,
      sellerFields: SELLER_FIELDS,
      quoteFields: QUOTE_FIELDS,
      signatureOptions: SIGNATURE_OPTIONS,
      textBlocks: TEXT_BLOCKS,
      logoHeights: LOGO_HEIGHTS,
      logoWidths: Object.keys(LOGO_WIDTHS),
    };
  },
  computed: {
    canEdit() {
      return !!(this.data && this.data.can_edit);
    },
    formats() {
      return (this.data && this.data.formats) || [];
    },
    selected() {
      return this.formats.find(f => f.id === this.selectedId) || null;
    },
    fonts() {
      return (this.data && this.data.fonts) || [];
    },
    variableNames() {
      return (this.data && this.data.variables) || [];
    },
    blocks() {
      return (this.settings && this.settings.blocks) || [];
    },
    formula() {
      return (
        (this.data && this.data.formula) || {
          variables: [],
          functions: [],
          formats: [],
          max: 0,
        }
      );
    },
    // Hojas del PDF: las opciones que manda el servidor y si su wkhtmltopdf las soporta.
    pageOptions() {
      return (
        (this.data && this.data.pages) || {
          headers: [],
          footers: [],
          signatures: [],
          reduced_fields: [],
          page_footer_fields: [],
          header_heights: [],
        }
      );
    },
    pdfPaged() {
      return !!(this.data && this.data.pdf_paged);
    },
    customColumns() {
      return (this.settings && this.settings.items.custom_columns) || [];
    },
    // Todas las columnas de las partidas en su orden (el servidor manda el orden completo).
    itemOrder() {
      return (this.settings && this.settings.items.order) || [];
    },
    // Los bloques de texto que se alinean, con su alineación de fábrica.
    alignable() {
      return (this.data && this.data.alignable) || {};
    },
    aligns() {
      return (this.data && this.data.aligns) || [];
    },
    // El logo que sale: el del formato o el de la empresa, con sus px.
    logoPx() {
      const own = this.selected && this.selected.logo_url;
      return (own ? this.selected.logo_px : this.company.logo_px) || null;
    },
    // Si la imagen es chica o poco horizontal para el tamaño escogido (no se deforma, pero se ve borrosa o no llena).
    logoWarning() {
      const size = this.settings && this.settings.brand.logo_size;
      const min = LOGO_WIDTHS[size];
      if (!min || !this.logoPx) return '';
      const [width, height] = this.logoPx;
      if (width < min) {
        return this.t('BRAND.LOGO_SMALL', { width, height, min });
      }
      if (size === 'full' && width / height < 3) {
        return this.t('BRAND.LOGO_NOT_WIDE', { width, height });
      }
      return '';
    },
  },
  mounted() {
    this.load();
  },
  beforeDestroy() {
    clearTimeout(this.timer);
  },
  methods: {
    t(key, values) {
      return this.$t(`QUOTE_FORMATS.${key}`, values);
    },
    async load(keepId = null) {
      this.loading = !this.data;
      try {
        const { data } = await QuoteFormatsAPI.list();
        this.apply(data, keepId);
      } catch {
        useAlert(this.t('ERROR'));
      } finally {
        this.loading = false;
      }
    },
    apply(data, keepId = null) {
      this.data = data;
      this.company = clone(data.company);
      this.companyDirty = false;
      const id =
        keepId ||
        this.selectedId ||
        (data.formats.find(f => f.is_default) || data.formats[0] || {}).id;
      this.select(data.formats.find(f => f.id === id) || data.formats[0]);
    },
    select(format) {
      if (!format) return;
      this.selectedId = format.id;
      this.name = format.name;
      this.isDefault = format.is_default;
      this.settings = clone(format.settings);
      this.dirty = false;
      this.refreshPreview(0);
    },
    pick(id) {
      // eslint-disable-next-line no-alert
      if (this.dirty && !window.confirm(this.t('DISCARD'))) return;
      this.select(this.formats.find(f => f.id === Number(id)));
    },
    touch() {
      this.dirty = true;
      this.refreshPreview();
    },
    refreshPreview(delay = 500) {
      clearTimeout(this.timer);
      this.timer = setTimeout(this.preview, delay);
    },
    async preview() {
      if (!this.settings) return;
      this.previewLoading = true;
      try {
        const { data } = await QuoteFormatsAPI.preview(
          this.settings,
          this.selectedId
        );
        this.previewHtml = data.html;
        this.formulaErrors = data.formula_errors || [];
      } catch {
        // la vista previa se queda como estaba
      } finally {
        this.previewLoading = false;
      }
    },
    // El PDF por hojas de lo que está en pantalla, en otra pestaña (se abre antes de pedirlo: si no, el navegador
    // lo bloquea como ventana emergente).
    async openPdf() {
      const tab = window.open('', '_blank');
      this.pdfLoading = true;
      try {
        const { data } = await QuoteFormatsAPI.pdfPreview(
          this.settings,
          this.selectedId
        );
        const url = URL.createObjectURL(
          new Blob([data], { type: 'application/pdf' })
        );
        if (tab) tab.location.href = url;
        else window.open(url, '_blank');
      } catch {
        if (tab) tab.close();
        useAlert(this.t('PAGES.PDF_ERROR'));
      } finally {
        this.pdfLoading = false;
      }
    },
    // Exportar / importar el diseño a otra cuenta (Quotes::FormatTransfer).
    hasOwnCompany() {
      const own = (this.settings.header && this.settings.header.company) || {};
      return Object.values(own).some(value => value);
    },
    openExport() {
      this.exportOptions = { logo: true, company: false };
    },
    async exportFormat() {
      this.saving = true;
      try {
        const response = await QuoteFormatsAPI.exportFormat(this.selectedId, {
          settings: this.settings,
          name: this.name,
          ...this.exportOptions,
        });
        const header = response.headers['content-disposition'] || '';
        const match = header.match(/filename="?([^";]+)"?/);
        const link = document.createElement('a');
        link.href = URL.createObjectURL(
          new Blob([response.data], { type: 'application/json' })
        );
        link.download = match ? match[1] : 'formato.json';
        link.click();
        URL.revokeObjectURL(link.href);
        this.exportOptions = null;
        useAlert(this.t('TRANSFER.EXPORTED'));
      } catch {
        useAlert(this.t('ERROR'));
      } finally {
        this.saving = false;
      }
    },
    async importFormat(event) {
      const file = event.target.files[0];
      event.target.value = '';
      if (!file) return;
      // eslint-disable-next-line no-alert
      if (this.dirty && !window.confirm(this.t('DISCARD'))) return;
      const data = await this.request(
        () => QuoteFormatsAPI.importFormat(file),
        'TRANSFER.IMPORTED'
      );
      if (data) this.apply(data, data.imported_id);
    },
    async request(call, message = 'SAVED') {
      this.saving = true;
      try {
        const { data } = await call();
        useAlert(this.t(message));
        return data;
      } catch (error) {
        const list = error?.response?.data?.error;
        useAlert(Array.isArray(list) ? list.join(', ') : this.t('ERROR'));
        return null;
      } finally {
        this.saving = false;
      }
    },
    async save() {
      const data = await this.request(() =>
        QuoteFormatsAPI.save(
          {
            name: this.name,
            is_default: this.isDefault,
            settings: this.settings,
          },
          this.selectedId
        )
      );
      if (data) this.apply(data, this.selectedId);
    },
    async create() {
      const name = this.t('NEW_NAME', { n: this.formats.length + 1 });
      const data = await this.request(() =>
        QuoteFormatsAPI.save({ name, settings: this.data.defaults })
      );
      if (!data) return;
      const created = data.formats.reduce((a, b) => (a.id > b.id ? a : b));
      this.apply(data, created.id);
    },
    // Copia lo que está en pantalla (con los cambios sin guardar) con el nombre que se escriba.
    async duplicate() {
      // eslint-disable-next-line no-alert
      const name = window.prompt(
        this.t('DUPLICATE_NAME'),
        this.t('DUPLICATE_DEFAULT', { name: this.name })
      );
      if (name === null) return;
      const data = await this.request(
        () =>
          QuoteFormatsAPI.duplicate(this.selectedId, {
            name: name.trim(),
            settings: this.settings,
          }),
        'DUPLICATED'
      );
      if (!data) return;
      const created = data.formats.reduce((a, b) => (a.id > b.id ? a : b));
      this.apply(data, created.id);
    },
    async remove() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('DELETE_CONFIRM', { name: this.name }))) {
        return;
      }
      const data = await this.request(
        () => QuoteFormatsAPI.remove(this.selectedId),
        'DELETED'
      );
      if (data) {
        this.selectedId = null;
        this.apply(data);
      }
    },
    async saveCompany() {
      const data = await this.request(() =>
        QuoteFormatsAPI.saveCompany(this.company)
      );
      if (data) {
        this.apply(data, this.selectedId);
      }
    },
    async upload(event, target) {
      const [file] = event.target.files || [];
      event.target.value = '';
      if (!file) return;
      const data = await this.request(() =>
        target === 'company'
          ? QuoteFormatsAPI.uploadCompanyLogo(file)
          : QuoteFormatsAPI.uploadLogo(this.selectedId, file)
      );
      if (data) this.apply(data, this.selectedId);
    },
    async dropLogo(target) {
      const data = await this.request(() =>
        target === 'company'
          ? QuoteFormatsAPI.removeCompanyLogo()
          : QuoteFormatsAPI.removeLogo(this.selectedId)
      );
      if (data) this.apply(data, this.selectedId);
    },
    move(index, step) {
      const list = [...this.blocks];
      const to = index + step;
      if (to < 0 || to >= list.length) return;
      [list[index], list[to]] = [list[to], list[index]];
      this.settings.blocks = list;
      this.touch();
    },
    toggleBlock(block) {
      block.on = !block.on;
      this.touch();
    },
    // Firmas: separadas a los lados o juntas a la izquierda, al centro o a la derecha.
    alignsFor(block) {
      return block.key === 'signatures'
        ? (this.data && this.data.signature_aligns) || []
        : this.aligns;
    },
    alignLabel(block, align) {
      return block.key === 'signatures'
        ? this.t(`ALIGN.SIGNATURES.${align}`)
        : this.t(`ALIGN.${align}`);
    },
    alignOf(block) {
      return block.align || this.alignable[block.key] || 'left';
    },
    setAlign(block, align) {
      this.$set(block, 'align', align);
      this.touch();
    },
    // Casillas de una lista (campos de la empresa, del cliente, columnas).
    has(path, key) {
      return (this.settings[path[0]][path[1]] || []).includes(key);
    },
    toggleIn(path, key) {
      const [section, field] = path;
      const list = this.settings[section][field] || [];
      this.$set(
        this.settings[section],
        field,
        list.includes(key) ? list.filter(k => k !== key) : [...list, key]
      );
      this.touch();
    },
    // Cuatro rayas como las de un procesador de texto.
    alignIcon(align) {
      // Separadas: dos rayas cortas, una en cada orilla.
      if (align === 'spread') return 'M2 6H6M10 6H14M2 10H6M10 10H14';
      const lines = {
        left: [2, 12, 2, 9, 2, 12, 2, 7],
        center: [2, 14, 4, 12, 2, 14, 5, 11],
        right: [4, 14, 7, 14, 4, 14, 9, 14],
        justify: [2, 14, 2, 14, 2, 14, 2, 14],
      }[align];
      return [3, 6.3, 9.6, 13]
        .map((y, i) => `M${lines[i * 2]} ${y}H${lines[i * 2 + 1]}`)
        .join('');
    },
    blockOn(key) {
      const block = this.blocks.find(b => b.key === key);
      return !!(block && block.on);
    },
    // Los textos de las firmas: hasta 3 renglones (el servidor recorta igual).
    setSignatureText(key, value) {
      this.setOption(
        'signatures',
        key,
        value.split('\n').slice(0, 3).join('\n')
      );
    },
    setOption(section, key, value) {
      this.$set(this.settings[section], key, value);
      this.touch();
    },
    // Columnas calculadas de las partidas (las sin fórmula no se guardan).
    setCustomColumns(list) {
      this.$set(this.settings.items, 'custom_columns', list);
      this.touch();
    },
    // Las columnas de las partidas: el nombre, moverlas y, al agregar o quitar una calculada, su lugar.
    // Nombres propios (items.labels / totals.labels; vacío = el de siempre, que se ve en gris).
    defaultColumnLabel(key) {
      if (key.startsWith('custom_')) return this.t('BLOCKS.items.CUSTOM_LABEL');
      if (key === 'image') return this.t('BLOCKS.items.IMAGE_NO_TITLE');
      const defaults = (this.data && this.data.default_labels) || {};
      if (key === 'price' && this.settings.items.prices_with_tax) {
        return defaults.price_with_tax;
      }
      return (defaults.columns || {})[key] || this.t(`COLUMNS.${key}`);
    },
    defaultTotalLabel(key) {
      const defaults = (this.data && this.data.default_labels) || {};
      return (defaults.totals || {})[key] || key;
    },
    labelOf(section, key) {
      if (key.startsWith('custom_')) {
        const column = this.customColumns.find(c => c.key === key);
        return (column && column.label) || '';
      }
      return (this.settings[section].labels || {})[key] || '';
    },
    setLabel(section, key, value) {
      if (key.startsWith('custom_')) {
        const index = this.customColumns.findIndex(c => c.key === key);
        if (index !== -1) this.updateColumn(index, 'label', value);
        return;
      }
      const labels = { ...(this.settings[section].labels || {}) };
      if (value.trim()) labels[key] = value;
      else delete labels[key];
      this.setOption(section, 'labels', labels);
    },
    moveColumn(index, step) {
      const list = [...this.itemOrder];
      const to = index + step;
      if (to < 0 || to >= list.length) return;
      [list[index], list[to]] = [list[to], list[index]];
      this.setOption('items', 'order', list);
    },
    nextCustomKey() {
      const numbers = this.customColumns.map(
        c => Number(String(c.key || '').replace('custom_', '')) || 0
      );
      return `custom_${Math.max(0, ...numbers) + 1}`;
    },
    addColumn(preset = null) {
      if (this.customColumns.length >= this.formula.max) return;
      const key = this.nextCustomKey();
      const order = [...this.itemOrder];
      const total = order.indexOf('total');
      order.splice(total === -1 ? order.length : total, 0, key);
      this.$set(this.settings.items, 'order', order);
      this.$set(this.settings.items, 'columns', [
        ...(this.settings.items.columns || []),
        key,
      ]);
      this.setCustomColumns([
        ...this.customColumns,
        {
          key,
          label: preset ? this.t(`BLOCKS.items.PRESETS.${preset}`) : '',
          formula: preset ? FORMULA_PRESETS[preset] : '',
          format: 'money',
          decimals: 2,
        },
      ]);
    },
    updateColumn(index, key, value) {
      this.setCustomColumns(
        this.customColumns.map((column, i) =>
          i === index ? { ...column, [key]: value } : column
        )
      );
    },
    removeColumn(index) {
      const { key } = this.customColumns[index];
      this.$set(
        this.settings.items,
        'order',
        this.itemOrder.filter(k => k !== key)
      );
      this.$set(
        this.settings.items,
        'columns',
        (this.settings.items.columns || []).filter(k => k !== key)
      );
      this.setCustomColumns(this.customColumns.filter((_, i) => i !== index));
    },
    // La vista previa solo regresa errores de las que tienen fórmula: se cuentan esas hasta llegar a esta.
    formulaError(index) {
      const column = this.customColumns[index];
      if (!column || !String(column.formula || '').trim()) return '';
      const position = this.customColumns
        .slice(0, index)
        .filter(c => String(c.formula || '').trim()).length;
      return this.formulaErrors[position] || '';
    },
    setCompanyOverride(key, value) {
      const company = { ...(this.settings.header.company || {}) };
      if (value) company[key] = value;
      else delete company[key];
      this.$set(this.settings.header, 'company', company);
      this.touch();
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-white dark:bg-slate-900"
  >
    <header
      class="flex flex-wrap items-center justify-between gap-3 px-6 pt-5 pb-3 border-b border-slate-50 dark:border-slate-800"
    >
      <div>
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TITLE') }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('DESCRIPTION') }}
        </p>
      </div>
      <div v-if="data" class="flex flex-wrap items-center gap-2">
        <select
          :value="selectedId"
          class="!mb-0 w-80"
          @change="pick($event.target.value)"
        >
          <option v-for="f in formats" :key="f.id" :value="f.id">
            {{ f.name }}{{ f.is_default ? ` · ${t('DEFAULT')}` : '' }}
          </option>
        </select>
        <template v-if="canEdit">
          <woot-button
            size="small"
            variant="smooth"
            icon="add"
            :disabled="saving"
            @click="create"
          >
            {{ t('NEW') }}
          </woot-button>
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="secondary"
            icon="copy"
            :disabled="saving"
            :title="t('DUPLICATE_HINT')"
            @click="duplicate"
          >
            {{ t('DUPLICATE') }}
          </woot-button>
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="secondary"
            icon="arrow-download"
            :disabled="saving"
            :title="t('TRANSFER.EXPORT_HINT')"
            @click="openExport"
          >
            {{ t('TRANSFER.EXPORT') }}
          </woot-button>
          <label
            class="mb-0 cursor-pointer button smooth secondary small"
            :title="t('TRANSFER.IMPORT_HINT')"
          >
            {{ t('TRANSFER.IMPORT') }}
            <input
              type="file"
              accept=".json,application/json"
              class="hidden"
              :disabled="saving"
              @change="importFormat"
            />
          </label>
          <woot-button
            v-if="formats.length > 1"
            size="small"
            variant="clear"
            color-scheme="alert"
            icon="delete"
            :disabled="saving"
            @click="remove"
          />
        </template>
      </div>
    </header>

    <Spinner v-if="loading" class="mt-8" />

    <div
      v-else-if="settings"
      class="grid flex-1 min-h-0 grid-cols-1 lg:grid-cols-[minmax(22rem,28rem)_1fr]"
    >
      <!-- El formato -->
      <div
        class="flex flex-col min-h-0 overflow-y-auto border-r border-slate-50 dark:border-slate-800"
      >
        <div class="flex flex-col gap-3 p-4">
          <fieldset :disabled="!canEdit" class="flex flex-col gap-3">
            <section class="fmt-box">
              <label class="block">
                <span class="fmt-label">{{ t('NAME') }}</span>
                <input
                  v-model="name"
                  type="text"
                  maxlength="80"
                  class="!mb-0"
                  @input="dirty = true"
                />
              </label>
              <label class="flex items-center gap-2 text-sm">
                <input
                  v-model="isDefault"
                  type="checkbox"
                  class="m-0"
                  @change="dirty = true"
                />
                {{ t('IS_DEFAULT') }}
              </label>
              <p v-if="selected && selected.quotes" class="fmt-hint">
                {{ t('USED_BY', { count: selected.quotes }) }}
              </p>
            </section>

            <!-- Marca -->
            <section class="fmt-box">
              <h2 class="fmt-title">{{ t('BRAND.TITLE') }}</h2>
              <div class="grid grid-cols-2 gap-2">
                <label class="block">
                  <span class="fmt-label">{{ t('BRAND.COLOR') }}</span>
                  <input
                    :value="settings.brand.color"
                    type="color"
                    class="!mb-0 !h-9 !p-1"
                    @input="setOption('brand', 'color', $event.target.value)"
                  />
                </label>
                <label class="block">
                  <span class="fmt-label">{{ t('BRAND.FONT') }}</span>
                  <select
                    :value="settings.brand.font"
                    class="!mb-0"
                    @change="setOption('brand', 'font', $event.target.value)"
                  >
                    <option v-for="font in fonts" :key="font" :value="font">
                      {{ font }}
                    </option>
                  </select>
                </label>
                <label class="block">
                  <span class="fmt-label">{{ t('BRAND.PAPER') }}</span>
                  <select
                    :value="settings.brand.paper"
                    class="!mb-0"
                    @change="setOption('brand', 'paper', $event.target.value)"
                  >
                    <option value="letter">{{ t('BRAND.LETTER') }}</option>
                    <option value="a4">{{ t('BRAND.A4') }}</option>
                  </select>
                </label>
                <label v-if="settings.brand.logo_size !== 'full'" class="block">
                  <span class="fmt-label">{{ t('BRAND.LOGO_POSITION') }}</span>
                  <select
                    :value="settings.brand.logo_position"
                    class="!mb-0"
                    @change="
                      setOption('brand', 'logo_position', $event.target.value)
                    "
                  >
                    <option
                      v-for="key in ['left', 'center', 'right']"
                      :key="key"
                      :value="key"
                    >
                      {{ t(`BRAND.POSITIONS.${key}`) }}
                    </option>
                  </select>
                </label>
                <label class="block">
                  <span class="fmt-label">{{ t('BRAND.LOGO_SIZE') }}</span>
                  <select
                    :value="settings.brand.logo_size"
                    class="!mb-0"
                    @change="
                      setOption('brand', 'logo_size', $event.target.value)
                    "
                  >
                    <optgroup :label="t('BRAND.BY_HEIGHT')">
                      <option
                        v-for="key in logoHeights"
                        :key="key"
                        :value="key"
                      >
                        {{ t(`BRAND.SIZES.${key}`) }}
                      </option>
                    </optgroup>
                    <optgroup :label="t('BRAND.BY_WIDTH')">
                      <option v-for="key in logoWidths" :key="key" :value="key">
                        {{ t(`BRAND.SIZES.${key}`) }}
                      </option>
                    </optgroup>
                  </select>
                </label>
              </div>
              <div class="flex flex-col gap-1">
                <span class="fmt-label">{{ t('BRAND.FORMAT_LOGO') }}</span>
                <div class="flex items-center gap-2">
                  <img
                    v-if="selected && selected.logo_url"
                    :src="selected.logo_url"
                    alt=""
                    class="object-contain h-10 border rounded border-slate-100"
                  />
                  <label
                    class="mb-0 cursor-pointer button smooth secondary tiny"
                  >
                    {{ t('UPLOAD') }}
                    <input
                      type="file"
                      accept="image/png,image/jpeg,image/webp"
                      class="hidden"
                      @change="upload($event, 'format')"
                    />
                  </label>
                  <button
                    v-if="selected && selected.logo_url"
                    type="button"
                    class="text-xs text-red-600 hover:underline"
                    @click="dropLogo('format')"
                  >
                    {{ t('REMOVE') }}
                  </button>
                </div>
                <span class="fmt-hint">{{ t('BRAND.FORMAT_LOGO_HINT') }}</span>
                <span class="fmt-hint">{{ t('BRAND.LOGO_SIZES_HINT') }}</span>
                <p v-if="logoWarning" class="m-0 text-xs text-amber-700">
                  {{ logoWarning }}
                </p>
              </div>
            </section>

            <!-- Bloques -->
            <section class="fmt-box">
              <h2 class="fmt-title">{{ t('BLOCKS.TITLE') }}</h2>
              <p class="fmt-hint">{{ t('BLOCKS.HINT') }}</p>
              <div
                v-for="(block, index) in blocks"
                :key="block.key"
                class="border rounded-md border-slate-100 dark:border-slate-700"
              >
                <div class="flex items-center gap-2 px-2 py-1.5">
                  <input
                    type="checkbox"
                    class="m-0"
                    :checked="block.on"
                    @change="toggleBlock(block)"
                  />
                  <button
                    type="button"
                    class="flex-1 text-sm font-medium text-left"
                    :class="block.on ? '' : 'text-slate-400'"
                    @click="
                      openBlock = openBlock === block.key ? null : block.key
                    "
                  >
                    {{ t(`BLOCKS.${block.key}.TITLE`) }}
                    <span class="ml-1 text-xs font-normal text-woot-600">
                      {{ openBlock === block.key ? t('CLOSE') : t('OPTIONS') }}
                    </span>
                  </button>
                  <woot-button
                    v-tooltip="t('UP')"
                    size="tiny"
                    variant="clear"
                    color-scheme="secondary"
                    icon="chevron-up"
                    :disabled="index === 0"
                    @click="move(index, -1)"
                  />
                  <woot-button
                    v-tooltip="t('DOWN')"
                    size="tiny"
                    variant="clear"
                    color-scheme="secondary"
                    icon="chevron-down"
                    :disabled="index === blocks.length - 1"
                    @click="move(index, 1)"
                  />
                </div>
                <div
                  v-if="openBlock === block.key"
                  class="flex flex-col gap-2 px-3 pt-1 pb-3 border-t border-slate-50 dark:border-slate-800"
                >
                  <p class="fmt-hint">{{ t(`BLOCKS.${block.key}.HINT`) }}</p>
                  <!-- Alineación (solo los bloques de texto) -->
                  <div
                    v-if="alignable[block.key]"
                    class="flex items-center gap-2"
                  >
                    <span class="mb-0 fmt-label">{{ t('ALIGN.TITLE') }}</span>
                    <div
                      class="inline-flex overflow-hidden border rounded-md border-slate-100 dark:border-slate-700"
                      role="group"
                    >
                      <button
                        v-for="align in alignsFor(block)"
                        :key="align"
                        v-tooltip="alignLabel(block, align)"
                        type="button"
                        class="px-2 py-1"
                        :class="
                          alignOf(block) === align
                            ? 'bg-woot-50 text-woot-700 dark:bg-woot-800 dark:text-woot-100'
                            : 'text-slate-500 hover:bg-slate-50 dark:hover:bg-slate-800'
                        "
                        :aria-label="alignLabel(block, align)"
                        :aria-pressed="alignOf(block) === align"
                        @click="setAlign(block, align)"
                      >
                        <svg
                          width="16"
                          height="16"
                          viewBox="0 0 16 16"
                          fill="none"
                          stroke="currentColor"
                          stroke-width="1.6"
                          stroke-linecap="round"
                          aria-hidden="true"
                        >
                          <path :d="alignIcon(align)" />
                        </svg>
                      </button>
                    </div>
                  </div>
                  <!-- Encabezado: qué datos de la empresa y cuáles cambian en este formato -->
                  <template v-if="block.key === 'header'">
                    <label class="flex items-center gap-1 mb-0 text-sm">
                      <input
                        type="checkbox"
                        class="m-0"
                        :checked="settings.header.show_name"
                        @change="
                          setOption(
                            'header',
                            'show_name',
                            $event.target.checked
                          )
                        "
                      />
                      {{ t('BLOCKS.header.SHOW_NAME') }}
                    </label>
                    <div class="flex flex-wrap gap-x-3 gap-y-1">
                      <label
                        v-for="field in companyFields"
                        :key="field"
                        class="flex items-center gap-1 mb-0 text-sm"
                      >
                        <input
                          type="checkbox"
                          class="m-0"
                          :checked="has(['header', 'fields'], field)"
                          @change="toggleIn(['header', 'fields'], field)"
                        />
                        {{ t(`COMPANY.${field}`) }}
                      </label>
                    </div>
                    <p class="mt-1 mb-0 fmt-label">
                      {{ t('BLOCKS.header.QUOTE') }}
                    </p>
                    <div class="flex flex-wrap gap-x-3 gap-y-1">
                      <label
                        v-for="field in quoteFields"
                        :key="`q${field}`"
                        class="flex items-center gap-1 mb-0 text-sm"
                      >
                        <input
                          type="checkbox"
                          class="m-0"
                          :checked="has(['header', 'quote_fields'], field)"
                          @change="toggleIn(['header', 'quote_fields'], field)"
                        />
                        {{ t(`QUOTE_FIELDS.${field}`) }}
                      </label>
                    </div>
                    <span class="fmt-hint">{{
                      t('BLOCKS.header.QUOTE_HINT')
                    }}</span>
                    <p class="mt-1 mb-0 fmt-label">
                      {{ t('BLOCKS.header.SELLER') }}
                    </p>
                    <div class="flex flex-wrap gap-x-3 gap-y-1">
                      <label
                        v-for="field in sellerFields"
                        :key="`s${field}`"
                        class="flex items-center gap-1 mb-0 text-sm"
                      >
                        <input
                          type="checkbox"
                          class="m-0"
                          :checked="has(['header', 'seller_fields'], field)"
                          @change="toggleIn(['header', 'seller_fields'], field)"
                        />
                        {{ t(`SELLER.${field}`) }}
                      </label>
                    </div>
                    <span class="fmt-hint">{{
                      t('BLOCKS.header.SELLER_HINT')
                    }}</span>
                    <p class="mt-1 fmt-label">
                      {{ t('BLOCKS.header.OVERRIDE') }}
                    </p>
                    <input
                      v-for="field in companyFields"
                      :key="`o${field}`"
                      :value="(settings.header.company || {})[field]"
                      type="text"
                      class="!mb-0 text-sm"
                      :placeholder="`${t(`COMPANY.${field}`)}: ${
                        company[field] ||
                        (field === 'legal_name' ? data.account_name : '—')
                      }`"
                      @input="setCompanyOverride(field, $event.target.value)"
                    />
                  </template>
                  <div
                    v-else-if="block.key === 'client'"
                    class="flex flex-wrap gap-x-3 gap-y-1"
                  >
                    <label
                      v-for="field in clientFields"
                      :key="field"
                      class="flex items-center gap-1 mb-0 text-sm"
                    >
                      <input
                        type="checkbox"
                        class="m-0"
                        :checked="has(['client', 'fields'], field)"
                        @change="toggleIn(['client', 'fields'], field)"
                      />
                      {{ t(`CLIENT.${field}`) }}
                    </label>
                  </div>
                  <template v-else-if="block.key === 'items'">
                    <ol class="flex flex-col m-0 list-none">
                      <li
                        v-for="(column, position) in itemOrder"
                        :key="column"
                        class="flex items-center gap-1 py-0.5"
                      >
                        <input
                          type="checkbox"
                          class="m-0"
                          :title="t('BLOCKS.items.SHOW_COLUMN')"
                          :checked="has(['items', 'columns'], column)"
                          @change="toggleIn(['items', 'columns'], column)"
                        />
                        <span
                          class="w-3 text-xs text-center text-slate-500"
                          :title="
                            column.startsWith('custom_')
                              ? t('BLOCKS.items.CUSTOM_TITLE')
                              : ''
                          "
                        >
                          {{ column.startsWith('custom_') ? 'ƒ' : '' }}
                        </span>
                        <input
                          :value="labelOf('items', column)"
                          type="text"
                          maxlength="40"
                          class="!mb-0 flex-1 !py-1 text-sm"
                          :placeholder="defaultColumnLabel(column)"
                          @input="
                            setLabel('items', column, $event.target.value)
                          "
                        />
                        <woot-button
                          v-tooltip="t('UP')"
                          size="tiny"
                          variant="clear"
                          color-scheme="secondary"
                          icon="chevron-up"
                          :disabled="position === 0"
                          @click="moveColumn(position, -1)"
                        />
                        <woot-button
                          v-tooltip="t('DOWN')"
                          size="tiny"
                          variant="clear"
                          color-scheme="secondary"
                          icon="chevron-down"
                          :disabled="position === itemOrder.length - 1"
                          @click="moveColumn(position, 1)"
                        />
                      </li>
                    </ol>
                    <label class="flex items-center gap-1 mb-0 text-sm">
                      <input
                        type="checkbox"
                        class="m-0"
                        :checked="settings.items.prices_with_tax"
                        @change="
                          setOption(
                            'items',
                            'prices_with_tax',
                            $event.target.checked
                          )
                        "
                      />
                      {{ t('BLOCKS.items.PRICES_WITH_TAX') }}
                    </label>
                    <div
                      class="flex flex-col gap-2 pt-2 border-t border-slate-75 dark:border-slate-700"
                    >
                      <span class="fmt-label">
                        {{ t('BLOCKS.items.CUSTOM_TITLE') }}
                      </span>
                      <p class="fmt-hint">
                        {{ t('BLOCKS.items.CUSTOM_HINT') }}
                      </p>
                      <div
                        v-for="(column, columnIndex) in customColumns"
                        :key="columnIndex"
                        class="flex flex-col gap-1 p-2 rounded-md bg-slate-25 dark:bg-slate-800"
                      >
                        <div class="flex items-center gap-1">
                          <input
                            :value="column.label"
                            type="text"
                            maxlength="40"
                            class="!mb-0 flex-1 text-sm"
                            :placeholder="t('BLOCKS.items.CUSTOM_LABEL')"
                            @input="
                              updateColumn(
                                columnIndex,
                                'label',
                                $event.target.value
                              )
                            "
                          />
                          <select
                            :value="column.format"
                            class="!mb-0 !w-auto text-sm"
                            @change="
                              updateColumn(
                                columnIndex,
                                'format',
                                $event.target.value
                              )
                            "
                          >
                            <option
                              v-for="format in formula.formats"
                              :key="format"
                              :value="format"
                            >
                              {{ t(`BLOCKS.items.FORMATS.${format}`) }}
                            </option>
                          </select>
                          <select
                            :value="column.decimals"
                            class="!mb-0 !w-auto text-sm"
                            :title="t('BLOCKS.items.DECIMALS')"
                            @change="
                              updateColumn(
                                columnIndex,
                                'decimals',
                                Number($event.target.value)
                              )
                            "
                          >
                            <option v-for="n in 5" :key="n" :value="n - 1">
                              {{ t('BLOCKS.items.DECIMALS_N', { n: n - 1 }) }}
                            </option>
                          </select>
                          <woot-button
                            size="tiny"
                            variant="clear"
                            color-scheme="alert"
                            icon="dismiss"
                            :title="t('BLOCKS.items.CUSTOM_REMOVE')"
                            @click="removeColumn(columnIndex)"
                          />
                        </div>
                        <input
                          :value="column.formula"
                          type="text"
                          maxlength="200"
                          class="!mb-0 font-mono text-sm"
                          :placeholder="t('BLOCKS.items.CUSTOM_FORMULA')"
                          @input="
                            updateColumn(
                              columnIndex,
                              'formula',
                              $event.target.value
                            )
                          "
                        />
                        <span
                          v-if="formulaError(columnIndex)"
                          class="text-xs text-red-600 dark:text-red-400"
                        >
                          {{ formulaError(columnIndex) }}
                        </span>
                      </div>
                      <div
                        v-if="customColumns.length < formula.max"
                        class="flex flex-wrap items-center gap-1"
                      >
                        <woot-button
                          size="tiny"
                          variant="smooth"
                          icon="add"
                          @click="addColumn()"
                        >
                          {{ t('BLOCKS.items.CUSTOM_ADD') }}
                        </woot-button>
                        <span class="fmt-hint">
                          {{ t('BLOCKS.items.PRESETS_TITLE') }}
                        </span>
                        <woot-button
                          v-for="(_, preset) in formulaPresets"
                          :key="preset"
                          size="tiny"
                          variant="link"
                          @click="addColumn(preset)"
                        >
                          {{ t(`BLOCKS.items.PRESETS.${preset}`) }}
                        </woot-button>
                      </div>
                      <p class="fmt-hint">
                        {{
                          t('BLOCKS.items.CUSTOM_VARIABLES', {
                            variables: formula.variables.join(', '),
                            functions: formula.functions
                              .map(f => `${f}()`)
                              .join(', '),
                          })
                        }}
                      </p>
                    </div>
                  </template>
                  <template v-else-if="block.key === 'totals'">
                    <label
                      v-for="key in [
                        'tax_breakdown',
                        'withholdings',
                        'amount_in_words',
                      ]"
                      :key="key"
                      class="flex items-center gap-1 mb-0 text-sm"
                    >
                      <input
                        type="checkbox"
                        class="m-0"
                        :checked="settings.totals[key]"
                        @change="
                          setOption('totals', key, $event.target.checked)
                        "
                      />
                      {{ t(`BLOCKS.totals.${key}`) }}
                    </label>
                    <div
                      class="flex flex-col gap-1 pt-2 border-t border-slate-75 dark:border-slate-700"
                    >
                      <span class="fmt-label">
                        {{ t('BLOCKS.totals.LABELS_TITLE') }}
                      </span>
                      <p class="fmt-hint">
                        {{ t('BLOCKS.totals.LABELS_HINT') }}
                      </p>
                      <input
                        v-for="key in totalLabelKeys"
                        :key="key"
                        :value="labelOf('totals', key)"
                        type="text"
                        maxlength="40"
                        class="!mb-0 !py-1 text-sm"
                        :placeholder="defaultTotalLabel(key)"
                        @input="setLabel('totals', key, $event.target.value)"
                      />
                    </div>
                  </template>
                  <template v-else-if="block.key === 'signatures'">
                    <div
                      v-for="key in ['seller', 'client']"
                      :key="key"
                      class="flex flex-col gap-1 p-2 rounded bg-slate-25 dark:bg-slate-900"
                    >
                      <label class="flex items-center gap-1 mb-0 text-sm">
                        <input
                          type="checkbox"
                          class="m-0"
                          :checked="settings.signatures[key]"
                          @change="
                            setOption('signatures', key, $event.target.checked)
                          "
                        />
                        <span class="font-medium">
                          {{ t(`BLOCKS.signatures.${key}`) }}
                        </span>
                      </label>
                      <template v-if="settings.signatures[key]">
                        <template v-if="key === 'client'">
                          <span class="fmt-label">
                            {{ t('BLOCKS.signatures.CLIENT_NAME') }}
                          </span>
                          <select
                            :value="settings.signatures.client_name"
                            class="!mb-0 text-sm"
                            @change="
                              setOption(
                                'signatures',
                                'client_name',
                                $event.target.value
                              )
                            "
                          >
                            <option
                              v-for="clientName in signatureOptions.clientNames"
                              :key="clientName"
                              :value="clientName"
                            >
                              {{
                                t(
                                  `BLOCKS.signatures.CLIENT_NAMES.${clientName}`
                                )
                              }}
                            </option>
                          </select>
                        </template>
                        <span class="fmt-label">
                          {{ t('BLOCKS.signatures.LINES') }}
                        </span>
                        <div class="flex flex-wrap gap-x-3 gap-y-1">
                          <label
                            v-for="field in key === 'seller'
                              ? signatureOptions.sellerFields
                              : signatureOptions.clientFields"
                            :key="field"
                            class="flex items-center gap-1 mb-0 text-sm"
                          >
                            <input
                              type="checkbox"
                              class="m-0"
                              :checked="
                                has(['signatures', `${key}_fields`], field)
                              "
                              @change="
                                toggleIn(['signatures', `${key}_fields`], field)
                              "
                            />
                            {{ t(`BLOCKS.signatures.FIELDS.${key}.${field}`) }}
                          </label>
                        </div>
                        <textarea
                          :id="`fmt-sign-${key}`"
                          :value="settings.signatures[`${key}_text`]"
                          rows="2"
                          class="!mb-0 text-sm"
                          :placeholder="
                            t(`BLOCKS.signatures.TEXT_PLACEHOLDER.${key}`)
                          "
                          @input="
                            setSignatureText(`${key}_text`, $event.target.value)
                          "
                        />
                        <VariableChips
                          :variables="variableNames"
                          :target="`fmt-sign-${key}`"
                        />
                      </template>
                    </div>
                    <label class="block">
                      <span class="fmt-label">
                        {{ t('BLOCKS.signatures.SPACE') }}
                      </span>
                      <select
                        :value="settings.signatures.space || 'normal'"
                        class="!mb-0 text-sm"
                        @change="
                          setOption('signatures', 'space', $event.target.value)
                        "
                      >
                        <option
                          v-for="space in signatureOptions.spaces"
                          :key="space"
                          :value="space"
                        >
                          {{ t(`BLOCKS.signatures.SPACES.${space}`) }}
                        </option>
                      </select>
                    </label>
                    <span class="fmt-hint">
                      {{ t('BLOCKS.signatures.ACCEPTED_HINT') }}
                    </span>
                  </template>
                  <template v-if="textBlocks.includes(block.key)">
                    <textarea
                      :id="`fmt-text-${block.key}`"
                      :value="settings[block.key].text"
                      rows="4"
                      maxlength="20000"
                      class="!mb-0 text-sm"
                      :placeholder="t(`BLOCKS.${block.key}.PLACEHOLDER`)"
                      @input="setOption(block.key, 'text', $event.target.value)"
                    />
                    <VariableChips
                      :variables="variableNames"
                      :target="`fmt-text-${block.key}`"
                    />
                  </template>
                </div>
              </div>
            </section>

            <!-- Hojas del PDF: encabezado y pie por hoja -->
            <section class="fmt-box">
              <h2 class="fmt-title">{{ t('PAGES.TITLE') }}</h2>
              <p class="fmt-hint">{{ t('PAGES.HINT') }}</p>
              <p v-if="!pdfPaged" class="m-0 text-xs text-amber-700">
                {{ t('PAGES.NOT_SUPPORTED') }}
              </p>
              <label class="block">
                <span class="fmt-label">{{ t('PAGES.HEADER') }}</span>
                <select
                  :value="settings.pages.header"
                  class="!mb-0 text-sm"
                  @change="setOption('pages', 'header', $event.target.value)"
                >
                  <option
                    v-for="mode in pageOptions.headers"
                    :key="mode"
                    :value="mode"
                  >
                    {{ t(`PAGES.HEADERS.${mode}`) }}
                  </option>
                </select>
              </label>
              <p
                v-if="!blockOn('header') && settings.pages.header !== 'first'"
                class="fmt-hint !text-amber-700 dark:!text-amber-400"
              >
                {{ t('PAGES.HEADER_BLOCK_OFF') }}
              </p>
              <div
                v-if="settings.pages.header === 'reduced'"
                class="flex flex-wrap gap-x-3 gap-y-1"
              >
                <span class="w-full fmt-hint">
                  {{ t('PAGES.REDUCED_TITLE') }}
                </span>
                <label
                  v-for="field in pageOptions.reduced_fields"
                  :key="field"
                  class="flex items-center gap-1 mb-0 text-sm"
                >
                  <input
                    type="checkbox"
                    class="m-0"
                    :checked="has(['pages', 'reduced_fields'], field)"
                    @change="toggleIn(['pages', 'reduced_fields'], field)"
                  />
                  {{ t(`PAGES.REDUCED_FIELDS.${field}`) }}
                </label>
              </div>
              <label v-if="settings.pages.header === 'all'" class="block">
                <span class="fmt-label">{{ t('PAGES.HEADER_HEIGHT') }}</span>
                <select
                  :value="settings.pages.header_height"
                  class="!mb-0 text-sm"
                  @change="
                    setOption('pages', 'header_height', $event.target.value)
                  "
                >
                  <option
                    v-for="height in pageOptions.header_heights"
                    :key="height"
                    :value="height"
                  >
                    {{
                      height === 'auto'
                        ? t('PAGES.HEIGHT_AUTO')
                        : t('PAGES.HEIGHT_MM', { mm: height })
                    }}
                  </option>
                </select>
              </label>
              <label class="block">
                <span class="fmt-label">{{ t('PAGES.FOOTER') }}</span>
                <select
                  :value="settings.pages.footer"
                  class="!mb-0 text-sm"
                  @change="setOption('pages', 'footer', $event.target.value)"
                >
                  <option
                    v-for="mode in pageOptions.footers"
                    :key="mode"
                    :value="mode"
                  >
                    {{ t(`PAGES.FOOTERS.${mode}`) }}
                  </option>
                </select>
              </label>
              <p
                v-if="
                  !blockOn('footer') &&
                  ['all', 'last'].includes(settings.pages.footer)
                "
                class="fmt-hint !text-amber-700 dark:!text-amber-400"
              >
                {{ t('PAGES.FOOTER_BLOCK_OFF') }}
              </p>
              <template v-if="settings.pages.footer === 'page_and_end'">
                <p class="fmt-hint">{{ t('PAGES.PAGE_FOOTER_NOTE') }}</p>
                <textarea
                  id="fmt-page-footer-text"
                  :value="settings.pages.page_footer_text"
                  rows="2"
                  maxlength="300"
                  class="!mb-0 text-sm"
                  :placeholder="
                    t('PAGES.PAGE_FOOTER_PLACEHOLDER', {
                      folio: '{{folio}}',
                      cliente: '{{cliente}}',
                    })
                  "
                  @input="
                    setOption('pages', 'page_footer_text', $event.target.value)
                  "
                />
                <VariableChips
                  :variables="variableNames"
                  target="fmt-page-footer-text"
                />
                <div class="flex flex-wrap gap-x-3 gap-y-1">
                  <label
                    v-for="field in pageOptions.page_footer_fields"
                    :key="field"
                    class="flex items-center gap-1 mb-0 text-sm"
                  >
                    <input
                      type="checkbox"
                      class="m-0"
                      :checked="has(['pages', 'page_footer_fields'], field)"
                      @change="toggleIn(['pages', 'page_footer_fields'], field)"
                    />
                    {{ t(`PAGES.PAGE_FOOTER_FIELDS.${field}`) }}
                  </label>
                </div>
              </template>
              <label class="block">
                <span class="fmt-label">{{ t('PAGES.SIGNATURES') }}</span>
                <select
                  :value="settings.pages.signatures"
                  class="!mb-0 text-sm"
                  @change="
                    setOption('pages', 'signatures', $event.target.value)
                  "
                >
                  <option
                    v-for="mode in pageOptions.signatures"
                    :key="mode"
                    :value="mode"
                  >
                    {{ t(`PAGES.SIGNATURES_MODES.${mode}`) }}
                  </option>
                </select>
              </label>
              <p
                v-if="settings.pages.signatures !== 'in_place'"
                class="fmt-hint"
              >
                {{ t('PAGES.SIGNATURES_HINT') }}
              </p>
              <label
                v-for="key in ['page_numbers', 'repeat_table_header']"
                :key="key"
                class="flex items-center gap-1 mb-0 text-sm"
              >
                <input
                  type="checkbox"
                  class="m-0"
                  :checked="settings.pages[key]"
                  @change="setOption('pages', key, $event.target.checked)"
                />
                {{ t(`PAGES.${key.toUpperCase()}`) }}
              </label>
            </section>
          </fieldset>

          <!-- Datos de la empresa: para todos los formatos -->
          <fieldset :disabled="!canEdit" class="fmt-box">
            <h2 class="fmt-title">{{ t('COMPANY.TITLE') }}</h2>
            <p class="fmt-hint">{{ t('COMPANY.HINT') }}</p>
            <label v-for="field in companyFields" :key="field" class="block">
              <span class="fmt-label">{{ t(`COMPANY.${field}`) }}</span>
              <input
                v-model="company[field]"
                type="text"
                class="!mb-0"
                :maxlength="field === 'address' ? 300 : 120"
                :placeholder="field === 'legal_name' ? data.account_name : ''"
                @input="companyDirty = true"
              />
            </label>
            <div class="flex flex-col gap-1">
              <span class="fmt-label">{{ t('COMPANY.LOGO') }}</span>
              <div class="flex items-center gap-2">
                <img
                  v-if="company.logo_url"
                  :src="company.logo_url"
                  alt=""
                  class="object-contain h-10 border rounded border-slate-100"
                />
                <label class="mb-0 cursor-pointer button smooth secondary tiny">
                  {{ t('UPLOAD') }}
                  <input
                    type="file"
                    accept="image/png,image/jpeg,image/webp"
                    class="hidden"
                    @change="upload($event, 'company')"
                  />
                </label>
                <button
                  v-if="company.logo_url"
                  type="button"
                  class="text-xs text-red-600 hover:underline"
                  @click="dropLogo('company')"
                >
                  {{ t('REMOVE') }}
                </button>
              </div>
            </div>
            <woot-button
              v-if="canEdit"
              size="small"
              variant="smooth"
              class="self-start"
              :is-loading="saving"
              :disabled="!companyDirty"
              @click="saveCompany"
            >
              {{ t('COMPANY.SAVE') }}
            </woot-button>
          </fieldset>
        </div>
        <div
          v-if="canEdit"
          class="sticky bottom-0 flex items-center justify-between gap-2 px-4 py-3 mt-auto bg-white border-t dark:bg-slate-900 border-slate-50 dark:border-slate-800"
        >
          <span class="text-xs text-slate-500">
            {{ dirty ? t('UNSAVED') : '' }}
          </span>
          <woot-button
            size="small"
            :is-loading="saving"
            :disabled="!dirty"
            @click="save"
          >
            {{ t('SAVE') }}
          </woot-button>
        </div>
      </div>

      <!-- Vista previa -->
      <div class="flex flex-col min-h-0 p-4 bg-slate-50 dark:bg-slate-800">
        <div class="flex items-center justify-between mb-2">
          <span class="text-sm font-medium text-slate-700 dark:text-slate-200">
            {{ t('PREVIEW') }}
          </span>
          <span class="flex items-center gap-2 text-xs text-slate-500">
            {{ previewLoading ? t('UPDATING') : t('PREVIEW_HINT') }}
            <woot-button
              v-if="data && data.pdf"
              size="tiny"
              variant="smooth"
              icon="document"
              :is-loading="pdfLoading"
              :title="t('PAGES.VIEW_PDF_HINT')"
              @click="openPdf"
            >
              {{ t('PAGES.VIEW_PDF') }}
            </woot-button>
          </span>
        </div>
        <iframe
          :srcdoc="previewHtml"
          :title="t('PREVIEW')"
          class="flex-1 w-full max-w-4xl mx-auto bg-white border-0 rounded shadow-sm min-h-[36rem]"
        />
        <p v-if="data && !data.pdf" class="mt-2 text-xs text-amber-700">
          {{ t('NO_PDF') }}
        </p>
      </div>
    </div>
    <woot-modal
      :show="!!exportOptions"
      :on-close="() => (exportOptions = null)"
    >
      <div v-if="exportOptions" class="flex flex-col gap-3 p-6">
        <h3 class="m-0 text-lg font-semibold">
          {{ t('TRANSFER.EXPORT_TITLE', { name }) }}
        </h3>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('TRANSFER.EXPORT_INTRO') }}
        </p>
        <label
          class="flex items-start gap-2 text-sm"
          :class="{ 'opacity-50': !(selected && selected.logo_url) }"
        >
          <input
            v-model="exportOptions.logo"
            type="checkbox"
            class="mt-1"
            :disabled="!(selected && selected.logo_url)"
          />
          <span>
            {{ t('TRANSFER.WITH_LOGO') }}
            <span class="block text-xs text-slate-500">{{
              selected && selected.logo_url
                ? t('TRANSFER.WITH_LOGO_HINT')
                : t('TRANSFER.NO_OWN_LOGO')
            }}</span>
          </span>
        </label>
        <label
          class="flex items-start gap-2 text-sm"
          :class="{ 'opacity-50': !hasOwnCompany() }"
        >
          <input
            v-model="exportOptions.company"
            type="checkbox"
            class="mt-1"
            :disabled="!hasOwnCompany()"
          />
          <span>
            {{ t('TRANSFER.WITH_COMPANY') }}
            <span class="block text-xs text-slate-500">{{
              hasOwnCompany()
                ? t('TRANSFER.WITH_COMPANY_HINT')
                : t('TRANSFER.NO_OWN_COMPANY')
            }}</span>
          </span>
        </label>
        <div class="flex justify-end gap-2">
          <woot-button variant="clear" @click="exportOptions = null">
            {{ t('TRANSFER.CANCEL') }}
          </woot-button>
          <woot-button
            icon="arrow-download"
            :is-loading="saving"
            :disabled="saving"
            @click="exportFormat"
          >
            {{ t('TRANSFER.DOWNLOAD') }}
          </woot-button>
        </div>
      </div>
    </woot-modal>
  </div>
</template>

<style scoped>
.fmt-box {
  @apply flex flex-col gap-2 p-3 border rounded-lg border-slate-75 dark:border-slate-700;
}
.fmt-title {
  @apply m-0 text-sm font-semibold text-slate-800 dark:text-slate-100;
}
.fmt-label {
  @apply block mb-1 text-xs font-medium text-slate-600 dark:text-slate-300;
}
.fmt-hint {
  @apply m-0 text-xs text-slate-500 dark:text-slate-400;
}
</style>
