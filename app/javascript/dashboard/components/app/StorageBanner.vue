<!--
  Aviso de almacenamiento (2026-12-11): solo al Administrador, cuando su empresa pasa del 80 % (gris) o llega al
  100 % (rojo: ya no se sube nada a mano en conversaciones ni evidencias; lo que manda el cliente sí entra). Llega con
  la cuenta (storage, Accounts::StorageUsage). «Ver» lleva a Ajustes › Tu empresa.
-->
<script>
import { mapGetters } from 'vuex';
import { useAccount } from 'dashboard/composables/useAccount';
import Banner from 'dashboard/components/ui/Banner.vue';

export default {
  components: { Banner },
  setup() {
    const { accountId } = useAccount();
    return { accountId };
  },
  computed: {
    ...mapGetters({ getAccount: 'accounts/getAccount' }),
    storage() {
      const account = this.getAccount(this.accountId);
      const storage = account && account.storage;
      return storage && storage.level !== 'ok' ? storage : null;
    },
    message() {
      const key = this.storage.level === 'full' ? 'FULL' : 'WARN';
      return this.$t(`GENERAL_SETTINGS.STORAGE.BANNER_${key}`, {
        percent: Math.round(this.storage.percent),
      });
    },
  },
  methods: {
    open() {
      this.$router.push({
        name: 'general_settings_index',
        params: { accountId: this.accountId },
      });
    },
  },
};
</script>

<template>
  <div v-if="storage">
    <Banner
      :color-scheme="storage.level === 'full' ? 'alert' : 'secondary'"
      :banner-message="message"
      :action-button-label="$t('GENERAL_SETTINGS.STORAGE.BANNER_OPEN')"
      has-action-button
      @click="open"
    />
  </div>
</template>
