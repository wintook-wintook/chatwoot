import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { checkFileSizeLimit } from 'shared/helpers/FileHelper';
import { chatFileLimit } from 'dashboard/helper/chatFileLimit';
import { DirectUpload } from 'activestorage';

export default {
  computed: {
    ...mapGetters({
      accountId: 'getCurrentAccountId',
    }),
  },
  methods: {
    // Tope de este archivo (2026-12-16): el de la cuenta (Súper Administrador) o el del canal si acepta menos.
    fileLimit(file) {
      const getAccount =
        this.$store && this.$store.getters['accounts/getAccount'];
      const account = (getAccount && getAccount(this.accountId)) || {};
      let channel = null;
      if (this.isATwilioSMSChannel) channel = 'sms';
      else if (this.isAWhatsAppChannel) channel = 'whatsapp';
      else if (this.isAnEmailChannel) channel = 'email';
      return chatFileLimit({
        accountMb: account.chat_file_mb,
        channel,
        type: (file.file && file.file.type) || file.type || '',
        isNote: !!this.isPrivate,
      });
    },
    fileLimitAlert(limit) {
      if (!limit.channel) {
        useAlert(
          this.$t('CONVERSATION.FILE_SIZE_LIMIT', {
            MAXIMUM_SUPPORTED_FILE_UPLOAD_SIZE: limit.mb,
          })
        );
        return;
      }
      useAlert(
        this.$t('CONVERSATION.FILE_SIZE_CHANNEL', {
          channel: this.$t(`CONVERSATION.FILE_CHANNELS.${limit.channel}`),
          kind: this.$t(`CONVERSATION.FILE_KINDS.${limit.kind}`),
          mb: limit.mb,
        })
      );
    },
    onFileUpload(file) {
      if (this.globalConfig.directUploadsEnabled) {
        this.onDirectFileUpload(file);
      } else {
        this.onIndirectFileUpload(file);
      }
    },
    onDirectFileUpload(file) {
      if (!file) {
        return;
      }
      const limit = this.fileLimit(file);
      if (checkFileSizeLimit(file, limit.mb)) {
        const upload = new DirectUpload(
          file.file,
          `/api/v1/accounts/${this.accountId}/conversations/${this.currentChat.id}/direct_uploads`,
          {
            directUploadWillCreateBlobWithXHR: xhr => {
              xhr.setRequestHeader(
                'api_access_token',
                this.currentUser.access_token
              );
            },
          }
        );

        upload.create((error, blob) => {
          if (error) {
            useAlert(error);
          } else {
            this.attachFile({ file, blob });
          }
        });
      } else {
        this.fileLimitAlert(limit);
      }
    },
    onIndirectFileUpload(file) {
      if (!file) {
        return;
      }
      const limit = this.fileLimit(file);
      if (checkFileSizeLimit(file, limit.mb)) {
        this.attachFile({ file });
      } else {
        this.fileLimitAlert(limit);
      }
    },
  },
};
