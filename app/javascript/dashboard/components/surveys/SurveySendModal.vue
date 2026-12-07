<!--
  Plan-Encuestas — mandar una encuesta a mano: ahora (WhatsApp con la ventana abierta o correo) o solo copiar su liga.
-->
<script>
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import SurveysAPI from 'dashboard/api/surveys';

export default {
  name: 'SurveySendModal',
  props: {
    surveys: { type: Array, required: true },
    contactId: { type: Number, required: true },
    caseTicketId: { type: Number, default: null },
  },
  emits: ['close', 'done'],
  data() {
    return { surveyId: (this.surveys[0] || {}).id, busy: false };
  },
  methods: {
    t(key) {
      return this.$t(`SURVEYS.${key}`);
    },
    async go(send) {
      this.busy = true;
      try {
        const { data } = await SurveysAPI.invite({
          surveyId: this.surveyId,
          contactId: this.contactId,
          caseTicketId: this.caseTicketId,
          send,
        });
        if (send && data.status === 'sent') {
          useAlert(this.t('SEND.SENT'));
        } else {
          await copyTextToClipboard(data.url);
          useAlert(send ? this.t('SEND.PENDING') : this.t('SEND.COPIED'));
        }
        this.$emit('done');
      } catch (error) {
        useAlert(this.t('ERROR'));
      } finally {
        this.busy = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')">
    <div class="flex flex-col gap-4 p-6">
      <h2 class="m-0 text-lg font-semibold">{{ t('SEND.TITLE') }}</h2>
      <label class="text-sm">
        {{ t('SEND.SURVEY') }}
        <select v-model.number="surveyId" class="!mb-0">
          <option v-for="s in surveys" :key="s.id" :value="s.id">
            {{ s.name }}
          </option>
        </select>
      </label>
      <div class="flex flex-wrap justify-end gap-2">
        <woot-button variant="smooth" :is-loading="busy" @click="go(false)">
          {{ t('SEND.LINK') }}
        </woot-button>
        <woot-button :is-loading="busy" @click="go(true)">
          {{ t('SEND.NOW') }}
        </woot-button>
      </div>
    </div>
  </woot-modal>
</template>
