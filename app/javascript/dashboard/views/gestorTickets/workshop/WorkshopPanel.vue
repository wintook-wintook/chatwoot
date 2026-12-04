<!--
  Plan-Servicio-Taller-Equipos — el panel «Taller» de una orden de taller (pestaña Conceptos del caso): el equipo con
  su identificador, datos y última lectura; la fecha promesa; la hoja de recepción (lo revisado, la falla, fotos y
  firma); las lecturas (y anotar otra); las refacciones pedidas (pedir, «Llegó», cancelar); el margen de la orden y su
  garantía. Al marcar que llegó la última refacción, la orden pasa sola a «En reparación».
-->
<script>
import { useAlert } from 'dashboard/composables';
import WorkshopAPI from 'dashboard/api/workshop';

export default {
  name: 'WorkshopPanel',
  props: {
    ticket: { type: Object, required: true },
  },
  emits: ['updated'],
  data() {
    return {
      data: null,
      reading: '',
      part: {
        description: '',
        supplier: '',
        unit_cost: '',
        quantity: 1,
        expected_on: '',
      },
      adding: false,
      busy: false,
    };
  },
  computed: {
    equipment() {
      return this.data?.equipment;
    },
    reception() {
      return this.data?.reception;
    },
    unit() {
      return this.equipment?.meter_unit || '';
    },
    sheet() {
      return (this.reception?.sheet || []).filter(
        i => i.kind !== 'photo' && i.answer
      );
    },
  },
  watch: {
    'ticket.id': 'load',
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`WORKSHOP.PANEL.${key}`, params);
    },
    async load() {
      const { data } = await WorkshopAPI.panel(this.ticket.id);
      this.data = data;
    },
    when(value, withTime = false) {
      if (!value) return '—';
      const date = new Date(value);
      return withTime
        ? date.toLocaleString('es-MX', {
            dateStyle: 'medium',
            timeStyle: 'short',
          })
        : date.toLocaleDateString('es-MX', { dateStyle: 'medium' });
    },
    money(value) {
      return new Intl.NumberFormat('es-MX', {
        style: 'currency',
        currency: 'MXN',
      }).format(value || 0);
    },
    async run(call, done) {
      this.busy = true;
      try {
        const { data } = await call();
        this.data = data;
        if (data.warning) useAlert(data.warning);
        else if (done) useAlert(done);
        this.$emit('updated');
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('WORKSHOP.TYPES.ERROR')
        );
      } finally {
        this.busy = false;
      }
    },
    saveReading() {
      if (this.reading === '') return;
      this.run(
        () => WorkshopAPI.reading(this.ticket.id, this.reading),
        this.t('READING_SAVED')
      );
      this.reading = '';
    },
    addPart() {
      if (!this.part.description.trim()) return;
      this.run(() => WorkshopAPI.addPart(this.ticket.id, this.part));
      this.part = {
        description: '',
        supplier: '',
        unit_cost: '',
        quantity: 1,
        expected_on: '',
      };
      this.adding = false;
    },
    setPart(part, status) {
      this.run(() =>
        WorkshopAPI.updatePart(this.ticket.id, part.id, { status })
      );
    },
    removePart(part) {
      this.run(() => WorkshopAPI.removePart(this.ticket.id, part.id));
    },
  },
};
</script>

<template>
  <section
    v-if="data && data.workshop"
    class="flex flex-col gap-3 p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
  >
    <div class="flex flex-wrap items-start justify-between gap-2">
      <div>
        <h3 class="m-0 text-base font-semibold">
          {{ equipment ? equipment.display_name : t('EQUIPMENT') }}
        </h3>
        <p
          v-if="equipment"
          class="m-0 text-sm text-slate-600 dark:text-slate-300"
        >
          {{ [equipment.brand, equipment.model].filter(Boolean).join(' ') }}
          <template v-for="f in equipment.fields">
            · {{ f.label }}: {{ f.value }}
          </template>
          <template v-if="equipment.meter_value !== null">
            · {{ equipment.meter_value.toLocaleString('es-MX') }} {{ unit }}
          </template>
        </p>
      </div>
      <div class="text-sm text-right">
        <p
          class="m-0"
          :class="data.promise_overdue ? 'text-red-600 font-semibold' : ''"
        >
          {{ t('PROMISED') }}: {{ when(data.promised_at, true) }}
        </p>
        <p v-if="data.warranty_of" class="m-0 text-amber-700">
          {{ t('WARRANTY_OF', { folio: data.warranty_of.folio }) }}
        </p>
        <p
          v-if="data.warranty && data.warranty.until_on"
          class="m-0 text-green-700"
        >
          {{ t('WARRANTY', { date: when(data.warranty.until_on) })
          }}<template v-if="data.warranty.until_usage">
            {{
              t('WARRANTY_USAGE', { usage: data.warranty.until_usage, unit })
            }}
          </template>
        </p>
      </div>
    </div>

    <!-- Recepción -->
    <details v-if="reception" class="text-sm">
      <summary class="font-semibold cursor-pointer">
        {{ t('RECEPTION') }} · {{ when(reception.created_at, true) }}
      </summary>
      <p v-if="reception.reported_fault" class="m-0 mt-1">
        <span class="text-slate-500">{{ t('FAULT') }}:</span>
        {{ reception.reported_fault }}
      </p>
      <ul class="pl-0 m-0 mt-1 list-none">
        <li v-for="item in sheet" :key="item.key">
          <span class="text-slate-500">{{ item.label }}:</span>
          {{ item.answer }}
        </li>
      </ul>
      <div v-if="reception.photos.length" class="flex flex-wrap gap-2 mt-2">
        <a
          v-for="src in reception.photos"
          :key="src"
          :href="src"
          target="_blank"
          rel="noopener noreferrer"
        >
          <img :src="src" class="object-cover w-20 h-20 rounded" />
        </a>
      </div>
      <div v-if="reception.signature" class="mt-2">
        <img :src="reception.signature" class="h-12" />
        <p class="m-0 text-xs text-slate-500">
          {{ t('SIGNED', { name: reception.signed_by || '—' }) }} ·
          {{ t('RECEIVED_BY', { name: reception.received_by || '—' }) }}
        </p>
      </div>
    </details>

    <!-- Lecturas -->
    <div v-if="unit" class="text-sm">
      <p class="m-0 font-semibold">{{ t('READINGS') }}</p>
      <p class="m-0 text-slate-600 dark:text-slate-300">
        <template v-for="(r, i) in data.readings.slice(0, 5)">
          <span :key="r.id">
            {{ i ? ' · ' : '' }}{{ r.value.toLocaleString('es-MX') }}
            {{ unit }} ({{ when(r.read_at) }}, {{ t(`SOURCES.${r.source}`) }})
          </span>
        </template>
      </p>
      <div class="flex gap-2 mt-1">
        <input
          v-model="reading"
          type="number"
          min="0"
          step="0.1"
          class="!mb-0 w-32"
          :placeholder="unit"
        />
        <woot-button
          size="small"
          variant="smooth"
          :is-loading="busy"
          @click="saveReading"
        >
          {{ t('ADD_READING') }}
        </woot-button>
      </div>
    </div>

    <!-- Refacciones pedidas -->
    <div class="text-sm">
      <div class="flex items-center justify-between">
        <p class="m-0 font-semibold">{{ t('PARTS') }}</p>
        <woot-button
          size="small"
          variant="link"
          icon="add"
          @click="adding = !adding"
        >
          {{ t('ADD_PART') }}
        </woot-button>
      </div>
      <p v-if="!data.parts.length && !adding" class="m-0 text-slate-500">
        {{ t('NO_PARTS') }}
      </p>
      <div
        v-for="p in data.parts"
        :key="p.id"
        class="flex flex-wrap items-center gap-2 py-1 border-t border-slate-100 dark:border-slate-700"
      >
        <span
          class="flex-1"
          :class="p.status === 'cancelled' ? 'line-through text-slate-400' : ''"
        >
          {{ `${p.quantity} × ${p.description}` }}
          <span class="text-slate-500">
            {{ p.supplier ? `· ${p.supplier}` : '' }}
            {{ p.unit_cost !== null ? `· ${money(p.unit_cost)}` : '' }}
            {{
              p.expected_on ? `· ${t('EXPECTED')} ${when(p.expected_on)}` : ''
            }}
          </span>
        </span>
        <span class="text-xs text-slate-500">{{
          t(`STATUS.${p.status}`)
        }}</span>
        <template v-if="p.status === 'ordered'">
          <woot-button
            size="tiny"
            :is-loading="busy"
            @click="setPart(p, 'arrived')"
          >
            {{ t('ARRIVED') }}
          </woot-button>
          <woot-button
            size="tiny"
            variant="clear"
            color-scheme="secondary"
            @click="setPart(p, 'cancelled')"
          >
            {{ t('CANCEL') }}
          </woot-button>
        </template>
        <woot-button
          v-else
          size="tiny"
          variant="clear"
          color-scheme="secondary"
          icon="delete"
          @click="removePart(p)"
        />
      </div>
      <div v-if="adding" class="grid grid-cols-2 gap-2 mt-2 sm:grid-cols-5">
        <input
          v-model="part.description"
          type="text"
          class="!mb-0 col-span-2"
          :placeholder="t('PART')"
        />
        <input
          v-model="part.supplier"
          type="text"
          class="!mb-0"
          :placeholder="t('SUPPLIER')"
        />
        <input
          v-model="part.unit_cost"
          type="number"
          min="0"
          step="0.01"
          class="!mb-0"
          :placeholder="t('COST')"
        />
        <input
          v-model="part.expected_on"
          type="date"
          class="!mb-0"
          :title="t('EXPECTED')"
        />
        <woot-button
          size="small"
          class="col-span-2 sm:col-span-1"
          @click="addPart"
        >
          {{ t('ADD_PART') }}
        </woot-button>
      </div>
    </div>

    <!-- Margen -->
    <p v-if="data.margin.charged" class="m-0 text-sm">
      <span class="font-semibold">{{ t('MARGIN') }}:</span>
      {{ money(data.margin.margin) }}
      <span v-if="data.margin.percent !== null"
        >({{ data.margin.percent }} %)</span
      >
      <span class="text-slate-500">
        · {{ t('CHARGED') }} {{ money(data.margin.charged) }} · {{ t('COSTS') }}
        {{ money(data.margin.cost) }}
      </span>
    </p>
  </section>
</template>
