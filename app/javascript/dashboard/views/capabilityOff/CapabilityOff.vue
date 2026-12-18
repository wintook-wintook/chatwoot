<!--
  Plan-Organizador-Sectores §8 — «Esta parte está apagada»: se llega por una liga (WhatsApp, Dali, favoritos) a la
  pantalla de algo apagado. 2026-12-03: el cliente solo maneja módulos. Si es de un módulo apagado, el
  administrador va a Ajustes › Tu empresa › Módulos a prenderlo; si el módulo está prendido, la apagó Kontrolya
  (súper administrador) y se le pide a Kontrolya. Los demás ven a quién pedírselo.
  2026-12-15 (módulo «Agentes de IA»): cuando la capacidad ES el módulo (mismo nombre), el título es «El módulo «…» no
  está activo»; quien no es Administrador también ve qué módulo falta (account.capability_modules) y que lo consulte.
-->
<script>
import { mapGetters } from 'vuex';
import BusinessProfileAPI from 'dashboard/api/businessProfile';

const T = 'BUSINESS_PROFILE.OFF';

export default {
  name: 'CapabilityOff',
  data() {
    return { name: '', moduleName: '', moduleOpen: false };
  },
  computed: {
    ...mapGetters({
      currentRole: 'getCurrentRole',
      getAccount: 'accounts/getAccount',
    }),
    isAdmin() {
      return this.currentRole === 'administrator';
    },
    // El módulo de la capacidad apagada (lo sabe cualquiera: viene en la cuenta).
    accountModule() {
      const account = this.getAccount(this.accountId) || {};
      const names = account.capability_modules || {};
      return names[this.$route.query.capability] || '';
    },
    // La capacidad es el módulo entero (p. ej. Agentes de IA): se habla del módulo, no de «una parte».
    wholeModule() {
      if (!this.accountModule) return false;
      if (!this.isAdmin) return true;
      return this.name === this.moduleName && !this.moduleOpen;
    },
    title() {
      return this.wholeModule
        ? this.t('MODULE_TITLE', { module: this.accountModule })
        : this.t('TITLE');
    },
    // De un módulo apagado: se prende el módulo; de un módulo prendido: la apagó Kontrolya.
    message() {
      if (this.wholeModule)
        return this.t(this.isAdmin ? 'MODULE_OFF' : 'MODULE_ASK');
      if (!this.name) return this.t('GENERIC');
      if (this.moduleName && !this.moduleOpen)
        return this.t('NAMED', { name: this.name, module: this.moduleName });
      return this.t('NAMED_KONTROLYA', { name: this.name });
    },
    accountId() {
      return Number(this.$route.params.accountId);
    },
  },
  async mounted() {
    if (!this.isAdmin) return;
    try {
      const { data } = await BusinessProfileAPI.show();
      const cap = (data.capabilities || []).find(
        c => c.key === this.$route.query.capability
      );
      this.name = cap ? cap.name : '';
      const mod = cap && (data.modules || []).find(m => m.key === cap.module);
      this.moduleName = mod ? mod.name : '';
      this.moduleOpen = !!(cap && cap.module_open);
    } catch (e) {
      this.name = '';
    }
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    turnOn() {
      this.$router.push({
        name: 'business_profile',
        params: { accountId: this.accountId },
        query: { section: 'modulos' },
      });
    },
  },
};
</script>

<template>
  <div class="flex items-center justify-center w-full h-full p-6">
    <div
      class="flex flex-col items-center max-w-md gap-3 p-8 text-center bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
      data-test="capability-off"
    >
      <fluent-icon icon="lock-closed" size="28" class="text-slate-400" />
      <h1 class="m-0 text-lg font-semibold text-slate-800 dark:text-slate-100">
        {{ title }}
      </h1>
      <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
        {{ message }}
      </p>
      <woot-button
        v-if="isAdmin && moduleName && !moduleOpen"
        size="small"
        @click="turnOn"
      >
        {{ t('TURN_ON') }}
      </woot-button>
      <p v-else-if="!wholeModule" class="m-0 text-xs text-slate-500">
        {{ t('ASK_ADMIN') }}
      </p>
    </div>
  </div>
</template>
