<script>
// Centro de ayuda · Comunidad (F1): sección al final del artículo público. Solo se monta si el portal
// prendió «Comentarios en los artículos». Portal de Dali: se comenta con la sesión del panel; portales
// de clientes: con nombre y correo confirmados con un código (D1).
import CommunityAPI from '../api/community';
import CommunityComment from './CommunityComment.vue';
import CommunityIdentify from './CommunityIdentify.vue';

const KINDS = ['opinion', 'suggestion', 'solution', 'question'];
const MIN_BODY = 3;
const MAX_BODY = 2000;

export default {
  components: { CommunityComment, CommunityIdentify },
  props: {
    portalSlug: { type: String, required: true },
    articleSlug: { type: String, required: true },
    locale: { type: String, default: 'es' },
    translations: { type: Object, default: () => ({}) },
    loginUrl: { type: String, default: '/app/login' },
    accentColor: { type: String, default: '' },
  },
  data() {
    return {
      kinds: KINDS,
      maxBody: MAX_BODY,
      loading: true,
      comments: [],
      viewer: { identified: false, needs: null, name: '' },
      moderation: 'before',
      kind: 'opinion',
      body: '',
      replyTo: null,
      replyBody: '',
      sending: false,
      notice: '',
      // Del foro al chat (F1): lo que escribió, si suena a problema de su cuenta (support_hint del servidor)
      supportHint: '',
      // Preguntas sobre mi cuenta (F2, D4): 'problem' (falla) o 'account' (pregunta sobre su cuenta)
      supportHintKind: '',
      error: '',
      myVotes: [],
      feedbackMine: null,
      feedbackStep: 'ask',
      reason: '',
      feedbackSending: false,
    };
  },
  computed: {
    supportHintText() {
      return this.supportHintKind === 'account'
        ? this.t('support_hint_account')
        : this.t('support_hint');
    },
    total() {
      return this.comments.reduce(
        (sum, c) => sum + 1 + (c.replies || []).length,
        0
      );
    },
    titleWithCount() {
      return this.total
        ? `${this.t('title')} (${this.total})`
        : this.t('title');
    },
    buttonStyle() {
      return this.accentColor ? { backgroundColor: this.accentColor } : {};
    },
    needsLogin() {
      return !this.viewer.identified && this.viewer.needs === 'login';
    },
    needsEmail() {
      return !this.viewer.identified && this.viewer.needs === 'email';
    },
    commentingAs() {
      return this.t('commenting_as').replace('{name}', this.viewer.name);
    },
  },
  mounted() {
    this.load();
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
    async load() {
      try {
        const { data } = await CommunityAPI.list(
          this.portalSlug,
          this.articleSlug
        );
        this.comments = data.comments;
        this.viewer = data.viewer;
        this.moderation = data.moderation;
        this.myVotes = data.my_votes || [];
        if (!this.feedbackMine && data.feedback && data.feedback.mine) {
          this.feedbackMine = data.feedback.mine;
          this.feedbackStep = 'done';
        }
      } catch (e) {
        this.error = this.t('errors.generic');
      } finally {
        this.loading = false;
      }
    },
    errorFor(e) {
      const data = (e && e.response && e.response.data) || {};
      const key = data.result || data.error;
      if (e && e.response && e.response.status === 429)
        return this.t('errors.too_many');
      if (['wrong', 'expired', 'invalid_email', 'name'].includes(key))
        return this.t(`errors.${key}`);
      return this.t('errors.generic');
    },
    async send(text, parentId) {
      this.error = '';
      this.notice = '';
      this.supportHint = '';
      this.supportHintKind = '';
      if (text.trim().length < MIN_BODY) {
        this.error = this.t('errors.too_short');
        return false;
      }
      this.sending = true;
      try {
        const { data } = await CommunityAPI.create(
          this.portalSlug,
          this.articleSlug,
          {
            kind: parentId ? 'opinion' : this.kind,
            body: text,
            parentId,
          }
        );
        if (data && data.support_hint) {
          this.supportHint = text.trim();
          this.supportHintKind = data.support_hint_kind || 'problem';
        }
        this.notice =
          this.moderation === 'after'
            ? this.t('sent_ok')
            : this.t('sent_pending');
        await this.load();
        return true;
      } catch (e) {
        this.error = this.errorFor(e);
        return false;
      } finally {
        this.sending = false;
      }
    },
    // Del foro al chat (F1, D2): abre «Pregúntale» con su texto escrito; él decide si lo envía.
    openSupportChat() {
      window.dispatchEvent(
        new CustomEvent('hc:ask', { detail: { question: this.supportHint } })
      );
    },
    async submitComment() {
      if (await this.send(this.body, null)) {
        this.body = '';
        this.kind = 'opinion';
      }
    },
    openReply(comment) {
      this.replyTo = comment.id;
      this.replyBody = '';
    },
    async submitReply() {
      if (await this.send(this.replyBody, this.replyTo)) {
        this.replyTo = null;
        this.replyBody = '';
      }
    },
    async onIdentified(viewer) {
      this.viewer = viewer;
      await this.load();
    },
    async vote(comment) {
      try {
        const { data } = await CommunityAPI.vote(
          this.portalSlug,
          this.articleSlug,
          comment.id
        );
        this.myVotes = data.voted
          ? [...this.myVotes, data.id]
          : this.myVotes.filter(id => id !== data.id);
        this.updateVotes(data.id, data.votes_count);
      } catch (e) {
        this.error = this.errorFor(e);
      }
    },
    updateVotes(id, count) {
      this.comments.forEach(c => {
        if (c.id === id) c.votes_count = count;
        (c.replies || []).forEach(r => {
          if (r.id === id) r.votes_count = count;
        });
      });
    },
    async sendFeedback(value, reason) {
      this.feedbackSending = true;
      try {
        const { data } = await CommunityAPI.feedback(
          this.portalSlug,
          this.articleSlug,
          { value, reason }
        );
        this.feedbackMine = data.mine;
        return true;
      } catch (e) {
        this.error = this.errorFor(e);
        return false;
      } finally {
        this.feedbackSending = false;
      }
    },
    async answerHelpful(value) {
      if (!(await this.sendFeedback(value))) return;
      this.feedbackStep = value === 'down' ? 'reason' : 'done';
    },
    async sendReason() {
      if (!this.reason.trim()) {
        this.feedbackStep = 'done';
        return;
      }
      if (await this.sendFeedback('down', this.reason)) {
        this.reason = '';
        this.feedbackStep = 'done';
      }
    },
    async forget() {
      try {
        await CommunityAPI.forget(this.portalSlug);
      } finally {
        this.viewer = { identified: false, needs: 'email', name: '' };
        await this.load();
      }
    },
  },
};
</script>

<template>
  <section
    class="border-t border-slate-100 dark:border-slate-800 pt-8"
    data-test="community"
  >
    <!-- ¿Te sirvió este artículo? (F3) -->
    <div
      class="mb-8 rounded-lg bg-slate-50 dark:bg-slate-800 p-4"
      data-test="article-feedback"
    >
      <div
        v-if="feedbackStep === 'ask'"
        class="flex flex-wrap items-center gap-3"
      >
        <span class="font-medium text-slate-800 dark:text-slate-100">
          {{ t('helpful_question') }}
        </span>
        <button
          type="button"
          :disabled="feedbackSending"
          class="rounded-md border border-solid border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
          data-test="article-feedback-up"
          @click="answerHelpful('up')"
        >
          {{ t('helpful_yes') }}
        </button>
        <button
          type="button"
          :disabled="feedbackSending"
          class="rounded-md border border-solid border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm"
          data-test="article-feedback-down"
          @click="answerHelpful('down')"
        >
          {{ t('helpful_no') }}
        </button>
      </div>
      <form
        v-else-if="feedbackStep === 'reason'"
        class="space-y-2"
        data-test="article-feedback-reason-form"
        @submit.prevent="sendReason"
      >
        <label class="block text-sm text-slate-700 dark:text-slate-200">
          {{ t('reason_label') }}
        </label>
        <textarea
          v-model="reason"
          rows="3"
          maxlength="1000"
          :placeholder="t('reason_placeholder')"
          class="w-full rounded-md border border-solid border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-sm"
          data-test="article-feedback-reason"
        />
        <button
          type="submit"
          :disabled="feedbackSending"
          class="rounded-md px-3 py-1.5 text-sm text-white font-medium disabled:opacity-50"
          :style="buttonStyle"
          :class="{ 'bg-slate-800': !accentColor }"
          data-test="article-feedback-send"
        >
          {{ t('send_reason') }}
        </button>
      </form>
      <div
        v-else
        class="flex flex-wrap items-center gap-3 text-sm text-slate-700 dark:text-slate-200"
        data-test="article-feedback-done"
      >
        <span>
          {{ feedbackMine === 'down' ? t('thanks_down') : t('thanks_up') }}
        </span>
        <button
          type="button"
          class="underline text-slate-500"
          @click="feedbackStep = 'ask'"
        >
          {{ t('change_answer') }}
        </button>
      </div>
    </div>

    <h2 class="text-xl font-semibold text-slate-900 dark:text-slate-50">
      {{ titleWithCount }}
    </h2>
    <p class="mt-1 text-sm text-slate-500 dark:text-slate-400">
      {{ t('subtitle') }}
    </p>

    <!-- Escribir -->
    <div class="mt-6">
      <CommunityIdentify
        v-if="needsLogin || needsEmail"
        :portal-slug="portalSlug"
        :t="t"
        :needs="viewer.needs"
        :login-url="loginUrl"
        :accent-color="accentColor"
        @identified="onIdentified"
      />

      <form
        v-else-if="viewer.identified"
        class="space-y-3"
        data-test="community-form"
        @submit.prevent="submitComment"
      >
        <div
          class="flex flex-wrap items-center gap-2 text-sm text-slate-500 dark:text-slate-400"
        >
          <span>{{ commentingAs }}</span>
          <button
            v-if="viewer.via === 'email'"
            type="button"
            class="underline"
            data-test="community-forget"
            @click="forget"
          >
            {{ t('change') }}
          </button>
        </div>
        <div class="flex flex-wrap gap-2" role="radiogroup">
          <label
            v-for="option in kinds"
            :key="option"
            class="cursor-pointer rounded-full border border-solid px-3 py-1 text-sm"
            :class="
              kind === option
                ? 'border-slate-800 dark:border-slate-100 text-slate-900 dark:text-slate-50 font-medium'
                : 'border-slate-200 dark:border-slate-700 text-slate-600 dark:text-slate-300'
            "
          >
            <input
              v-model="kind"
              type="radio"
              class="sr-only"
              :value="option"
              :data-test="`community-kind-${option}`"
            />
            {{ t(`kinds.${option}`) }}
          </label>
        </div>
        <textarea
          v-model="body"
          rows="4"
          :maxlength="maxBody"
          :placeholder="t('placeholder')"
          class="w-full rounded-md border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-base"
          data-test="community-body"
        />
        <div class="flex flex-wrap items-center justify-between gap-2">
          <span class="text-xs text-slate-500 dark:text-slate-400">
            {{ t('privacy') }}
          </span>
          <button
            type="submit"
            :disabled="sending"
            class="rounded-md px-4 py-2 text-sm text-white font-medium disabled:opacity-50"
            :style="buttonStyle"
            :class="{ 'bg-slate-800': !accentColor }"
            data-test="community-submit"
          >
            {{ sending ? t('sending') : t('send') }}
          </button>
        </div>
      </form>

      <p
        v-if="notice"
        class="mt-3 text-sm text-green-700 dark:text-green-300"
        data-test="community-notice"
      >
        {{ notice }}
      </p>
      <div
        v-if="supportHint"
        class="flex flex-wrap items-center gap-3 p-3 mt-3 text-sm border border-solid rounded-lg border-slate-200 text-slate-800 dark:border-slate-700 dark:text-slate-100"
        data-test="community-support-hint"
      >
        <span class="flex-1">{{ supportHintText }}</span>
        <button
          type="button"
          class="px-3 py-1.5 text-sm font-medium border border-solid rounded-lg border-slate-800 bg-slate-800 text-white dark:border-slate-100 dark:bg-slate-100 dark:text-slate-900"
          data-test="community-support-open-chat"
          @click="openSupportChat"
        >
          {{ t('support_hint_open') }}
        </button>
      </div>
      <p
        v-if="error"
        class="mt-3 text-sm text-red-600 dark:text-red-400"
        data-test="community-error"
      >
        {{ error }}
      </p>
    </div>

    <!-- Lista -->
    <div
      v-if="!loading"
      class="mt-6 divide-y divide-slate-100 dark:divide-slate-800"
    >
      <p
        v-if="!comments.length"
        class="py-4 text-sm text-slate-500 dark:text-slate-400"
        data-test="community-empty"
      >
        {{ t('empty') }}
      </p>
      <CommunityComment
        v-for="comment in comments"
        :key="comment.id"
        :comment="comment"
        :t="t"
        :locale="locale"
        :can-reply="viewer.identified"
        :my-votes="myVotes"
        @reply="openReply"
        @vote="vote"
      >
        <form
          v-if="replyTo === comment.id"
          class="mt-3 space-y-2"
          data-test="community-reply-form"
          @submit.prevent="submitReply"
        >
          <textarea
            v-model="replyBody"
            rows="3"
            :maxlength="maxBody"
            :placeholder="t('reply_placeholder')"
            class="w-full rounded-md border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-base"
            data-test="community-reply-body"
          />
          <div class="flex gap-2">
            <button
              type="submit"
              :disabled="sending"
              class="rounded-md px-3 py-1.5 text-sm text-white font-medium disabled:opacity-50"
              :style="buttonStyle"
              :class="{ 'bg-slate-800': !accentColor }"
              data-test="community-reply-submit"
            >
              {{ t('reply') }}
            </button>
            <button
              type="button"
              class="text-sm text-slate-500"
              @click="replyTo = null"
            >
              {{ t('cancel') }}
            </button>
          </div>
        </form>
      </CommunityComment>
    </div>
  </section>
</template>
