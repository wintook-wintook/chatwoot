<!--
  Ajustes › Tu empresa (Plan-Organizador-Sectores, Fase 0):
    · Sector: «¿A qué se dedica tu empresa?». Al elegir uno, arriba se ve lo que trae (lo que se suma) y se
      confirma; nunca se dice qué se oculta. De un sector a otro nada se apaga (lo de antes se queda); desde
      General se acomoda al sector. «¿No encuentras tu tipo de negocio?» queda para Kontrolya.
    · Capacidades: las incluidas para todos (sin interruptor) y, aparte, todas las demás en una sola lista para
      personalizar: palomeadas las prendidas, marcadas «De tu sector» las que trae el sector (base sin quitar).
      Prender suma (y prende lo que necesita); apagar solo oculta, no borra nada.
    · Cómo habla tu empresa: la misma pantalla de Agentes IA (también sigue allá como atajo).
    · Datos, Marca y Asistente (2026-12-01): lo que antes era «Configuración de cuenta» (account/Index.vue, una parte
      por pestaña): nombre, idioma, dominio, correo de soporte, resolver solas, ID y versión; logo y color; el
      nombre del asistente y los modelos de IA.
-->
<script>
import { useAlert } from 'dashboard/composables';
import BusinessProfileAPI from 'dashboard/api/businessProfile';
import CompanyVoice from 'dashboard/views/readyAgents/CompanyVoice.vue';
import OrganizationPicker from 'dashboard/views/organizations/OrganizationPicker.vue';
import AccountSettings from '../account/Index.vue';

const T = 'BUSINESS_PROFILE';
// Orden (2026-12-01, al juntar «Configuración de cuenta»): lo de la cuenta primero, el Asistente al final.
const SECTIONS = [
  'general', // 2026-12-03: «Datos» y «Marca» juntas (Cuenta + Logo y colores)
  // 2026-12-03: sin «A qué se dedica» (el sector ya no decide; vuelve como receta por giro).
  'modulos', // 2026-12-03: sin «Capacidades»; el cliente solo prende o apaga módulos (Kontrolya::Modules)
  'voz',
  'interno',
  'asistente',
];
// Las partes de «Configuración de cuenta» (account/Index.vue `section`).
const ACCOUNT_PARTS = { general: 'general', asistente: 'assistant' };
// Ligas viejas a pestañas que ya no existen.
const SECTION_ALIASES = { datos: 'general', marca: 'general' };

// Lo que trae un sector (sus base y opcionales; las generales van en todos), con lo que se suma marcado.
export const sectorBrings = (capabilities, sector) => {
  if (!sector || sector.all) return [];
  const roles = sector.capabilities || {};
  return capabilities
    .filter(
      cap =>
        cap.role !== 'general' &&
        !cap.locked &&
        ['base', 'optional'].includes(roles[cap.key])
    )
    .map(cap => ({ ...cap, sectorRole: roles[cap.key], isNew: !cap.on }));
};

export default {
  name: 'BusinessProfile',
  components: { CompanyVoice, OrganizationPicker, AccountSettings },
  data() {
    const asked = this.$route?.query?.section;
    const section = SECTION_ALIASES[asked] || asked;
    return {
      moduleCode: '', // Módulos: el código de activación de Kontrolya
      section: SECTIONS.includes(section) ? section : SECTIONS[0],
      loading: true,
      saving: false,
      profile: {
        sector: 'general',
        sectors: [],
        capabilities: [],
        internal_orgs: [],
      },
      internalPick: null, // «Uso interno»: la organización que se va a agregar
      pending: null, // sector por elegir (con lo que trae)
      picked: {}, // opcionales del sector por elegir: key => true | false
      request: '',
    };
  },
  computed: {
    accountPart() {
      return ACCOUNT_PARTS[this.section] || '';
    },
    sections() {
      return SECTIONS.map(key => ({ key, label: this.t(`TABS.${key}`) }));
    },
    current() {
      return this.profile.sectors.find(s => s.key === this.profile.sector);
    },
    pendingSector() {
      return this.profile.sectors.find(s => s.key === this.pending);
    },
    brings() {
      return sectorBrings(this.profile.capabilities, this.pendingSector);
    },
    // De un sector a otro lo de antes se queda; desde General se acomoda.
    keeps() {
      return !!this.current && !this.current.all;
    },
    general() {
      return this.profile.capabilities.filter(c => c.role === 'general');
    },
    // Todas las que se prenden y apagan, en una lista: primero las de tu sector.
    custom() {
      const list = this.profile.capabilities.filter(c => c.role !== 'general');
      return [
        ...list.filter(c => this.fromSector(c)),
        ...list.filter(c => !this.fromSector(c)),
      ];
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    setSection(key) {
      // Un sector «Por confirmar» no se queda pendiente a escondidas.
      if (this.pending && key !== 'sector') {
        this.pending = null;
        useAlert(this.t('SECTOR.NOT_SAVED'));
      }
      this.section = key;
      const { section: _old, tab: _tab, ...rest } = this.$route.query || {};
      this.$router
        .replace({ query: { ...rest, section: key } })
        .catch(() => {});
    },
    async load() {
      try {
        const { data } = await BusinessProfileAPI.show();
        this.apply(data);
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    apply(data) {
      this.profile = data;
      this.request = data.sector_request || '';
    },
    async save(payload, message) {
      this.saving = true;
      try {
        const { data } = await BusinessProfileAPI.save(payload);
        this.apply(data);
        // El menú se acomoda con las capacidades nuevas.
        // Sin parpadeo: recarga silenciosa (accounts/get esconde toda la app mientras carga).
        this.$store.dispatch('accounts/refresh');
        useAlert(message || this.t('SAVED'));
        return true;
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
        return false;
      } finally {
        this.saving = false;
      }
    },
    choose(sector) {
      if (!sector.selectable || sector.key === this.profile.sector) return;
      this.pending = sector.key;
      this.picked = Object.fromEntries(
        this.brings
          .filter(c => c.sectorRole === 'optional')
          .map(c => [c.key, true])
      );
      this.$nextTick(() => {
        const box = this.$refs.sectorConfirm;
        if (box && box.scrollIntoView)
          box.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
      });
    },
    // Opcional desmarcada → apagada; marcada que la empresa había apagado → vuelve a lo del sector.
    async confirmSector() {
      const payload = { sector: this.pending };
      const changes = {};
      this.brings
        .filter(c => c.sectorRole === 'optional')
        .forEach(c => {
          if (!this.picked[c.key]) changes[c.key] = false;
          else if (c.source === 'company' && !c.on) changes[c.key] = null;
        });
      if (Object.keys(changes).length) payload.capabilities = changes;
      const ok = await this.save(payload, this.t('SECTOR.SAVED'));
      if (ok) this.pending = null;
    },
    // La trae su sector (en General no se marca: ahí todo viene prendido).
    fromSector(cap) {
      return (
        !!this.current &&
        !this.current.all &&
        ['base', 'optional'].includes(cap.role)
      );
    },
    fixed(cap) {
      return (
        cap.role === 'base' ||
        cap.role === 'general' ||
        cap.locked ||
        (cap.module && !cap.module_open)
      );
    },
    moduleName(key) {
      const mod = (this.profile.modules || []).find(m => m.key === key);
      return mod ? mod.name : key;
    },
    // Módulos: la prueba la activa el administrador una vez; se apaga sola al vencer.
    async startTrial(mod) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('MODULES.TRIAL_CONFIRM', mod))) return;
      this.saving = true;
      try {
        const { data } = await BusinessProfileAPI.startTrial(mod.key);
        this.profile = data;
        useAlert(this.t('MODULES.TRIAL_STARTED', { name: mod.name }));
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('MODULES.ERROR'));
      } finally {
        this.saving = false;
      }
    },
    moduleState(mod) {
      if (['active', 'trial'].includes(mod.state) && !mod.enabled)
        return this.t('MODULES.STATES.disabled');
      const key =
        mod.state === 'active' && mod.until ? 'active_until' : mod.state;
      return this.t(`MODULES.STATES.${key}`, { until: mod.until || '' });
    },
    licensed(mod) {
      return ['active', 'trial'].includes(mod.state);
    },
    async moduleCall(request, message) {
      this.saving = true;
      try {
        const { data } = await request();
        this.profile = data;
        // El menú se acomoda con el módulo prendido o apagado, sin recargar la página.
        this.$store.dispatch('accounts/refresh');
        useAlert(typeof message === 'function' ? message(data) : message);
        return true;
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('MODULES.ERROR'));
        return false;
      } finally {
        this.saving = false;
      }
    },
    toggleModule(mod) {
      const enabled = !mod.enabled;
      this.moduleCall(
        () => BusinessProfileAPI.toggleModule(mod.key, enabled),
        // Prender el Taller también lo activa (2026-12-17).
        enabled && mod.key === 'workshop'
          ? data =>
              this.t(
                this.workshopNeedsTypes(data)
                  ? 'MODULES.WORKSHOP_ON_NO_TYPES'
                  : 'MODULES.WORKSHOP_ON'
              )
          : this.t(enabled ? 'MODULES.TURNED_ON' : 'MODULES.TURNED_OFF', mod)
      );
    },
    // El taller ya está activo pero nadie ha definido qué equipos recibe.
    workshopNeedsTypes(profile) {
      const { active, equipment_types: types } = profile.workshop || {};
      return !!active && !types;
    },
    async redeem() {
      const code = this.moduleCode.trim();
      if (!code) return;
      const ok = await this.moduleCall(
        () => BusinessProfileAPI.redeemCode(code),
        this.t('MODULES.CODE_OK')
      );
      if (ok) this.moduleCode = '';
    },
    toggle(cap) {
      if (this.fixed(cap)) return;
      this.save({ capabilities: { [cap.key]: !cap.on } });
    },
    reset(cap) {
      this.save({ capabilities: { [cap.key]: null } });
    },
    // «Uso interno»: las organizaciones que son tu empresa (se guarda en cada una: organizations.internal_use).
    saveInternal(ids) {
      this.save({ internal_org_ids: ids.length ? ids : [''] });
    },
    addInternal(org) {
      this.internalPick = null;
      if (!org) return;
      const ids = (this.profile.internal_orgs || []).map(o => o.id);
      if (!ids.includes(org.id)) this.saveInternal([...ids, org.id]);
    },
    removeInternal(org) {
      this.saveInternal(
        (this.profile.internal_orgs || [])
          .filter(o => o.id !== org.id)
          .map(o => o.id)
      );
    },
    sendRequest() {
      this.save(
        { sector_request: this.request },
        this.t('SECTOR.REQUEST_SAVED')
      );
    },
    capName(key) {
      const cap = this.profile.capabilities.find(c => c.key === key);
      return cap ? cap.name : key;
    },
    hint(cap) {
      if (cap.locked) return this.t('CAPS.LOCKED');
      if (cap.module && !cap.module_open)
        return this.t('CAPS.MODULE_OFF', { name: this.moduleName(cap.module) });
      if (cap.role === 'general') return '';
      if (cap.role === 'base') return this.t('CAPS.BASE');
      if (cap.source === 'company') return this.t('CAPS.COMPANY');
      return '';
    },
  },
};
</script>

<template>
  <!-- A todo lo ancho, alineado a la izquierda como Mi resumen (antes centrado con max-w-5xl). -->
  <div class="flex-1 px-6 pt-5 pb-6 overflow-auto">
    <div class="flex flex-col w-full gap-5">
      <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
        {{ t('INTRO') }}
      </p>
      <!-- Cuenta nueva (sector «Por elegir»): solo lo incluido para todos hasta que elija a qué se dedica -->
      <div
        v-if="profile.sector_pending && section !== 'sector'"
        class="flex flex-wrap items-center gap-3 p-3 border rounded-lg border-woot-300 bg-woot-25 dark:bg-woot-900/20"
        data-test="sector-pending"
      >
        <p class="flex-1 m-0 text-sm text-slate-700 dark:text-slate-200">
          {{ t('SECTOR.PENDING') }}
        </p>
        <woot-button size="small" @click="setSection('sector')">
          {{ t('SECTOR.PENDING_BUTTON') }}
        </woot-button>
      </div>
      <nav class="flex gap-1 border-b border-slate-100 dark:border-slate-700">
        <button
          v-for="item in sections"
          :key="item.key"
          type="button"
          class="px-3 py-2 -mb-px text-sm bg-transparent rounded-none !border-x-0 !border-t-0 border-b-2"
          :class="
            section === item.key
              ? 'border-woot-500 text-woot-600 font-medium'
              : 'border-transparent text-slate-500 hover:text-slate-700 dark:hover:text-slate-200'
          "
          :data-test="`business-tab-${item.key}`"
          @click="setSection(item.key)"
        >
          {{ item.label }}
        </button>
      </nav>

      <AccountSettings
        v-if="accountPart"
        :key="accountPart"
        :section="accountPart"
      />
      <CompanyVoice v-else-if="section === 'voz'" embedded />
      <p v-else-if="loading" class="m-0 text-sm text-slate-500">
        {{ t('LOADING') }}
      </p>

      <!-- Sector -->
      <section v-else-if="section === 'sector'" class="flex flex-col gap-4">
        <div>
          <h3
            class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('SECTOR.TITLE') }}
          </h3>
          <p class="m-0 mt-1 text-sm text-slate-500 dark:text-slate-400">
            {{ t('SECTOR.HINT') }}
          </p>
        </div>
        <!-- Lo que trae el sector elegido (arriba, a la vista): solo lo que suma -->
        <div
          v-if="pendingSector"
          ref="sectorConfirm"
          class="flex flex-col gap-3 p-4 border rounded-lg border-woot-300 bg-woot-25 dark:bg-woot-900/20"
          data-test="sector-confirm"
        >
          <p class="m-0 text-sm font-medium text-slate-800 dark:text-slate-100">
            {{
              pendingSector.all
                ? t('SECTOR.BRINGS_ALL')
                : brings.length
                ? t('SECTOR.BRINGS', { name: pendingSector.name })
                : t('SECTOR.BRINGS_NONE', { name: pendingSector.name })
            }}
          </p>
          <ul
            v-if="brings.length"
            class="flex flex-col gap-1.5 m-0 p-0 list-none"
          >
            <li
              v-for="cap in brings"
              :key="cap.key"
              class="flex items-start gap-2 text-sm text-slate-700 dark:text-slate-200"
            >
              <input
                type="checkbox"
                class="mt-1"
                :checked="cap.sectorRole === 'base' || picked[cap.key]"
                :disabled="cap.sectorRole === 'base' || saving"
                @change="$set(picked, cap.key, $event.target.checked)"
              />
              <span class="flex flex-col">
                <span>
                  {{ cap.name }}
                  <span
                    v-if="cap.beta"
                    class="ml-1 px-1.5 py-0.5 text-xs font-medium rounded bg-amber-50 text-amber-700 dark:bg-amber-800/40 dark:text-amber-200"
                    :title="t('CAPS.BETA_HINT')"
                  >
                    {{ t('CAPS.BETA') }}
                  </span>
                  <span
                    v-if="cap.isNew"
                    class="ml-1 px-1.5 py-0.5 text-xs rounded bg-green-50 text-green-700 dark:bg-green-800/40 dark:text-green-200"
                  >
                    {{ t('SECTOR.NEW') }}
                  </span>
                </span>
                <span
                  v-if="cap.sectorRole === 'base'"
                  class="text-xs text-slate-500 dark:text-slate-400"
                >
                  {{ t('SECTOR.BASE') }}
                </span>
              </span>
            </li>
          </ul>
          <p
            v-if="keeps"
            class="m-0 text-xs text-slate-500 dark:text-slate-400"
          >
            {{ t('SECTOR.KEEPS') }}
          </p>
          <div class="flex gap-2">
            <woot-button
              size="small"
              :is-loading="saving"
              data-test="sector-confirm-save"
              @click="confirmSector"
            >
              {{ t('SECTOR.CHOOSE') }}
            </woot-button>
            <woot-button
              size="small"
              variant="clear"
              color-scheme="secondary"
              @click="pending = null"
            >
              {{ t('CANCEL') }}
            </woot-button>
          </div>
        </div>

        <div class="grid gap-3 sm:grid-cols-2">
          <button
            v-for="sector in profile.sectors"
            :key="sector.key"
            type="button"
            class="flex flex-col gap-1 p-4 text-left border rounded-lg bg-white dark:bg-slate-800"
            :class="[
              sector.key === profile.sector
                ? 'border-woot-500 ring-1 ring-woot-500'
                : sector.key === pending
                ? 'border-woot-400 border-dashed ring-1 ring-woot-300'
                : 'border-slate-200 dark:border-slate-700 hover:border-woot-300',
              sector.selectable ? '' : 'opacity-60 cursor-not-allowed',
            ]"
            :disabled="saving || !sector.selectable"
            :data-test="`sector-${sector.key}`"
            @click="choose(sector)"
          >
            <span class="flex items-center gap-2">
              <span
                class="text-sm font-semibold text-slate-800 dark:text-slate-100"
              >
                {{ sector.name }}
              </span>
              <span
                v-if="sector.key === profile.sector"
                class="px-1.5 py-0.5 text-xs rounded bg-woot-50 text-woot-700 dark:bg-woot-800/40 dark:text-woot-200"
              >
                {{ t('SECTOR.CURRENT') }}
              </span>
              <span
                v-else-if="sector.key === pending"
                class="px-1.5 py-0.5 text-xs rounded bg-amber-50 text-amber-700 dark:bg-amber-800/40 dark:text-amber-200"
              >
                {{ t('SECTOR.PENDING') }}
              </span>
            </span>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ sector.about }}
            </span>
            <span
              v-if="sector.giros.length"
              class="text-xs text-slate-600 dark:text-slate-300"
            >
              {{ t('SECTOR.GIROS', { list: sector.giros.join(' · ') }) }}
            </span>
          </button>
        </div>

        <div
          class="flex flex-col gap-2 p-4 border rounded-lg border-slate-200 dark:border-slate-700"
        >
          <label class="text-sm font-medium text-slate-700 dark:text-slate-200">
            {{ t('SECTOR.REQUEST') }}
          </label>
          <textarea
            v-model="request"
            rows="2"
            maxlength="500"
            class="!mb-0 text-sm"
            :placeholder="t('SECTOR.REQUEST_PLACEHOLDER')"
          />
          <div>
            <woot-button
              size="small"
              variant="smooth"
              :disabled="saving"
              @click="sendRequest"
            >
              {{ t('SECTOR.REQUEST_SEND') }}
            </woot-button>
          </div>
        </div>
      </section>

      <!-- Uso interno: qué organizaciones son tu empresa -->
      <section
        v-else-if="section === 'interno'"
        class="flex flex-col gap-4"
        data-test="internal-use"
      >
        <div>
          <h3
            class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('INTERNAL.TITLE') }}
          </h3>
          <p class="m-0 mt-1 text-sm text-slate-500 dark:text-slate-400">
            {{ t('INTERNAL.HINT') }}
          </p>
        </div>
        <div class="max-w-md">
          <OrganizationPicker :value="internalPick" @input="addInternal" />
        </div>
        <p
          v-if="!(profile.internal_orgs || []).length"
          class="m-0 text-sm text-slate-500"
        >
          {{ t('INTERNAL.EMPTY') }}
        </p>
        <ul v-else class="flex flex-col gap-1.5 p-0 m-0 list-none max-w-md">
          <li
            v-for="org in profile.internal_orgs"
            :key="org.id"
            class="flex items-center justify-between gap-2 px-3 py-2 text-sm rounded-lg bg-slate-50 dark:bg-slate-800"
          >
            <span>{{ org.name }}</span>
            <woot-button
              size="tiny"
              variant="clear"
              color-scheme="alert"
              icon="dismiss"
              :disabled="saving"
              @click="removeInternal(org)"
            />
          </li>
        </ul>
      </section>

      <!-- Módulos: lo que se contrata aparte del plan base (Kontrolya::Modules) -->
      <section
        v-else-if="section === 'modulos'"
        class="flex flex-col gap-3"
        data-test="modules"
      >
        <p class="m-0 text-sm text-slate-500 dark:text-slate-400">
          {{
            profile.module_licensing
              ? t('MODULES.HINT')
              : t('MODULES.HINT_FREE')
          }}
        </p>
        <!-- El código de activación que da Kontrolya -->
        <form
          v-if="profile.module_licensing"
          class="flex flex-wrap items-center gap-2"
          @submit.prevent="redeem"
        >
          <span class="text-sm text-slate-700 dark:text-slate-200">
            {{ t('MODULES.CODE_LABEL') }}
          </span>
          <input
            v-model="moduleCode"
            type="text"
            class="!mb-0 !w-64 uppercase"
            :placeholder="t('MODULES.CODE_PLACEHOLDER')"
          />
          <woot-button
            size="small"
            :is-loading="saving"
            :is-disabled="!moduleCode.trim()"
          >
            {{ t('MODULES.CODE_BUTTON') }}
          </woot-button>
        </form>
        <div
          v-for="mod in profile.modules || []"
          :key="mod.key"
          class="flex flex-col gap-2 p-4 border rounded-lg border-slate-200 dark:border-slate-700"
          :data-test="`module-${mod.key}`"
        >
          <div class="flex flex-wrap items-center justify-between gap-2">
            <span
              class="text-base font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ mod.name }}
              <span
                v-if="profile.module_licensing"
                class="ml-2 px-2 py-0.5 text-xs font-medium rounded-full"
                :class="{
                  'bg-green-50 text-green-700 dark:bg-green-900/30 dark:text-green-300':
                    mod.state === 'active' && mod.enabled,
                  'bg-amber-50 text-amber-700 dark:bg-amber-900/30 dark:text-amber-300':
                    mod.state === 'trial' && mod.enabled,
                  'bg-slate-100 text-slate-600 dark:bg-slate-800 dark:text-slate-300':
                    !licensed(mod) || !mod.enabled,
                }"
              >
                {{ moduleState(mod) }}
              </span>
            </span>
            <woot-button
              v-if="mod.can_trial"
              size="small"
              :is-loading="saving"
              @click="startTrial(mod)"
            >
              {{ t('MODULES.TRY', { days: mod.trial_days }) }}
            </woot-button>
            <!-- Con licencia: el Administrador lo prende o lo apaga -->
            <label
              v-else-if="licensed(mod)"
              class="flex items-center gap-2 !mb-0 text-sm text-slate-700 dark:text-slate-200"
              :data-test="`module-toggle-${mod.key}`"
            >
              <input
                type="checkbox"
                class="!m-0"
                :checked="mod.enabled"
                :disabled="saving"
                @change="toggleModule(mod)"
              />
              {{ mod.enabled ? t('MODULES.ON') : t('MODULES.OFF') }}
            </label>
          </div>
          <span class="text-sm text-slate-600 dark:text-slate-300">
            {{ mod.about }}
          </span>
          <span class="text-xs text-slate-500 dark:text-slate-400">
            {{ t('MODULES.FOR', { who: mod.for }) }} ·
            {{
              t('MODULES.INCLUDES', {
                list: mod.capabilities.map(capName).join(', '),
              })
            }}
          </span>
          <span
            v-if="
              mod.key === 'workshop' &&
              mod.enabled &&
              licensed(mod) &&
              workshopNeedsTypes(profile)
            "
            class="text-xs text-amber-700"
            data-test="workshop-needs-types"
          >
            {{ t('MODULES.WORKSHOP_NEEDS_TYPES') }}
            <router-link
              class="font-medium text-woot-600"
              :to="{ name: 'workshop_equipment_types' }"
            >
              {{ `${t('MODULES.WORKSHOP_ADD_TYPES')} →` }}
            </router-link>
          </span>
          <span v-if="mod.expiring" class="text-xs text-amber-700">
            {{ t('MODULES.EXPIRING', { until: mod.until }) }}
          </span>
          <span
            v-if="
              mod.state === 'expired' || (!mod.can_trial && mod.state === 'off')
            "
            class="text-xs text-amber-700"
          >
            {{ t('MODULES.ASK') }}
          </span>
        </div>
      </section>
    </div>
  </div>
</template>
