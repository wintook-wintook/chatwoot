<script>
// Centro de ayuda · Comunidad (F5): chat con IA del portal, a página completa. «Artículo | Pregúntale» en la barra del
// portal alterna entre la página y el chat (portalHelpers.js › initializeChat). Contesta con los artículos del portal
// (el abierto cuenta primero), cita de cuál sale y pide 👍/👎 en cada respuesta. Si no supo y el portal tiene el
// widget de siempre, ofrece «Hablar con una persona» (D2). Quién puede usarlo (D1) lo resuelve CommunityIdentify.
// Si el portal levanta casos (docs/centro_ayuda_casos_plan.md F3): al no saber se abre «¿Qué faltó?» y, cuando el
// servidor levanta el caso, se avisa debajo de la respuesta (D5).
// Agente de soporte (docs/agente_soporte_plan.md F9): en el portal de Dali, «algo no me funciona» lo revisa con la cuenta
// de su empresa; la respuesta puede traer botones (choices: «¿de cuál empresa?», «Revisa a fondo…») debajo de la última.
// F23 (D17a–D17b): y tarjetas «Arreglar» (fixes) con lo que va a cambiar, la opción a elegir si hace falta, y luego
// «Deshacer» durante 24 h. Del navegador solo sale el id de la tarjeta y la opción.
// Soporte eficiente (docs/soporte_eficiente_plan.md F1): arriba se ve de qué empresa se habla y se cambia sin perder la
// plática; una línea marca el cambio y, con varias empresas, cada respuesta dice de cuál es.
import CommunityAPI from '../api/community';
import CommunityIdentify from './CommunityIdentify.vue';
import MessageFormatter from 'shared/helpers/MessageFormatter';

const MAX_QUESTION = 500;

export default {
  components: { CommunityIdentify },
  props: {
    portalSlug: { type: String, required: true },
    articleSlug: { type: String, default: '' },
    translations: { type: Object, default: () => ({}) },
    loginUrl: { type: String, default: '/app/login' },
    accentColor: { type: String, default: '' },
    hasWidget: { type: Boolean, default: false },
    active: { type: Boolean, default: false },
  },
  data() {
    return {
      maxQuestion: MAX_QUESTION,
      loaded: false,
      viewer: { identified: false, needs: null },
      messages: [],
      // { current, options: [{ id, name, role }] }; null en portales de clientes
      company: null,
      agentName: '',
      question: '',
      sending: false,
      error: '',
      fixBusy: '',
      fixError: {},
      fixChoice: {},
      thinkingKey: 'chat_thinking',
      // reasonFor: debajo de qué respuesta va «¿Qué faltó?»; reasonTarget: la respuesta con 👎 a la que se le pone el motivo
      reasonFor: null,
      reasonTarget: null,
      reason: '',
      thanked: [],
      chatCase: false,
      // id de la respuesta → { mode, folio } del caso que se levantó por ella
      caseNotices: {},
    };
  },
  computed: {
    buttonStyle() {
      return this.accentColor ? { backgroundColor: this.accentColor } : {};
    },
    needsIdentity() {
      return !this.viewer.identified && Boolean(this.viewer.needs);
    },
    companies() {
      return (this.company && this.company.options) || [];
    },
    currentCompany() {
      return this.companies.find(c => c.id === this.company.current) || null;
    },
    severalCompanies() {
      return this.companies.length > 1;
    },
    // Cambió de empresa y aún no pregunta nada: la línea va al final de la plática.
    pendingSwitch() {
      const last = this.companyBefore(this.messages.length);
      return Boolean(
        last && this.currentCompany && last !== this.currentCompany.id
      );
    },
  },
  watch: {
    active: {
      immediate: true,
      async handler(on) {
        if (!on) return;
        if (!this.loaded) await this.load();
        this.focusInput();
      },
    },
  },
  mounted() {
    window.addEventListener('hc:ask', this.onAsk);
  },
  beforeDestroy() {
    window.removeEventListener('hc:ask', this.onAsk);
  },
  methods: {
    t(path) {
      const value = path
        .split('.')
        .reduce(
          (node, key) => (node && node[key] !== undefined ? node[key] : null),
          this.translations
        );
      return typeof value === 'string' ? value : path;
    },
    // ---- F23: tarjetas «Arreglar» ----
    fixKey(message, fix) {
      return `${message.id}-${fix.id}`;
    },
    fixRows(fix) {
      return (fix.labels && fix.labels.rows) || [];
    },
    fixOptions(fix) {
      return (fix.labels && fix.labels.options) || [];
    },
    canUndoFix(fix) {
      const result = fix.result || {};
      return (
        !result.undone &&
        !!result.undo_until &&
        new Date(result.undo_until) > new Date()
      );
    },
    fixUntil(fix) {
      return new Date(fix.result.undo_until).toLocaleString(undefined, {
        dateStyle: 'short',
        timeStyle: 'short',
      });
    },
    async runFix(message, fix, undo) {
      const key = this.fixKey(message, fix);
      if (this.fixBusy) return;
      this.fixBusy = key;
      this.fixError = { ...this.fixError, [key]: '' };
      try {
        const { data } = undo
          ? await CommunityAPI.undoFix(this.portalSlug, message.id, fix.id)
          : await CommunityAPI.confirmFix(
              this.portalSlug,
              message.id,
              fix.id,
              this.fixChoice[key]
            );
        message.fixes = message.fixes.map(item =>
          item.id === fix.id ? data.fix : item
        );
      } catch (e) {
        const body = e && e.response && e.response.data;
        this.fixError = {
          ...this.fixError,
          [key]: (body && body.error) || this.t('errors.generic'),
        };
      } finally {
        this.fixBusy = '';
      }
    },
    formatted(content) {
      return new MessageFormatter(content).formattedMessage;
    },
    async load() {
      try {
        const { data } = await CommunityAPI.chat(this.portalSlug);
        this.viewer = data.viewer;
        this.messages = data.messages;
        this.company = data.company || null;
        this.agentName = data.agent_name || '';
        this.chatCase = Boolean(data.chat_case);
        // Largo máximo de la pregunta: lo configura el portal (community.limits.max_question).
        if (data.max_question) this.maxQuestion = data.max_question;
        this.loaded = true;
        this.scrollDown();
      } catch (e) {
        this.error = this.t('errors.generic');
      }
    },
    async onIdentified(viewer) {
      this.viewer = viewer;
      await this.load();
      this.focusInput();
    },
    // Del foro al chat (F1, D2): el texto del comentario queda en la caja; no se envía solo.
    onAsk(event) {
      const question = (event.detail && event.detail.question) || '';
      if (!question || this.sending) return;
      this.question = question.slice(0, this.maxQuestion);
      this.focusInput();
    },
    focusInput() {
      this.$nextTick(() => {
        if (this.$refs.input) this.$refs.input.focus();
      });
    },
    scrollDown() {
      this.$nextTick(() => {
        const scroller = this.$refs.scroller;
        if (scroller) scroller.scrollTop = scroller.scrollHeight;
      });
    },
    // Un botón de la última respuesta se manda como si lo hubiera escrito.
    choose(choice) {
      if (this.sending) return;
      this.question = choice;
      this.ask();
    },
    isLast(message) {
      return this.messages[this.messages.length - 1] === message;
    },
    // La empresa del último mensaje que tenía una, antes de esa posición.
    companyBefore(index) {
      const before = this.messages.slice(0, index).filter(m => m.company_id);
      return before.length ? before[before.length - 1].company_id : null;
    },
    // En el primer mensaje de otra empresa: su nombre, para la línea «Ahora hablamos de…».
    switchedTo(message, index) {
      const before = this.companyBefore(index);
      return before && message.company_id && before !== message.company_id
        ? message.company_name
        : '';
    },
    companyLine(name) {
      return this.t('chat_company_now').replace('%{company}', () => name);
    },
    // «10:42» si es de hoy; si no, con el día.
    messageTime(message) {
      if (!message.created_at) return '';
      const date = new Date(message.created_at * 1000);
      const today = date.toDateString() === new Date().toDateString();
      return date.toLocaleString(undefined, {
        ...(today ? {} : { day: 'numeric', month: 'short' }),
        hour: 'numeric',
        minute: '2-digit',
      });
    },
    // «Dali Soporte · 10:42 · Kontrolya»; la empresa solo si tiene varias.
    messageMeta(message) {
      const company = this.severalCompanies ? message.company_name : '';
      return [this.messageTime(message), company]
        .filter(Boolean)
        .map(part => ` · ${part}`)
        .join('');
    },
    agentInitial(message) {
      return (message.author_name || this.agentName).charAt(0).toUpperCase();
    },
    thinkingText() {
      return this.t(this.thinkingKey).replace('%{name}', () => this.agentName);
    },
    companyLabel(company) {
      return `${company.name} · ${company.role}`;
    },
    async changeCompany(event) {
      const select = event.target;
      const chosen = this.companies.find(c => String(c.id) === select.value);
      if (!chosen || this.sending) return;
      // Dali está preguntando «¿de cuál empresa?»: elegir aquí es lo mismo que su botón y contesta lo que esperaba.
      const last = this.messages[this.messages.length - 1];
      const sameName = this.companies.filter(c => c.name === chosen.name);
      if (
        !this.currentCompany &&
        sameName.length === 1 &&
        last &&
        (last.choices || []).includes(chosen.name)
      ) {
        this.choose(chosen.name);
        return;
      }
      this.error = '';
      this.sending = true;
      this.thinkingKey = '';
      try {
        const { data } = await CommunityAPI.changeCompany(
          this.portalSlug,
          chosen.id
        );
        this.company = data.company;
        this.closeReason();
      } catch (e) {
        this.error = this.t('chat_company_error');
        select.value = this.currentCompany ? this.currentCompany.id : '';
      } finally {
        this.sending = false;
        this.thinkingKey = 'chat_thinking';
        this.scrollDown();
        this.focusInput();
      }
    },
    async ask() {
      const text = this.question.trim();
      if (text.length < 2 || this.sending) return;
      this.error = '';
      this.sending = true;
      const asked = {
        id: `tmp-${Date.now()}`,
        role: 'user',
        content: text,
        sources: [],
        author_name: this.viewer.name,
        created_at: Math.floor(Date.now() / 1000),
        company_id: this.currentCompany && this.currentCompany.id,
        company_name: this.currentCompany && this.currentCompany.name,
      };
      this.messages.push(asked);
      this.question = '';
      this.scrollDown();
      try {
        const { data } = await CommunityAPI.ask(
          this.portalSlug,
          text,
          this.articleSlug
        );
        // La empresa pudo salir de la pregunta (una liga, su nombre o el botón).
        const mine = this.messages.find(m => m.id === asked.id);
        mine.company_id = data.message.company_id;
        mine.company_name = data.message.company_name;
        if (data.company) this.company = data.company;
        this.messages.push(data.message);
        if (this.chatCase && data.message.answered === false)
          this.openReason(data.message.id, data.message.id);
      } catch (e) {
        const status = e && e.response && e.response.status;
        this.error =
          status === 429 ? this.t('chat_limit') : this.t('errors.generic');
      } finally {
        this.sending = false;
        this.scrollDown();
        this.focusInput();
      }
    },
    onKeydown(event) {
      if (event.key === 'Enter' && !event.shiftKey) {
        event.preventDefault();
        this.ask();
      }
    },
    ratingClass(message, value) {
      return message.rating === value
        ? 'border-slate-800 bg-slate-100 dark:border-slate-100 dark:bg-slate-800'
        : 'border-slate-200 dark:border-slate-700';
    },
    // 👍/👎 se pueden cambiar cuando sea; el servidor cuenta un 👎 una sola vez.
    // Con 👎 el servidor puede pedir otro intento (retry): se busca otra respuesta antes de preguntar «¿Qué faltó?».
    async rate(message, value) {
      if (this.sending) return;
      this.thanked = this.thanked.filter(id => id !== message.id);
      if (value === 'up' && this.reasonTarget === message.id)
        this.closeReason();
      if (message.rating === value) {
        if (value === 'up') this.thanked = [...this.thanked, message.id];
        else this.openReason(message.id, message.id);
        return;
      }
      const data = await this.sendRating(message, value, '');
      if (!data) return;
      if (value === 'up') this.thanked = [...this.thanked, message.id];
      else if (data.retry) await this.tryAgain(message);
      else this.openReason(message.id, message.id);
    },
    async tryAgain(message) {
      this.error = '';
      this.sending = true;
      this.thinkingKey = 'chat_retrying';
      this.scrollDown();
      try {
        const { data } = await CommunityAPI.retryAnswer(
          this.portalSlug,
          message.id,
          this.articleSlug
        );
        this.messages.push(data.message);
        if (data.message.answered === false)
          this.openReason(data.message.id, message.id);
      } catch (e) {
        const status = e && e.response && e.response.status;
        if (status === 429) this.error = this.t('chat_limit');
        this.openReason(message.id, message.id);
      } finally {
        this.sending = false;
        this.thinkingKey = 'chat_thinking';
        this.scrollDown();
      }
    },
    openReason(displayId, targetId) {
      this.reasonFor = displayId;
      this.reasonTarget = targetId;
      this.reason = '';
      this.$nextTick(() => {
        const input = this.$refs.reason;
        const el = Array.isArray(input) ? input[0] : input;
        if (el) el.focus();
        this.scrollDown();
      });
    },
    closeReason() {
      this.reasonFor = null;
      this.reasonTarget = null;
      this.reason = '';
    },
    async sendReason() {
      const target = this.messages.find(m => m.id === this.reasonTarget);
      const shownUnder = this.reasonFor;
      if (!target) return;
      const data = await this.sendRating(target, 'down', this.reason.trim());
      if (data) this.thanked = [...this.thanked, shownUnder];
      if (data && data.case)
        this.caseNotices = { ...this.caseNotices, [shownUnder]: data.case };
      this.closeReason();
    },
    async sendRating(message, value, reason) {
      try {
        const { data } = await CommunityAPI.rateAnswer(
          this.portalSlug,
          message.id,
          { value, reason }
        );
        message.rating = data.rating;
        return data;
      } catch (e) {
        this.error = this.t('errors.generic');
        return null;
      }
    },
    async restart() {
      if (this.sending) return;
      try {
        await CommunityAPI.restartChat(this.portalSlug);
        this.messages = [];
        this.thanked = [];
        this.error = '';
        this.question = '';
        this.closeReason();
        this.focusInput();
      } catch (e) {
        this.error = this.t('errors.generic');
      }
    },
    // «No encontré otra respuesta»: no se califica, debajo va «¿Qué faltó?» del 👎 anterior.
    isNoOther(message) {
      return Boolean(message.retry_of_id) && message.answered === false;
    },
    // D5: interno → «lo pasamos al equipo»; del cliente → con el folio. Al recargar solo se sabe que ya hay caso.
    caseNotice(message) {
      const raised = this.caseNotices[message.id];
      if (raised && raised.folio)
        return this.t('chat_case_customer').replace('%{folio}', raised.folio);
      if (raised || message.has_case) return this.t('chat_case_internal');
      return '';
    },
    canHandoff(message) {
      return this.hasWidget && message.answered === false;
    },
    talkToPerson() {
      if (window.$chatwoot) window.$chatwoot.toggle('open');
    },
  },
};
</script>

<template>
  <div class="flex flex-col flex-grow w-full min-h-0" data-test="portal-chat">
    <div
      class="flex items-center justify-between w-full max-w-5xl gap-4 px-4 pt-8 pb-4 mx-auto md:px-8"
    >
      <h1 class="mb-0 text-2xl font-semibold text-slate-900 dark:text-slate-50">
        {{ t('chat_title') }}
      </h1>
      <button
        v-if="viewer.identified && messages.length"
        type="button"
        class="flex-shrink-0 px-3 py-2 text-sm font-medium border border-solid rounded-lg border-slate-200 text-slate-700 hover:border-slate-400 disabled:opacity-50 dark:border-slate-700 dark:text-slate-200 dark:hover:border-slate-500"
        :disabled="sending"
        data-test="portal-chat-restart"
        @click="restart"
      >
        {{ t('chat_new') }}
      </button>
    </div>

    <div
      v-if="viewer.identified && companies.length"
      class="flex items-center w-full max-w-5xl gap-2 px-4 pb-4 mx-auto text-sm md:px-8 text-slate-700 dark:text-slate-200"
      data-test="portal-chat-company"
    >
      <label
        :for="severalCompanies ? 'portal-chat-company' : null"
        class="flex-shrink-0 mb-0 font-medium"
      >
        {{ t('chat_company') }}
      </label>
      <select
        v-if="severalCompanies"
        id="portal-chat-company"
        :value="currentCompany ? currentCompany.id : ''"
        :disabled="sending"
        class="max-w-full min-w-0 px-3 py-2 pr-8 text-sm bg-white border border-solid rounded-lg border-slate-200 disabled:opacity-50 dark:border-slate-700 dark:bg-slate-900"
        data-test="portal-chat-company-select"
        @change="changeCompany"
      >
        <option value="" disabled>{{ t('chat_company_choose') }}</option>
        <option v-for="item in companies" :key="item.id" :value="item.id">
          {{ companyLabel(item) }}
        </option>
      </select>
      <span v-else class="truncate" data-test="portal-chat-company-name">
        {{ companyLabel(companies[0]) }}
      </span>
    </div>

    <div
      ref="scroller"
      class="flex-1 min-h-0 overflow-y-auto"
      data-test="portal-chat-scroller"
    >
      <div class="w-full max-w-5xl px-4 mx-auto md:px-8">
        <CommunityIdentify
          v-if="needsIdentity"
          :portal-slug="portalSlug"
          :t="t"
          :needs="viewer.needs"
          :login-url="loginUrl"
          :accent-color="accentColor"
          :login-text="t('chat_login')"
          :identify-text="t('chat_identify')"
          @identified="onIdentified"
        />

        <div class="flex-grow space-y-8 pb-6">
          <div
            v-for="(message, index) in messages"
            :key="message.id"
            :data-test="`portal-chat-${message.role}`"
          >
            <p
              v-if="switchedTo(message, index)"
              class="pt-6 mb-8 text-sm text-center border-t border-solid border-slate-200 text-slate-500 dark:border-slate-700 dark:text-slate-400"
              data-test="portal-chat-company-line"
            >
              {{ companyLine(switchedTo(message, index)) }}
            </p>
            <div v-if="message.role === 'user'" class="flex flex-col items-end">
              <p
                v-if="message.author_name"
                class="mb-1 text-xs text-slate-500 dark:text-slate-400"
                data-test="portal-chat-author"
              >
                <span class="font-medium text-slate-700 dark:text-slate-200">{{
                  message.author_name
                }}</span
                ><span>{{
                  messageTime(message) && ` · ${messageTime(message)}`
                }}</span>
              </p>
              <p
                class="max-w-[85%] px-4 py-2.5 mb-0 text-base rounded-2xl rounded-br-md break-words bg-slate-100 text-slate-900 dark:bg-slate-800 dark:text-slate-50"
              >
                <span class="whitespace-pre-line">{{ message.content }}</span>
              </p>
            </div>

            <div v-else>
              <p
                v-if="message.author_name"
                class="flex items-center gap-2 mb-1 text-xs text-slate-500 dark:text-slate-400"
                data-test="portal-chat-author"
              >
                <span
                  class="flex items-center justify-center flex-shrink-0 w-6 h-6 font-medium text-white rounded-full"
                  :class="{ 'bg-slate-800': !accentColor }"
                  :style="buttonStyle"
                  aria-hidden="true"
                >
                  {{ agentInitial(message) }}
                </span>
                <span>
                  <span
                    class="font-medium text-slate-700 dark:text-slate-200"
                    >{{ message.author_name }}</span
                  ><span>{{ messageMeta(message) }}</span>
                </span>
              </p>
              <p
                v-if="message.attempt && !isNoOther(message)"
                class="mb-1 text-xs font-medium tracking-wide uppercase text-slate-500 dark:text-slate-400"
                data-test="portal-chat-other"
              >
                {{ t('chat_other_answer') }}
              </p>
              <div
                class="text-base break-words max-w-none prose prose-slate dark:prose-invert prose-p:my-2 prose-ol:my-2 prose-ul:my-2 prose-li:my-1 text-slate-800 dark:text-slate-100"
                v-html="formatted(message.content)"
              />

              <div
                v-for="fix in message.fixes || []"
                :key="fix.id"
                class="p-3 mt-3 border border-solid rounded-lg border-slate-200 dark:border-slate-700"
                data-test="portal-chat-fix"
              >
                <p
                  class="mb-2 text-xs font-medium tracking-wide uppercase text-slate-500 dark:text-slate-400"
                >
                  {{ t('fix_title') }}
                </p>
                <dl class="m-0 text-sm">
                  <div
                    v-for="[key, value] in fixRows(fix)"
                    :key="key"
                    class="flex gap-1"
                  >
                    <dt class="text-slate-500">{{ t(`fix_rows.${key}`) }}:</dt>
                    <dd class="m-0 text-slate-800 dark:text-slate-100">
                      {{ value }}
                    </dd>
                  </div>
                </dl>
                <template v-if="fix.status === 'pending'">
                  <label
                    v-if="fixOptions(fix).length"
                    class="block mt-2 text-sm text-slate-700 dark:text-slate-200"
                  >
                    {{ fix.labels.question }}
                    <select
                      v-model="fixChoice[fixKey(message, fix)]"
                      class="block w-full mt-1"
                    >
                      <option :value="undefined" disabled>
                        {{ t('fix_choose') }}
                      </option>
                      <option
                        v-for="option in fixOptions(fix)"
                        :key="option.value"
                        :value="option.value"
                      >
                        {{ option.label }}
                      </option>
                    </select>
                  </label>
                  <button
                    type="button"
                    :disabled="
                      !!fixBusy ||
                      (fixOptions(fix).length > 0 &&
                        !fixChoice[fixKey(message, fix)])
                    "
                    class="px-3 py-1.5 mt-3 text-sm font-medium border border-solid rounded-lg border-slate-800 bg-slate-800 text-white disabled:opacity-50 dark:border-slate-100 dark:bg-slate-100 dark:text-slate-900"
                    data-test="portal-chat-fix-confirm"
                    @click="runFix(message, fix, false)"
                  >
                    {{ t('fix_confirm') }}
                  </button>
                </template>
                <div
                  v-else-if="fix.result"
                  class="flex flex-wrap items-center gap-2 mt-2 text-sm text-green-700 dark:text-green-400"
                >
                  <span class="flex-1">
                    {{ fix.result.label }}
                    <span
                      v-if="canUndoFix(fix)"
                      class="block text-xs text-slate-500"
                    >
                      {{
                        t('fix_undo_until').replace('%{time}', fixUntil(fix))
                      }}
                    </span>
                  </span>
                  <button
                    v-if="canUndoFix(fix)"
                    type="button"
                    :disabled="!!fixBusy"
                    class="px-3 py-1 text-sm border border-solid rounded-lg border-slate-300 text-slate-800 disabled:opacity-50 dark:border-slate-600 dark:text-slate-100"
                    data-test="portal-chat-fix-undo"
                    @click="runFix(message, fix, true)"
                  >
                    {{ t('fix_undo') }}
                  </button>
                </div>
                <p
                  v-if="fixError[fixKey(message, fix)]"
                  class="mt-2 mb-0 text-sm text-red-600 dark:text-red-400"
                >
                  {{ fixError[fixKey(message, fix)] }}
                </p>
              </div>

              <div
                v-if="
                  isLast(message) &&
                  !pendingSwitch &&
                  message.choices &&
                  message.choices.length
                "
                class="flex flex-wrap gap-2 mt-3"
                data-test="portal-chat-choices"
              >
                <button
                  v-for="choice in message.choices"
                  :key="choice"
                  type="button"
                  :disabled="sending"
                  class="px-3 py-1.5 text-sm font-medium border border-solid rounded-lg border-slate-300 text-slate-800 hover:border-slate-500 disabled:opacity-50 dark:border-slate-600 dark:text-slate-100 dark:hover:border-slate-400"
                  @click="choose(choice)"
                >
                  {{ choice }}
                </button>
              </div>

              <div class="flex flex-wrap items-center gap-2 mt-4 text-sm">
                <template v-if="!isNoOther(message)">
                  <span class="text-slate-500">{{ t('chat_helpful') }}</span>
                  <button
                    type="button"
                    :disabled="sending"
                    class="px-3 py-1 border border-solid rounded-full disabled:opacity-50"
                    :class="ratingClass(message, 'up')"
                    :aria-pressed="message.rating === 'up' ? 'true' : 'false'"
                    data-test="portal-chat-up"
                    @click="rate(message, 'up')"
                  >
                    {{ t('like_icon') }}
                  </button>
                  <button
                    type="button"
                    :disabled="sending"
                    class="px-3 py-1 border border-solid rounded-full disabled:opacity-50"
                    :class="ratingClass(message, 'down')"
                    :aria-pressed="message.rating === 'down' ? 'true' : 'false'"
                    data-test="portal-chat-down"
                    @click="rate(message, 'down')"
                  >
                    {{ t('dislike_icon') }}
                  </button>
                </template>
                <span
                  v-if="thanked.includes(message.id)"
                  class="ml-1 text-slate-500"
                  data-test="portal-chat-thanks"
                >
                  {{ t('chat_thanks') }}
                </span>
                <span
                  v-if="caseNotice(message)"
                  class="ml-1 text-slate-600 dark:text-slate-300"
                  data-test="portal-chat-case"
                >
                  {{ caseNotice(message) }}
                </span>
                <button
                  v-if="canHandoff(message)"
                  type="button"
                  class="ml-2 underline"
                  data-test="portal-chat-handoff"
                  @click="talkToPerson"
                >
                  {{ t('chat_handoff') }}
                </button>
              </div>
              <form
                v-if="reasonFor === message.id"
                class="flex w-full gap-2 mt-3 text-sm"
                data-test="portal-chat-reason-form"
                @submit.prevent="sendReason"
              >
                <input
                  ref="reason"
                  v-model="reason"
                  type="text"
                  maxlength="1000"
                  :placeholder="t('chat_reason_placeholder')"
                  class="flex-1 px-3 py-2 bg-white border border-solid rounded-lg outline-none border-slate-200 focus:border-slate-400 dark:border-slate-700 dark:bg-slate-900"
                  data-test="portal-chat-reason"
                />
                <button
                  type="submit"
                  class="px-3 py-2 font-medium text-white rounded-lg"
                  :style="buttonStyle"
                  :class="{ 'bg-slate-800': !accentColor }"
                >
                  {{ t('chat_send') }}
                </button>
              </form>
            </div>
          </div>

          <p
            v-if="pendingSwitch"
            class="pt-6 mb-0 text-sm text-center border-t border-solid border-slate-200 text-slate-500 dark:border-slate-700 dark:text-slate-400"
            data-test="portal-chat-company-line"
          >
            {{ companyLine(currentCompany.name) }}
          </p>
          <p
            v-if="sending && thinkingKey"
            class="mb-0 text-base text-slate-500 dark:text-slate-400"
            data-test="portal-chat-thinking"
          >
            {{ thinkingText() }}
          </p>
          <p
            v-if="error"
            class="mb-0 text-sm text-red-600 dark:text-red-400"
            data-test="portal-chat-error"
          >
            {{ error }}
          </p>
        </div>
      </div>
    </div>

    <form
      v-if="viewer.identified"
      class="flex items-end w-full max-w-5xl gap-2 px-4 py-4 mx-auto bg-white md:px-8 dark:bg-slate-900"
      data-test="portal-chat-form"
      @submit.prevent="ask"
    >
      <textarea
        ref="input"
        v-model="question"
        rows="2"
        :maxlength="maxQuestion"
        :placeholder="t('chat_placeholder')"
        class="flex-1 px-4 py-3 text-base bg-white border border-solid shadow-sm outline-none resize-none rounded-xl border-slate-200 focus:border-slate-400 dark:border-slate-700 dark:bg-slate-900 dark:focus:border-slate-500"
        data-test="portal-chat-input"
        @keydown="onKeydown"
      />
      <button
        type="submit"
        :disabled="sending"
        class="px-5 py-3 text-base font-medium text-white rounded-xl disabled:opacity-50"
        :style="buttonStyle"
        :class="{ 'bg-slate-800': !accentColor }"
        data-test="portal-chat-send"
      >
        {{ t('chat_send') }}
      </button>
    </form>
  </div>
</template>
