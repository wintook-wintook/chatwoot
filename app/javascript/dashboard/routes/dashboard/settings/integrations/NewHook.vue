<!-- DEV0002 -->
<!-- eslint-disable vue/v-slot-style -->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { useIntegrationHook } from 'dashboard/composables/useIntegrationHook';
import IntegrationsAPI from 'dashboard/api/integrations';

export default {
  props: {
    integrationId: {
      type: String,
      required: true,
    },
    // 2026-12-18: con una integración ya conectada, el formulario la edita (llega lleno con sus datos).
    hook: {
      type: Object,
      default: null,
    },
  },
  setup(props) {
    const { integration, isHookTypeInbox } = useIntegrationHook(
      props.integrationId
    );

    return { integration, isHookTypeInbox };
  },
  data() {
    return {
      endPoint: '',
      alertMessage: '',
      values: {},
      isValidating: false,
    };
  },
  computed: {
    ...mapGetters({
      uiFlags: 'integrations/getUIFlags',
      dialogFlowEnabledInboxes: 'inboxes/dialogFlowEnabledInboxes',
      allInboxes: 'inboxes/getInboxes', // prospeccion: el agente de seguimiento también va por correo
      allAgents: 'agents/getAgents', // proyecto@commands_agents
      currentUser: 'getCurrentUser',
    }),
    inboxes() {
      return this.hookInboxes
        .filter(inbox => {
          if (!this.isIntegrationDialogflow) {
            return true;
          }
          return !this.connectedDialogflowInboxIds.includes(inbox.id);
        })
        .map(inbox => ({ label: inbox.name, value: inbox.id }));
    },

    connectedDialogflowInboxIds() {
      if (!this.isIntegrationDialogflow) {
        return [];
      }
      return this.integration.hooks.map(hook => hook.inbox?.id);
    },
    formItems() {
      // proyecto@commands_agents: INI
      if (this.isCommandBot) {
        return this.integration.settings_form_schema.filter(
          item => item.name !== 'agent_id'
        );
      }
      // proyecto@commands_agents: FIN
      return this.integration.settings_form_schema;
    },
    // prospeccion: la lista base quita el correo (regla de Dialogflow). El agente de
    // seguimiento sí escribe por correo; «Interno» (chat entre agentes) nunca lleva IA.
    hookInboxes() {
      if (!this.isTrackingBot) return this.dialogFlowEnabledInboxes;
      return this.allInboxes.filter(
        inbox => inbox.channel_type !== 'Channel::Internal'
      );
    },
    isTrackingBot() {
      return this.integration.id === 'tracking_bot';
    },
    isIntegrationDialogflow() {
      return this.integration.id === 'dialogflow';
    },
    // proyecto@commands_agents: INI
    isCommandBot() {
      return this.integration.id === 'command_bot';
    },
    // proyecto@commands_agents: Opciones de agentes confirmados para el selector
    agentOptions() {
      return this.allAgents
        .filter(agent => agent.confirmed)
        .map(agent => ({
          label: `${agent.name} (${agent.email})`,
          value: String(agent.id),
        }));
    },
    // proyecto@commands_agents: FIN
    isIntegrationCRMZeus() {
      return this.integration.id === 'crmzeus';
    },
  },
  mounted() {
    // proyecto@commands_agents: INI
    if (this.isCommandBot) {
      this.$store.dispatch('agents/get');
    }
    // proyecto@commands_agents: FIN

    this.initializeIntegration();
  },
  methods: {
    onClose() {
      this.$emit('close');
    },

    initializeIntegration() {
      if (this.hook) {
        this.values = { ...(this.hook.settings || {}) };
        return;
      }
      if (this.isIntegrationCRMZeus) {
        this.initializeCrmzeusDefaults();
      }
    },

    initializeCrmzeusDefaults() {
      const { access_token } = this.currentUser;

      if (!access_token) {
        return;
      }

      // Procesar campos del formulario que contengan tokens
      const processedValues = {};

      this.formItems.forEach(item => {
        if (item.value && typeof item.value === 'string') {
          // Reemplazar tokens en los valores por defecto
          const originalValue = item.value;
          const processedValue = this.interpolateTokens(
            originalValue,
            access_token
          );
          processedValues[item.name] = processedValue;
        } else if (item.value !== undefined) {
          processedValues[item.name] = item.value;
        }
      });

      // Asignar valores procesados al formulario
      this.values = {
        ...this.values,
        ...processedValues,
      };
    },

    interpolateTokens(value, accessToken) {
      // Reemplazar diferentes formatos de tokens
      const result = value
        .replace(/\$token\$/g, accessToken) // $token$
        .replace(/\{\{token\}\}/g, accessToken) // {{token}}
        .replace(/\{\{access_token\}\}/g, accessToken) // {{access_token}}
        .replace(/\$\{access_token\}/g, accessToken) // ${access_token}
        .replace(/\$\{token\}/g, accessToken); // ${token}

      return result;
    },

    async createWebhookForCrmzeus() {
      const { access_token } = this.currentUser;

      if (!access_token) {
        throw new Error('No se pudo obtener el access_token del usuario');
      }

      // Obtener la URL del webhook desde los valores del formulario o configuración
      let webhookUrl = '';

      if (this.values.webhook) {
        // Si ya hay un valor en el formulario, usarlo
        webhookUrl = this.values.webhook;
      } else {
        // Buscar en la configuración del formulario
        const webhookField = this.formItems.find(
          item => item.name === 'webhook'
        );
        if (webhookField && webhookField.value) {
          webhookUrl = this.interpolateTokens(webhookField.value, access_token);
        } else {
          // Fallback
          webhookUrl = `http://localhost:3000/webhooks/${access_token}/crmzeus`;
        }
      }

      const dataWebhook = {
        url: webhookUrl,
        subscriptions: ['conversation_created', 'message_created'],
      };

      // Un intento anterior pudo dejar el webhook creado: se reutiliza en vez de chocar con la URL repetida.
      await this.$store.dispatch('webhooks/get');
      const existing = this.$store.getters['webhooks/getWebhooks'].find(
        item => item.url === webhookUrl
      );
      if (existing) {
        return existing;
      }

      const webhook = await this.$store.dispatch(
        'webhooks/create',
        dataWebhook
      );

      if (!webhook) {
        throw new Error('No se recibió respuesta válida al crear webhook');
      }

      return webhook;
    },

    buildHookPayload(webhookId = null) {
      const hookPayload = {
        app_id: this.integration.id,
        settings: {},
      };

      hookPayload.settings = Object.keys(this.values).reduce((acc, key) => {
        if (key !== 'inbox') {
          acc[key] = this.values[key];
        }
        return acc;
      }, {});

      this.formItems.forEach(item => {
        if (item.validation && item.validation.includes('JSON')) {
          hookPayload.settings[item.name] = JSON.parse(
            hookPayload.settings[item.name]
          );
        }
      });

      // Si es CRM Zeus, realizar configuraciones específicas
      if (this.integration.id === 'crmzeus') {
        const { access_token } = this.currentUser;

        // Reemplazar tokens en la URL del webhook si es necesario
        if (hookPayload.settings.webhook && access_token) {
          hookPayload.settings.webhook = this.interpolateTokens(
            hookPayload.settings.webhook,
            access_token
          );
        }

        // Asignar webhook_id si se proporciona
        if (webhookId) {
          hookPayload.settings.webhook_id = webhookId;
        }
      }

      if (this.isHookTypeInbox && this.values.inbox) {
        hookPayload.inbox_id = this.values.inbox;
      }

      return hookPayload;
    },

    async validateCrmzeusConnection(payload) {
      try {
        const { api_url_base, api_access_token } = payload.settings;

        if (!api_url_base || !api_access_token) {
          return {
            success: false,
            message: 'URL base y token de acceso son requeridos para CRM Zeus',
          };
        }

        // CrmZeus E1: la prueba la hace el servidor (el navegador bloquea un CRMZeus en http desde Wintook en https).
        const response = await IntegrationsAPI.testCrmzeusConnection({
          apiUrlBase: api_url_base,
          apiAccessToken: api_access_token,
        });
        return {
          success: true,
          message:
            response.data?.message || 'Conexión establecida correctamente',
        };
      } catch (error) {
        return {
          success: false,
          message:
            'Error al conectar con CRM Zeus: ' +
            (error.response?.data?.error || error.message),
        };
      }
    },

    async validateConfiguration(payload) {
      // Validación específica por tipo de integración
      switch (payload.app_id) {
        case 'crmzeus':
          return this.validateCrmzeusConnection(payload);

        case 'discourse':
          // Aquí puedes agregar validación para Discourse si es necesaria
          return { success: true, message: 'Configuración válida' };

        default:
          // Para otras integraciones, no hay validación específica
          return { success: true, message: 'Configuración válida' };
      }
    },

    // Editar (2026-12-18): se prueba la conexión, se guarda en la misma integración (con su webhook_id) y, si cambió la
    // dirección del webhook, se cambia también en el webhook que se creó al conectar.
    async submitEdit() {
      this.isValidating = true;
      try {
        const payload = this.buildHookPayload();
        const validationResult = await this.validateConfiguration(payload);
        if (!validationResult.success) {
          useAlert(validationResult.message);
          return;
        }
        const before = this.hook.settings || {};
        const settings = { ...before, ...payload.settings };
        if (before.webhook_id) settings.webhook_id = before.webhook_id;
        if (
          this.isIntegrationCRMZeus &&
          before.webhook_id &&
          settings.webhook &&
          settings.webhook !== before.webhook
        ) {
          await this.$store.dispatch('webhooks/update', {
            id: before.webhook_id,
            webhook: { url: settings.webhook },
          });
        }
        await this.$store.dispatch('integrations/updateHook', {
          hookId: this.hook.id,
          settings,
        });
        useAlert(this.$t('INTEGRATION_APPS.EDIT.API.SUCCESS_MESSAGE'));
        this.onClose();
      } catch (error) {
        const errorMessage = error?.response?.data?.message || error.message;
        useAlert(
          errorMessage || this.$t('INTEGRATION_APPS.EDIT.API.ERROR_MESSAGE')
        );
      } finally {
        this.isValidating = false;
      }
    },

    async submitForm() {
      if (this.hook) {
        await this.submitEdit();
        return;
      }
      this.isValidating = true;

      try {
        let webhookId = null;

        // 2026-12-15: primero se valida la conexión (antes se creaba el webhook y, si la validación fallaba,
        // quedaba huérfano y cada reintento daba 422 «Url has already been taken»).
        const validationResult = await this.validateConfiguration(
          this.buildHookPayload()
        );
        if (!validationResult.success) {
          this.alertMessage = validationResult.message;
          useAlert(this.alertMessage);
          return;
        }

        // Si es CRM Zeus, el webhook (se reutiliza si ya existe uno con la misma URL)
        if (this.integration.id === 'crmzeus') {
          try {
            const webhook = await this.createWebhookForCrmzeus();
            webhookId = webhook.id;
          } catch (webhookError) {
            this.alertMessage = `Error creando webhook: ${webhookError.message}`;
            useAlert(this.alertMessage);
            return;
          }

          // Verificar que el access_token esté disponible
          const { access_token } = this.currentUser;
          if (!access_token) {
            this.alertMessage =
              'No se pudo obtener el token de acceso del usuario';
            useAlert(this.alertMessage);
            return;
          }
        }

        const hookPayload = this.buildHookPayload(webhookId);

        // Validada la conexión, se crea el hook
        await this.$store.dispatch('integrations/createHook', hookPayload);

        this.alertMessage = this.$t('INTEGRATION_APPS.ADD.API.SUCCESS_MESSAGE');
        useAlert(this.alertMessage);
        this.onClose();
      } catch (error) {
        const errorMessage = error?.response?.data?.message || error.message;
        this.alertMessage =
          errorMessage || this.$t('INTEGRATION_APPS.ADD.API.ERROR_MESSAGE');
        useAlert(this.alertMessage);
      } finally {
        this.isValidating = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col h-auto overflow-auto integration-hooks">
    <woot-modal-header
      :header-title="integration.name"
      :header-content="integration.description"
    />
    <formulate-form
      v-slot="{ hasErrors }"
      v-model="values"
      class="w-full"
      @submit="submitForm"
    >
      <formulate-input
        v-for="item in formItems"
        :key="item.name"
        v-bind="item"
      />
      <!-- proyecto@commands_agents: Selector dinámico de agente autorizado -->
      <formulate-input
        v-if="isCommandBot"
        :options="agentOptions"
        type="select"
        name="agent_id"
        label="Agente Autorizado"
        placeholder="Seleccionar agente"
        validation="required"
        validation-name="Agente"
        help="Agente autorizado para enviar comandos en este inbox"
      />
      <formulate-input
        v-if="isHookTypeInbox"
        :options="inboxes"
        type="select"
        name="inbox"
        :placeholder="$t('INTEGRATION_APPS.ADD.FORM.INBOX.LABEL')"
        :label="$t('INTEGRATION_APPS.ADD.FORM.INBOX.PLACEHOLDER')"
        validation="required"
        validation-name="Inbox"
      />
      <div class="flex flex-row justify-end w-full gap-2 px-0 py-2">
        <woot-button
          :disabled="hasErrors || isValidating"
          :loading="uiFlags.isCreatingHook || isValidating"
        >
          {{
            isValidating
              ? 'Validando...'
              : hook
              ? $t('INTEGRATION_APPS.EDIT.SUBMIT')
              : $t('INTEGRATION_APPS.ADD.FORM.SUBMIT')
          }}
        </woot-button>
        <woot-button class="button clear" @click.prevent="onClose">
          {{ $t('INTEGRATION_APPS.ADD.FORM.CANCEL') }}
        </woot-button>
      </div>
    </formulate-form>
  </div>
</template>
