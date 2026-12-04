<!--
  Catálogos › Condiciones generales: bloques de texto de condiciones («Garantía», «Entrega e instalación»…) que se
  eligen en la cotización (una por cotización). El título solo sirve para identificarla; se imprime el contenido,
  con sus variables llenas. Una que ya usa alguna cotización no se borra: se desactiva. La cambia quien edita el
  catálogo (Ventas en «Todo»).
-->
<script>
import { useAlert } from 'dashboard/composables';
import GeneralConditionsAPI from 'dashboard/api/generalConditions';
import VariableChips from '../quotes/VariableChips.vue';

const T = 'GENERAL_CONDITIONS';
const blank = () => ({ id: null, title: '', body: '', active: true });

export default {
  name: 'GeneralConditions',
  components: { VariableChips },
  props: {
    // Dentro de Catálogos › Condiciones de venta (SalesConditions): sin su título ni el botón del menú.
    embedded: { type: Boolean, default: false },
  },
  data() {
    return {
      conditions: [],
      variables: [],
      canEdit: false,
      loading: true,
      saving: false,
      form: null,
      original: '', // el formulario al abrirlo, para saber si hay cambios sin guardar
      fullscreen: false,
    };
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    apply(data) {
      this.conditions = data.general_conditions || [];
      this.variables = data.variables || [];
      this.canEdit = !!data.can_edit;
    },
    errorOf(e) {
      const error = e && e.response && e.response.data && e.response.data.error;
      return error || this.t('SAVE_ERROR');
    },
    async load() {
      try {
        const { data } = await GeneralConditionsAPI.list();
        this.apply(data);
      } catch {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    async run(request) {
      this.saving = true;
      try {
        const { data } = await request();
        this.apply(data);
        useAlert(this.t('SAVED'));
        return true;
      } catch (e) {
        useAlert(this.errorOf(e));
        return false;
      } finally {
        this.saving = false;
      }
    },
    edit(condition) {
      this.form = condition ? { ...condition } : blank();
      this.original = JSON.stringify(this.form);
    },
    // La ✕, Cancelar y Esc: si hay cambios sin guardar, pregunta antes de perderlos (el clic fuera no cierra).
    closeForm() {
      if (!this.form) return;
      if (
        JSON.stringify(this.form) !== this.original &&
        // eslint-disable-next-line no-alert
        !window.confirm(this.t('DISCARD_CONFIRM'))
      )
        return;
      this.form = null;
      this.fullscreen = false;
    },
    async save() {
      const { id, title, body, active } = this.form;
      const payload = { title, body, active };
      const ok = await this.run(() =>
        id
          ? GeneralConditionsAPI.change(id, payload)
          : GeneralConditionsAPI.add(payload)
      );
      if (ok) {
        this.form = null;
        this.fullscreen = false;
      }
    },
    toggleActive(condition) {
      return this.run(() =>
        GeneralConditionsAPI.change(condition.id, { active: !condition.active })
      );
    },
    remove(condition) {
      if (
        // eslint-disable-next-line no-alert
        !window.confirm(this.t('REMOVE_CONFIRM', { name: condition.title }))
      )
        return;
      this.run(() => GeneralConditionsAPI.remove(condition.id));
    },
    excerpt(body) {
      const text = (body || '').replace(/\s+/g, ' ').trim();
      return text.length > 140 ? `${text.slice(0, 140)}…` : text;
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col w-full h-full min-h-0 overflow-y-auto"
    :class="embedded ? 'px-6 pb-6' : 'p-4'"
  >
    <div class="flex items-start gap-2 mb-4">
      <woot-sidemenu-icon v-if="!embedded" />
      <div class="flex-1">
        <h1
          v-if="!embedded"
          class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100"
        >
          {{ t('TITLE') }}
        </h1>
        <p
          class="m-0 text-sm text-slate-600 dark:text-slate-400"
          :class="{ 'mt-1': !embedded }"
        >
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <woot-button v-if="canEdit" size="small" icon="add" @click="edit(null)">
        {{ t('NEW') }}
      </woot-button>
    </div>

    <p v-if="loading" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
    <template v-else>
      <p v-if="!conditions.length" class="text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <table v-else class="w-full text-sm">
        <thead>
          <tr class="text-xs text-left uppercase text-slate-500">
            <th class="py-2">{{ t('NAME') }}</th>
            <th>{{ t('CONTENT') }}</th>
            <th>{{ t('QUOTES') }}</th>
            <th />
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="condition in conditions"
            :key="condition.id"
            class="align-top border-t border-slate-100 dark:border-slate-800"
            :class="condition.active ? '' : 'opacity-50'"
          >
            <td class="py-2 pr-3 font-medium whitespace-nowrap">
              {{ condition.title }}
              <span
                v-if="!condition.active"
                class="ml-1 text-xs text-slate-500"
              >
                · {{ t('INACTIVE') }}
              </span>
            </td>
            <td class="py-2 pr-3 text-slate-600 dark:text-slate-300">
              {{ excerpt(condition.body) }}
            </td>
            <td class="py-2 tabular-nums">{{ condition.quotes }}</td>
            <td class="py-2 text-right whitespace-nowrap">
              <template v-if="canEdit">
                <woot-button
                  size="tiny"
                  variant="clear"
                  icon="edit"
                  :title="t('EDIT')"
                  @click="edit(condition)"
                />
                <woot-button
                  v-if="condition.quotes"
                  size="tiny"
                  variant="clear"
                  :disabled="saving"
                  @click="toggleActive(condition)"
                >
                  {{ condition.active ? t('DEACTIVATE') : t('ACTIVATE') }}
                </woot-button>
                <woot-button
                  v-else
                  size="tiny"
                  variant="clear"
                  color-scheme="alert"
                  icon="delete"
                  :title="t('REMOVE')"
                  :disabled="saving"
                  @click="remove(condition)"
                />
              </template>
            </td>
          </tr>
        </tbody>
      </table>
      <p class="mt-3 text-xs text-slate-500">{{ t('HINT') }}</p>
    </template>

    <!-- Grande por omisión y con botón de pantalla completa (textos largos). Siempre montada: así Esc no se
         registra una vez por cada apertura. -->
    <woot-modal
      :show="!!form"
      :on-close="closeForm"
      :close-on-backdrop-click="false"
      :full-width="fullscreen"
      :size="fullscreen ? '' : 'large'"
    >
      <div
        v-if="form"
        class="flex flex-col gap-3 p-6"
        :class="fullscreen ? 'w-full h-full' : ''"
      >
        <div class="flex items-center gap-2 pr-10">
          <h3 class="flex-1 m-0 text-lg font-semibold">
            {{ form.id ? t('EDIT') : t('NEW') }}
          </h3>
          <woot-button
            size="small"
            variant="clear"
            color-scheme="secondary"
            icon="arrow-expand"
            @click="fullscreen = !fullscreen"
          >
            {{ fullscreen ? t('EXIT_FULLSCREEN') : t('FULLSCREEN') }}
          </woot-button>
        </div>
        <label class="text-sm">
          {{ t('NAME') }}
          <input
            v-model="form.title"
            type="text"
            maxlength="100"
            :placeholder="t('NAME_PLACEHOLDER')"
          />
          <span class="text-xs text-slate-500">{{ t('NAME_HINT') }}</span>
        </label>
        <label class="flex flex-col flex-1 min-h-0 text-sm">
          {{ t('CONTENT') }}
          <textarea
            id="general-condition-body"
            v-model="form.body"
            maxlength="20000"
            class="!mb-1 resize-y"
            :class="fullscreen ? 'flex-1 min-h-[12rem]' : 'h-[60vh]'"
          />
          <span class="text-xs text-slate-500">
            {{ t('LENGTH', { n: form.body.length.toLocaleString() }) }}
          </span>
          <VariableChips
            :variables="variables"
            target="general-condition-body"
          />
        </label>
        <p v-if="form.id" class="m-0 text-xs text-slate-500">
          {{ t('EDIT_HINT') }}
        </p>
        <label class="flex items-center gap-2 text-sm">
          <input v-model="form.active" type="checkbox" />
          {{ t('ACTIVE') }}
        </label>
        <div class="flex justify-end gap-2">
          <woot-button variant="clear" @click="closeForm">
            {{ t('CANCEL') }}
          </woot-button>
          <woot-button
            :disabled="!form.title.trim() || !form.body.trim() || saving"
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
