<!--
  Campaña con IA · Ofrecer — en «La campaña» (también Reactivar): los productos del Catálogo que se ofrecen (llegan con su nombre, precio,
  descripción y foto; la foto se pega sola como imagen de la campaña: evento photo), el precio de promoción de cada
  uno (precio o % de descuento, con el normal a la vista), la vigencia (la campaña termina sola ese día) y lo demás que
  sabe la IA va en «Qué sabe» (CampaignKnowledge, sin offerHiddenFacts). Backend: TrackingCampaigns::OfferProducts.
  Dos caminos arriba:
    catalog  «Del Catálogo»: se busca y se elige
    flyer    «No está en el Catálogo»: se sube el flyer (va con el primer mensaje), «Leer el flyer con IA» llena el
             formulario (TrackingCampaigns::FlyerReader: el vendedor no ve la imagen, lo que dice tiene que quedar
             escrito) y «Agregar a la oferta» lo graba como «No catalogado» (Motor2Campaigns::OfferItemsController), así
             la IA lo dice con su precio de promoción y lo puede cotizar.
  2026-12-15: Ofrecer («Vender productos») queda solo con el Catálogo; lo de un flyer sin productos es «Conseguir prospectos».
  El camino del flyer sigue solo en Reactivar y en las campañas de Ofrecer que ya traen algo de un flyer.
  .sync: brief (products [{ catalog_item_id, promo_price }], valid_until, facts…) · emite files al subir el flyer
-->
<script>
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import CatalogPicker from 'dashboard/views/gestorTickets/catalog/CatalogPicker.vue';
import { formatMoney } from 'dashboard/helper/caseCommercial';
import { useAlert } from 'dashboard/composables';
import Motor2CampaignsAPI from 'dashboard/api/motor2Campaigns';

// Lo que no se pide en la ficha: con productos, el Catálogo ya dice qué es y cuánto cuesta; la vigencia va aquí.
export const offerHiddenFacts = (kind, products) => {
  if (!(products || []).length) return ['valid_until'];
  return kind === 'reactivate'
    ? ['incentive', 'valid_until']
    : ['what_is', 'price', 'valid_until'];
};

const round2 = n => Math.round(Number(n) * 100) / 100;
const IMAGE_TYPES = ['image/jpeg', 'image/png'];
const blankFlyer = () => ({
  name: '',
  price: '',
  promo_price: '',
  description: '',
  tax_in: true, // lo normal en un flyer al público
});

export default {
  name: 'OfferProducts',
  components: { CatalogPicker },
  props: {
    brief: { type: Object, required: true },
    // offer | reactivate (en Reactivar, lo del Catálogo es el incentivo para que vuelva)
    kind: { type: String, default: 'offer' },
    campaignId: { type: Number, default: null },
    save: { type: Function, required: true },
  },
  emits: ['update:brief', 'photo', 'catalog', 'files'],
  data() {
    return {
      items: {},
      source: 'catalog',
      // Ya trae algo «No catalogado» (de un flyer): se queda el camino del flyer.
      flyerItems: false,
      flyer: blankFlyer(),
      flyerFile: null,
      uploading: false,
      reading: false,
      adding: false,
    };
  },
  computed: {
    // De dónde se agrega: Ofrecer, solo del Catálogo (salvo las que ya traen algo de un flyer).
    sources() {
      return this.kind === 'offer' && !this.flyerItems
        ? ['catalog']
        : ['catalog', 'flyer'];
    },
    products() {
      return this.brief.products || [];
    },
    canAdd() {
      return !!this.flyer.name.trim() && !this.adding;
    },
    // Los textos de Reactivar donde cambian.
    prefix() {
      return this.kind === 'reactivate'
        ? 'CAMPAIGNS2.REACT_FLOW'
        : 'CAMPAIGNS2.OFFER_FLOW';
    },
  },
  mounted() {
    this.loadItems();
  },
  methods: {
    // «990.0» (como se guarda) → «990»; mientras escribe, tal cual.
    plainPrice(value) {
      return String(value || '').replace(/\.0+$/, '');
    },
    // El precio de promoción es como el del Catálogo: con el IVA aparte o ya incluido. La cotización lo suma.
    taxNote(item) {
      if (!item || !Number(item.tax_percent)) return '';
      return ` · ${this.t(item.price_includes_tax ? 'TAX_IN' : 'TAX_OUT')}`;
    },
    t(key, params) {
      const own = `${this.prefix}.${key}`;
      return this.$te(own)
        ? this.$t(own, params)
        : this.$t(`CAMPAIGNS2.OFFER_FLOW.${key}`, params);
    },
    set(field, value) {
      this.$emit('update:brief', { ...this.brief, [field]: value });
    },
    // Los productos ya elegidos (campaña guardada): sus datos del Catálogo.
    async loadItems() {
      const ids = this.products.map(p => p.catalog_item_id);
      if (!ids.length) return;
      try {
        const { data } = await CatalogItemsAPI.search({
          ids: ids.join(','),
          active: 'all',
        });
        const map = {};
        (data.catalog_items || []).forEach(item => {
          map[item.id] = item;
        });
        this.items = map;
        this.$emit('catalog', map);
        // Con algo «No catalogado» (de un flyer), se abre ese camino.
        if (Object.values(map).some(i => i.catalog_status === 'uncatalogued')) {
          this.flyerItems = true;
          this.source = 'flyer';
        }
      } catch {
        // se ven sin sus datos
      }
    },
    add(item) {
      if (this.products.some(p => p.catalog_item_id === item.id)) return;
      this.$set(this.items, item.id, item);
      this.$emit('catalog', this.items);
      this.set('products', [
        ...this.products,
        { catalog_item_id: item.id, promo_price: '' },
      ]);
      if (item.image_url) this.$emit('photo', item.id);
    },
    uncatalogued(row) {
      const item = this.items[row.catalog_item_id];
      return !!item && item.catalog_status === 'uncatalogued';
    },
    // «No está en el Catálogo» · 1 · el flyer: se guarda la campaña y va con el primer mensaje.
    async onFlyer(event) {
      const [file] = Array.from(event.target.files || []);
      event.target.value = '';
      if (!file) return;
      if (file.type.startsWith('image/') && !IMAGE_TYPES.includes(file.type)) {
        useAlert(this.t('FLYER.IMAGE_TYPE'));
        return;
      }
      this.uploading = true;
      try {
        const saved = await this.save();
        if (!saved) return;
        const id = typeof saved === 'number' ? saved : this.campaignId;
        const { data } = await Motor2CampaignsAPI.uploadFlyer(
          id,
          file,
          this.t('FLYER.ABOUT')
        );
        this.flyerFile = { ...data, campaignId: id };
        this.$emit('files', data);
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('FLYER.UPLOAD_ERROR'));
      } finally {
        this.uploading = false;
      }
    },
    // · 2 · «Leer el flyer con IA»: llena el formulario y lo que falte de la ficha; la persona lo revisa.
    async readFlyer() {
      if (!this.flyerFile) return;
      this.reading = true;
      try {
        const { data } = await Motor2CampaignsAPI.readFlyer(
          this.flyerFile.campaignId,
          this.flyerFile.id
        );
        this.applyFlyer(data.flyer || {});
        useAlert(this.t('FLYER.READ_DONE'));
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('FLYER.READ_ERROR'));
      } finally {
        this.reading = false;
      }
    },
    applyFlyer(read) {
      this.flyer = {
        name: read.name || this.flyer.name,
        price: this.plainPrice(read.price || this.flyer.price),
        promo_price: this.plainPrice(
          read.promo_price || this.flyer.promo_price
        ),
        tax_in: this.flyer.tax_in,
        description: read.what_is || this.flyer.description,
      };
      const facts = { ...(this.brief.facts || {}) };
      ['conditions', 'audience', 'more'].forEach(key => {
        if (read[key] && !facts[key]) facts[key] = read[key];
      });
      this.$emit('update:brief', {
        ...this.brief,
        facts,
        valid_until: this.brief.valid_until || read.valid_until || '',
      });
    },
    // · 3 · «Agregar a la oferta»: se graba como «No catalogado» y entra como cualquier producto, con su promoción.
    async addFlyerItem() {
      if (!this.canAdd) return;
      this.adding = true;
      try {
        const { data } = await Motor2CampaignsAPI.offerItem({
          name: this.flyer.name.trim(),
          price: this.flyer.price || this.flyer.promo_price || 0,
          description: this.flyer.description,
          price_includes_tax: this.flyer.tax_in,
        });
        const item = data.catalog_item;
        if (this.products.some(p => p.catalog_item_id === item.id)) {
          useAlert(this.t('FLYER.ALREADY'));
          return;
        }
        this.$set(this.items, item.id, item);
        this.$emit('catalog', this.items);
        const promo =
          this.flyer.promo_price && this.flyer.price
            ? this.flyer.promo_price
            : '';
        this.set('products', [
          ...this.products,
          { catalog_item_id: item.id, promo_price: promo },
        ]);
        this.flyer = blankFlyer();
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('FLYER.ADD_ERROR'));
      } finally {
        this.adding = false;
      }
    },
    remove(index) {
      this.set(
        'products',
        this.products.filter((_p, i) => i !== index)
      );
    },
    setPromo(index, value) {
      const rows = this.products.map((p, i) =>
        i === index ? { ...p, promo_price: value } : p
      );
      this.set('products', rows);
    },
    // % de descuento ↔ precio de promoción.
    percent(row) {
      const item = this.items[row.catalog_item_id];
      if (!item || !row.promo_price || !item.price) return '';
      return Math.round((1 - Number(row.promo_price) / item.price) * 100);
    },
    setPercent(index, row, value) {
      const item = this.items[row.catalog_item_id];
      if (!item) return;
      const pct = Number(value);
      this.setPromo(
        index,
        pct > 0 && pct < 100 ? String(round2(item.price * (1 - pct / 100))) : ''
      );
    },
    money(value, item) {
      return formatMoney(value, (item && item.currency) || 'MXN');
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <section
      class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <p class="m-0 text-sm font-semibold">{{ t('PRODUCTS_TITLE') }}</p>
      <div
        v-if="sources.length > 1"
        class="flex flex-wrap gap-2"
        data-test="offer-source"
      >
        <button
          v-for="value in sources"
          :key="value"
          type="button"
          class="px-3 py-1 text-sm border rounded-md"
          :class="
            source === value
              ? 'border-woot-500 bg-woot-25 text-woot-700 dark:bg-woot-900/20'
              : 'border-slate-200 text-slate-600 dark:border-slate-600'
          "
          @click="source = value"
        >
          {{ t(`SOURCES.${value}`) }}
        </button>
      </div>
      <p v-if="source === 'catalog'" class="m-0 text-xs text-slate-500">
        {{ t('PRODUCTS_HINT') }}
      </p>

      <!-- No está en el Catálogo: el flyer, leerlo con IA y agregarlo como «No catalogado» -->
      <div
        v-else
        class="flex flex-col gap-2 p-2 rounded-md bg-slate-25 dark:bg-slate-800"
        data-test="offer-flyer"
      >
        <p class="m-0 text-xs text-slate-500">{{ t('FLYER.HINT') }}</p>
        <div class="flex flex-wrap items-center gap-2">
          <label
            class="px-3 py-1 mb-0 text-sm border rounded-md cursor-pointer border-woot-400 text-woot-700"
          >
            {{
              uploading
                ? t('FLYER.UPLOADING')
                : flyerFile
                ? t('FLYER.OTHER')
                : t('FLYER.UPLOAD')
            }}
            <input
              type="file"
              class="hidden"
              accept="image/jpeg,image/png,application/pdf"
              :disabled="uploading"
              @change="onFlyer"
            />
          </label>
          <woot-button
            v-if="flyerFile && flyerFile.image"
            size="small"
            variant="smooth"
            icon="wand"
            :is-loading="reading"
            @click="readFlyer"
          >
            {{ t('FLYER.READ') }}
          </woot-button>
          <span v-if="flyerFile" class="text-xs text-slate-500">
            {{ t('FLYER.UPLOADED', { name: flyerFile.filename }) }}
          </span>
        </div>
        <img
          v-if="flyerFile && flyerFile.image && flyerFile.url"
          :src="flyerFile.url"
          alt=""
          class="object-contain h-32 rounded w-fit"
        />
        <div class="grid grid-cols-1 gap-2 sm:grid-cols-[1fr_10rem_11rem]">
          <label class="block text-xs text-slate-600 dark:text-slate-300">
            {{ t('FLYER.NAME') }}
            <input
              v-model="flyer.name"
              type="text"
              maxlength="200"
              class="!mb-0"
            />
          </label>
          <label class="block text-xs text-slate-600 dark:text-slate-300">
            {{ t('FLYER.PRICE') }}
            <input
              v-model="flyer.price"
              type="number"
              min="0"
              step="0.01"
              class="!mb-0"
            />
          </label>
          <label class="block text-xs text-slate-600 dark:text-slate-300">
            {{ t('FLYER.PROMO') }}
            <input
              v-model="flyer.promo_price"
              type="number"
              min="0"
              step="0.01"
              class="!mb-0"
            />
          </label>
        </div>
        <textarea
          v-model="flyer.description"
          rows="2"
          maxlength="500"
          class="!mb-0"
          :placeholder="t('FLYER.DESCRIPTION')"
        />
        <label class="flex items-center gap-2 mb-0 text-xs">
          <input v-model="flyer.tax_in" type="checkbox" class="!m-0" />
          {{ t('FLYER.TAX_IN') }}
        </label>
        <div class="flex flex-wrap items-center gap-2">
          <woot-button
            size="small"
            :is-disabled="!canAdd"
            :is-loading="adding"
            @click="addFlyerItem"
          >
            {{ t('FLYER.ADD') }}
          </woot-button>
          <span class="text-xs text-slate-500">{{ t('FLYER.ADD_HINT') }}</span>
        </div>
      </div>
      <div
        v-for="(row, index) in products"
        :key="row.catalog_item_id"
        class="grid items-center grid-cols-1 gap-2 p-2 rounded-md sm:grid-cols-[3rem_1fr_7rem_8rem_5rem_auto] bg-slate-25 dark:bg-slate-800"
      >
        <img
          v-if="
            items[row.catalog_item_id] && items[row.catalog_item_id].image_url
          "
          :src="items[row.catalog_item_id].image_url"
          alt=""
          class="object-cover w-12 h-12 rounded"
        />
        <span v-else class="w-12 h-12 rounded bg-slate-100 dark:bg-slate-700" />
        <span class="min-w-0 text-sm">
          <span class="block font-medium truncate">
            {{
              items[row.catalog_item_id]
                ? items[row.catalog_item_id].name
                : `#${row.catalog_item_id}`
            }}
            <span
              v-if="uncatalogued(row)"
              class="px-1 ml-1 text-[10px] font-normal rounded bg-amber-50 text-amber-700"
            >
              {{ t('FLYER.TAG') }}
            </span>
          </span>
          <span
            v-if="items[row.catalog_item_id]"
            class="block text-xs text-slate-500"
          >
            {{
              t('NORMAL', {
                price: money(
                  items[row.catalog_item_id].price,
                  items[row.catalog_item_id]
                ),
              })
            }}{{ taxNote(items[row.catalog_item_id]) }}
          </span>
        </span>
        <span class="text-xs text-slate-500 sm:text-right">
          {{ t('PROMO') }}
        </span>
        <input
          :value="plainPrice(row.promo_price)"
          type="number"
          min="0"
          step="0.01"
          class="!mb-0 !h-8 !py-0 !px-2 text-xs"
          :placeholder="t('PROMO_PLACEHOLDER')"
          @input="setPromo(index, $event.target.value)"
        />
        <label class="flex items-center gap-1 mb-0 text-xs text-slate-500">
          <input
            :value="percent(row)"
            type="number"
            min="0"
            max="99"
            class="!mb-0 !h-8 !py-0 !w-14 text-sm"
            @change="setPercent(index, row, $event.target.value)"
          />
          %
        </label>
        <woot-button
          v-tooltip="t('REMOVE')"
          variant="clear"
          color-scheme="alert"
          size="small"
          icon="delete"
          @click="remove(index)"
        />
      </div>
      <CatalogPicker
        v-if="source === 'catalog'"
        :allow-free="false"
        @select="add"
      />
    </section>

    <section
      class="flex flex-wrap items-center gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <span class="text-sm font-semibold">{{ t('VALID_UNTIL') }}</span>
      <input
        :value="brief.valid_until"
        type="date"
        class="!mb-0 !w-48"
        @input="set('valid_until', $event.target.value)"
      />
      <span class="w-full text-xs text-slate-500">{{ t('VALID_HINT') }}</span>
    </section>
  </div>
</template>
