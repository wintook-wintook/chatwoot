<script>
// Cuentas alternas: en Google (Calendar o Drive) se avisa que es el Google real.
import { mapGetters } from 'vuex';
import { isAlternate } from 'dashboard/helper/alternateAccounts';

export default {
  computed: {
    ...mapGetters({
      accountId: 'getCurrentAccountId',
      currentUser: 'getCurrentUser',
    }),
    alternate() {
      return isAlternate(this.currentUser, this.accountId);
    },
  },
};
</script>

<template>
  <p
    v-if="alternate"
    class="px-3 py-2 m-2 text-sm rounded-md text-amber-900 bg-amber-50"
    data-test="alternate-google-notice"
  >
    {{ $t('ALTERNATES.GOOGLE_NOTICE') }}
  </p>
</template>
