<script>
// Centro de ayuda · Comunidad (F1): un comentario con su tipo, autor, fecha y respuestas.
const KIND_CLASSES = {
  opinion: 'bg-slate-100 text-slate-700 dark:bg-slate-800 dark:text-slate-200',
  suggestion:
    'bg-yellow-100 text-slate-800 dark:bg-yellow-800 dark:text-slate-50',
  solution: 'bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-100',
  question: 'bg-woot-50 text-woot-700 dark:bg-woot-800 dark:text-woot-50',
};

export default {
  name: 'CommunityComment',
  props: {
    comment: { type: Object, required: true },
    t: { type: Function, required: true },
    locale: { type: String, default: 'es' },
    canReply: { type: Boolean, default: false },
    isReply: { type: Boolean, default: false },
    myVotes: { type: Array, default: () => [] },
  },
  computed: {
    kindLabel() {
      return this.t(`kinds.${this.comment.kind}`);
    },
    kindClass() {
      return KIND_CLASSES[this.comment.kind] || KIND_CLASSES.opinion;
    },
    isPending() {
      return this.comment.status === 'pending';
    },
    date() {
      const when = new Date(this.comment.created_at * 1000);
      try {
        return when.toLocaleDateString(this.locale.replace('_', '-'), {
          day: 'numeric',
          month: 'short',
          year: 'numeric',
        });
      } catch (e) {
        return when.toLocaleDateString();
      }
    },
    voted() {
      return this.myVotes.includes(this.comment.id);
    },
    canVote() {
      return this.comment.status === 'approved' && !this.comment.mine;
    },
    replies() {
      return this.comment.replies || [];
    },
  },
};
</script>

<template>
  <div
    class="py-4"
    :class="{
      'pl-4 border-l-2 border-slate-100 dark:border-slate-800': isReply,
      'opacity-70': isPending,
    }"
    :data-test="`community-comment-${comment.id}`"
  >
    <div class="flex flex-wrap items-center gap-2 text-sm">
      <span
        v-if="comment.solution"
        class="px-2 py-0.5 rounded-full text-xs font-semibold bg-green-600 text-white"
      >
        {{ t('solution_badge') }}
      </span>
      <span
        v-else-if="!isReply"
        class="px-2 py-0.5 rounded-full text-xs font-medium"
        :class="kindClass"
      >
        {{ kindLabel }}
      </span>
      <span class="font-medium text-slate-800 dark:text-slate-100">
        {{ comment.author }}
      </span>
      <span class="text-slate-500 dark:text-slate-400">{{ date }}</span>
      <span
        v-if="isPending"
        class="text-xs italic text-slate-500 dark:text-slate-400"
        data-test="community-pending"
      >
        {{ t('pending') }}
      </span>
    </div>
    <p class="mt-2 text-base text-slate-700 dark:text-slate-200 break-words">
      <span class="whitespace-pre-line">{{ comment.body }}</span>
    </p>
    <div class="flex items-center gap-4 mt-1 text-sm">
      <button
        v-if="canVote"
        type="button"
        class="flex items-center gap-1 rounded-full px-2 py-0.5 border border-solid"
        :class="
          voted
            ? 'border-slate-800 dark:border-slate-100 text-slate-900 dark:text-slate-50 font-medium'
            : 'border-slate-200 dark:border-slate-700 text-slate-500 hover:text-slate-800 dark:hover:text-slate-100'
        "
        :aria-pressed="voted ? 'true' : 'false'"
        :title="t('like')"
        :data-test="`community-vote-${comment.id}`"
        @click="$emit('vote', comment)"
      >
        <span aria-hidden="true">{{ t('like_icon') }}</span>
        <span>{{ comment.votes_count }}</span>
      </button>
      <span
        v-else-if="comment.votes_count"
        class="text-slate-500 dark:text-slate-400"
      >
        {{ t('like_icon') }} {{ comment.votes_count }}
      </span>
      <button
        v-if="canReply && !isPending"
        type="button"
        class="text-slate-500 hover:text-slate-800 dark:hover:text-slate-100"
        data-test="community-reply"
        @click="$emit('reply', comment)"
      >
        {{ t('reply') }}
      </button>
    </div>
    <slot />
    <div v-if="replies.length" class="mt-2">
      <CommunityComment
        v-for="reply in replies"
        :key="reply.id"
        :comment="reply"
        :t="t"
        :locale="locale"
        :my-votes="myVotes"
        is-reply
        @vote="$emit('vote', $event)"
      />
    </div>
  </div>
</template>
