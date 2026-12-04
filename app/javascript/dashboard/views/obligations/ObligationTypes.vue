<!--
  Catálogos › Tipos de obligación (Plan-Organizador-Sectores F2 · C-OBLIG): las obligaciones que el despacho atiende
  por sus clientes, con cada cuánto vencen y qué día. Las comunes de México se agregan con un clic y se pueden editar.
  Solo el Administrador las cambia.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ObligationsAPI from 'dashboard/api/obligations';
import { frequencyText } from './obligationHelpers';

const T = 'OBLIGATIONS';
const blank = () => ({
  id: null,
  name: '',
  frequency: 'monthly',
  due_day: 17,
  due_month: null,
  active: true,
});

export default {
  name: 'ObligationTypes',
  data() {
    return {
      types: [],
      presets: [],
      loading: true,
      saving: false,
      form: null,
      picked: [],
    };
  },
  computed: {
    ...mapGetters({ currentRole: 'getCurrentRole' }),
    isAdmin() {
      return this.currentRole === 'administrator';
    },
    missingPresets() {
      return this.presets.filter(p => !p.added);
    },
    frequencies() {
      return ['monthly', 'bimonthly', 'quarterly', 'annual'];
    },
    months() {
      return Array.from({ length: 12 }, (_, i) => i + 1);
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    frequencyText(type) {
      return frequencyText(this.$t.bind(this), type);
    },
    async load() {
      try {
        const { data } = await ObligationsAPI.types();
        this.apply(data);
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    apply(data) {
      this.types = data.types;
      this.presets = data.presets;
      this.picked = [];
    },
    async addPresets(keys) {
      this.saving = true;
      try {
        const { data } = await ObligationsAPI.addPresets(keys);
        this.apply(data);
        useAlert(this.t('SAVED'));
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
    edit(type) {
      this.form = type ? { ...type } : blank();
    },
    async save() {
      this.saving = true;
      const { id, name, frequency, due_day: dueDay, active } = this.form;
      const payload = {
        name,
        frequency,
        due_day: dueDay,
        due_month: frequency === 'monthly' ? null : this.form.due_month || 1,
        active,
      };
      try {
        if (id) await ObligationsAPI.updateType(id, payload);
        else await ObligationsAPI.createType(payload);
        this.form = null;
        await this.load();
        useAlert(this.t('SAVED'));
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
    async remove(type) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('TYPES.REMOVE_CONFIRM', { name: type.name })))
        return;
      try {
        await ObligationsAPI.removeType(type.id);
        await this.load();
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full min-h-0 p-4 overflow-y-auto">
    <div class="flex items-start gap-2 mb-4">
      <woot-sidemenu-icon />
      <div class="flex-1">
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TYPES.TITLE') }}
        </h1>
        <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-400">
          {{ t('TYPES.SUBTITLE') }}
        </p>
      </div>
      <woot-button v-if="isAdmin" size="small" icon="add" @click="edit(null)">
        {{ t('TYPES.NEW') }}
      </woot-button>
    </div>

    <p v-if="loading" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
    <template v-else>
      <!-- Las comunes de México -->
      <section
        v-if="isAdmin && missingPresets.length"
        class="p-3 mb-4 border rounded-lg border-slate-200 dark:border-slate-700"
        data-test="obligation-presets"
      >
        <h3 class="m-0 mb-1 text-sm font-semibold">
          {{ t('TYPES.PRESETS') }}
        </h3>
        <p class="m-0 mb-2 text-xs text-slate-500">
          {{ t('TYPES.PRESETS_HINT') }}
        </p>
        <label
          v-for="preset in missingPresets"
          :key="preset.key"
          class="flex items-center gap-2 py-0.5 text-sm"
        >
          <input v-model="picked" type="checkbox" :value="preset.key" />
          {{ preset.name }}
          <span class="text-xs text-slate-500">
            · {{ frequencyText(preset) }}
          </span>
        </label>
        <div class="flex gap-2 mt-2">
          <woot-button
            size="small"
            :disabled="!picked.length || saving"
            @click="addPresets(picked)"
          >
            {{ t('TYPES.ADD_PICKED') }}
          </woot-button>
          <woot-button
            size="small"
            variant="smooth"
            :disabled="saving"
            @click="addPresets(missingPresets.map(p => p.key))"
          >
            {{ t('TYPES.ADD_ALL') }}
          </woot-button>
        </div>
      </section>

      <p v-if="!types.length" class="text-sm text-slate-500">
        {{ t('TYPES.EMPTY') }}
      </p>
      <table v-else class="w-full text-sm">
        <thead>
          <tr class="text-xs text-left uppercase text-slate-500">
            <th class="py-2">{{ t('TYPES.NAME') }}</th>
            <th>{{ t('TYPES.WHEN') }}</th>
            <th>{{ t('TYPES.CLIENTS') }}</th>
            <th />
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="type in types"
            :key="type.id"
            class="border-t border-slate-100 dark:border-slate-800"
            :class="type.active ? '' : 'opacity-50'"
          >
            <td class="py-2 font-medium">{{ type.name }}</td>
            <td>{{ frequencyText(type) }}</td>
            <td class="tabular-nums">{{ type.clients }}</td>
            <td class="text-right">
              <template v-if="isAdmin">
                <woot-button
                  size="tiny"
                  variant="clear"
                  icon="edit"
                  @click="edit(type)"
                />
                <woot-button
                  size="tiny"
                  variant="clear"
                  color-scheme="alert"
                  icon="delete"
                  @click="remove(type)"
                />
              </template>
            </td>
          </tr>
        </tbody>
      </table>
    </template>

    <woot-modal v-if="form" show :on-close="() => (form = null)">
      <div class="flex flex-col gap-3 p-6">
        <h3 class="m-0 text-lg font-semibold">
          {{ form.id ? t('TYPES.EDIT') : t('TYPES.NEW') }}
        </h3>
        <label class="text-sm">
          {{ t('TYPES.NAME') }}
          <input v-model="form.name" type="text" maxlength="120" />
        </label>
        <label class="text-sm">
          {{ t('TYPES.FREQUENCY') }}
          <select v-model="form.frequency">
            <option v-for="f in frequencies" :key="f" :value="f">
              {{ t(`FREQUENCY.${f}`) }}
            </option>
          </select>
        </label>
        <div class="flex gap-3">
          <label class="flex-1 text-sm">
            {{ t('TYPES.DUE_DAY') }}
            <input
              v-model.number="form.due_day"
              type="number"
              min="1"
              max="31"
            />
          </label>
          <label v-if="form.frequency !== 'monthly'" class="flex-1 text-sm">
            {{
              form.frequency === 'annual'
                ? t('TYPES.DUE_MONTH')
                : t('TYPES.FIRST_MONTH')
            }}
            <select v-model.number="form.due_month">
              <option v-for="m in months" :key="m" :value="m">
                {{ $t(`OBLIGATIONS.MONTHS.${m}`) }}
              </option>
            </select>
          </label>
        </div>
        <label class="flex items-center gap-2 text-sm">
          <input v-model="form.active" type="checkbox" />
          {{ t('TYPES.ACTIVE') }}
        </label>
        <div class="flex justify-end gap-2">
          <woot-button variant="clear" @click="form = null">
            {{ t('CANCEL') }}
          </woot-button>
          <woot-button
            :disabled="!form.name || saving"
            :is-loading="saving"
            @click="save"
          >
            {{ t('SAVE') }}
          </woot-button>
        </div>
      </div>
    </woot-modal>
  </div>
</template>
