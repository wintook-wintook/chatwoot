<!--
  Catálogos › Rutas y flotilla › Rutas (Venta en ruta y reparto): cada ruta con su vendedor, los días que se recorre y sus clientes en
  orden (se agregan con el buscador y se ordenan con las flechas).
-->
<script>
import { useAlert } from 'dashboard/composables';
import RouteSalesAPI from 'dashboard/api/routeSales';
import ContactPicker from 'dashboard/views/gestorTickets/ContactPicker.vue';
import { WEEKDAYS } from './helpers';

const T = 'ROUTE_SALES.ROUTES';

export default {
  name: 'SalesRoutes',
  components: { ContactPicker },
  props: {
    // Dentro de «Rutas y flotilla»: sin marco ni título propios
    embedded: { type: Boolean, default: false },
  },
  data() {
    return {
      routes: [],
      sellers: [],
      editing: null,
      weekdays: WEEKDAYS,
    };
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      const { data } = await RouteSalesAPI.routes();
      this.routes = data.routes;
      this.sellers = data.sellers;
    },
    start(route) {
      this.editing = route
        ? {
            ...route,
            weekdays: [...route.weekdays],
            stops: route.stops.map(s => ({ ...s })),
          }
        : { name: '', user_id: '', weekdays: [], stops: [], active: true };
    },
    toggleDay(day) {
      const list = this.editing.weekdays;
      this.editing.weekdays = list.includes(day)
        ? list.filter(d => d !== day)
        : [...list, day];
    },
    // Como «Uso interno»: se busca, se elige y entra al final de la lista (el orden se ajusta con las flechas).
    addStop(contact) {
      if (!contact) return;
      if (this.editing.stops.some(s => s.contact_id === contact.id)) {
        useAlert(this.t('ALREADY_IN', { name: contact.name }));
        return;
      }
      this.editing.stops.push({ contact_id: contact.id, name: contact.name });
    },
    move(index, delta) {
      const stops = [...this.editing.stops];
      const [item] = stops.splice(index, 1);
      stops.splice(index + delta, 0, item);
      this.editing.stops = stops;
    },
    async save() {
      const e = this.editing;
      try {
        await RouteSalesAPI.saveRoute({
          id: e.id,
          name: e.name,
          user_id: e.user_id || null,
          weekdays: e.weekdays,
          active: e.active,
          contact_ids: e.stops.map(s => s.contact_id),
        });
        this.editing = null;
        this.load();
      } catch (err) {
        useAlert(err.response?.data?.error || this.t('ERROR'));
      }
    },
    async setSeller(route, userId) {
      try {
        await RouteSalesAPI.saveRoute({
          id: route.id,
          user_id: userId || null,
        });
        useAlert(this.t(userId ? 'SELLER_SAVED' : 'SELLER_REMOVED'));
        this.load();
      } catch (err) {
        useAlert(err.response?.data?.error || this.t('ERROR'));
      }
    },
    async remove(route) {
      await RouteSalesAPI.deleteRoute(route.id);
      this.load();
    },
    dayLabel(day) {
      return this.t(`DAYS.${day}`);
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col w-full"
    :class="embedded ? '' : 'h-full p-6 overflow-y-auto'"
  >
    <div
      class="flex flex-col w-full gap-4"
      :class="embedded ? '' : 'max-w-5xl mx-auto'"
    >
      <header class="flex items-end justify-between gap-3">
        <div v-if="!embedded">
          <h1
            class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25"
          >
            {{ t('TITLE') }}
          </h1>
          <p class="m-0 mt-1 text-sm text-slate-500">{{ t('SUBTITLE') }}</p>
        </div>
        <woot-button
          v-if="!editing"
          size="small"
          icon="add"
          class="ml-auto"
          @click="start()"
        >
          {{ t('NEW') }}
        </woot-button>
      </header>

      <form
        v-if="editing"
        class="flex flex-col gap-3 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100"
        @submit.prevent="save"
      >
        <div class="grid gap-2 sm:grid-cols-2">
          <label class="text-sm">
            {{ t('NAME_LABEL') }}
            <input
              v-model="editing.name"
              type="text"
              class="!mb-0"
              :placeholder="t('NAME')"
            />
          </label>
          <label class="text-sm">
            {{ t('SELLER_LABEL') }}
            <select v-model="editing.user_id" class="!mb-0">
              <option :value="null">{{ t('PICK_SELLER') }}</option>
              <option v-for="s in sellers" :key="s.id" :value="s.id">
                {{ s.name }}
              </option>
            </select>
          </label>
        </div>
        <div class="flex flex-wrap gap-1">
          <button
            v-for="day in weekdays"
            :key="day"
            type="button"
            class="px-2 py-1 text-xs border rounded-full"
            :class="
              editing.weekdays.includes(day)
                ? 'bg-woot-500 text-white border-woot-500'
                : 'border-slate-200 text-slate-600'
            "
            @click="toggleDay(day)"
          >
            {{ dayLabel(day) }}
          </button>
        </div>
        <!-- Clientes de la ruta: igual que «Uso interno» (buscar, elegir y queda en la lista) -->
        <div class="flex flex-col gap-2">
          <div>
            <h4 class="m-0 text-sm font-semibold">{{ t('STOPS_TITLE') }}</h4>
            <p class="m-0 text-xs text-slate-500">{{ t('STOPS_HINT') }}</p>
          </div>
          <div class="max-w-md">
            <ContactPicker :value="null" @input="addStop" />
          </div>
          <p v-if="!editing.stops.length" class="m-0 text-sm text-slate-500">
            {{ t('STOPS_EMPTY') }}
          </p>
          <ol v-else class="flex flex-col gap-1.5 p-0 m-0 list-none max-w-md">
            <li
              v-for="(s, i) in editing.stops"
              :key="s.contact_id"
              class="flex items-center gap-2 px-3 py-2 text-sm rounded-lg bg-slate-50 dark:bg-slate-800"
            >
              <span class="w-6 text-xs text-slate-500 tabular-nums">
                {{ i + 1 }}
              </span>
              <span class="flex-1 truncate">{{ s.name }}</span>
              <woot-button
                type="button"
                size="tiny"
                variant="clear"
                color-scheme="secondary"
                icon="chevron-up"
                :disabled="i === 0"
                :title="t('MOVE_UP')"
                @click="move(i, -1)"
              />
              <woot-button
                type="button"
                size="tiny"
                variant="clear"
                color-scheme="secondary"
                icon="chevron-down"
                :disabled="i === editing.stops.length - 1"
                :title="t('MOVE_DOWN')"
                @click="move(i, 1)"
              />
              <woot-button
                type="button"
                size="tiny"
                variant="clear"
                color-scheme="alert"
                icon="dismiss"
                :title="t('REMOVE_STOP')"
                @click="editing.stops.splice(i, 1)"
              />
            </li>
          </ol>
        </div>
        <div class="flex justify-end gap-2">
          <woot-button
            type="button"
            size="small"
            variant="clear"
            color-scheme="secondary"
            @click="editing = null"
          >
            {{ t('CANCEL') }}
          </woot-button>
          <woot-button type="submit" size="small">{{ t('SAVE') }}</woot-button>
        </div>
      </form>

      <div
        v-for="route in routes"
        :key="route.id"
        class="flex flex-wrap items-center gap-3 px-4 py-3 text-sm bg-white rounded-lg dark:bg-slate-800"
      >
        <span class="font-semibold">{{ route.name }}</span>
        <!-- El vendedor se cambia aquí mismo; sin vendedor la ruta no sale en «Ruta de hoy» -->
        <select
          class="!mb-0 !w-48 !h-8 !py-0 text-sm"
          :class="{ '!border-amber-400 text-amber-700': !route.user_id }"
          :value="route.user_id || ''"
          :title="t('SELLER_LABEL')"
          @change="setSeller(route, $event.target.value)"
        >
          <option value="">{{ t('NO_SELLER') }}</option>
          <option v-for="s in sellers" :key="s.id" :value="s.id">
            {{ s.name }}
          </option>
        </select>
        <span class="flex-1 text-xs text-slate-500">
          {{ route.weekdays.map(dayLabel).join(', ') }} ·
          {{ t('CLIENTS', { n: route.stops.length }) }}
        </span>
        <woot-button
          size="tiny"
          variant="smooth"
          icon="edit"
          @click="start(route)"
        />
        <woot-button
          size="tiny"
          variant="clear"
          color-scheme="alert"
          icon="delete"
          @click="remove(route)"
        />
      </div>
      <p v-if="!routes.length && !editing" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
    </div>
  </div>
</template>
