<!--
  Mi capacitación › Novedades (2026-12-16). No es otra lista: son las lecciones y pasos de la capacitación que traen
  news: (Academy::News), agrupados por versión (la fecha de la entrega). «Sin ver» / «Todas», «Llévame» (la pantalla),
  «Aprender» (la lección o el paso) y «Ya lo vi». Las correcciones de cada versión solo llegan al Administrador
  (el servidor no las manda a los demás) y van cerradas al final de su versión.
-->
<script>
import {
  newsItems,
  newsVersions,
} from 'dashboard/views/academy/academyHelpers';

export default {
  name: 'AcademyNews',
  props: {
    news: { type: Object, default: () => ({}) },
    busy: { type: String, default: null },
  },
  emits: ['learn', 'go', 'seen', 'seenAll'],
  data() {
    return {
      filter: (this.news && this.news.pending) > 0 ? 'unseen' : 'all',
      openCorrections: {},
    };
  },
  computed: {
    versions() {
      return newsVersions(this.news, this.filter);
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`ACADEMY.NEWS.${key}`, params);
    },
    itemsOf(version) {
      return newsItems(version, this.filter);
    },
    toggleCorrections(version) {
      this.openCorrections = {
        ...this.openCorrections,
        [version]: !this.openCorrections[version],
      };
    },
    // La fecha en el idioma de Kontrolya (no el del navegador).
    dateOf(version) {
      const locale = (this.$i18n && this.$i18n.locale) || 'es';
      return new Date(`${version.date}T12:00:00`).toLocaleDateString(
        locale.startsWith('es') ? 'es-MX' : locale,
        { day: 'numeric', month: 'long', year: 'numeric' }
      );
    },
  },
};
</script>

<template>
  <div>
    <div class="flex flex-wrap items-center justify-between gap-3 mb-4">
      <div class="flex gap-2">
        <button
          v-for="option in ['unseen', 'all']"
          :key="option"
          type="button"
          class="px-3 py-1 text-sm border rounded-full"
          :class="
            filter === option
              ? 'bg-woot-50 border-woot-200 text-woot-700 dark:bg-woot-900/40 dark:border-woot-700 dark:text-woot-200'
              : 'border-slate-100 text-slate-600 dark:border-slate-700 dark:text-slate-300'
          "
          @click="filter = option"
        >
          {{
            option === 'unseen'
              ? t('FILTER_UNSEEN', { n: news.pending || 0 })
              : t('FILTER_ALL')
          }}
        </button>
      </div>
      <woot-button
        v-if="news.pending"
        size="small"
        variant="clear"
        :is-loading="busy === 'news/all'"
        @click="$emit('seenAll')"
      >
        {{ t('SEEN_ALL') }}
      </woot-button>
    </div>

    <p v-if="!versions.length" class="text-sm text-slate-500">
      {{ filter === 'unseen' ? t('EMPTY_UNSEEN') : t('EMPTY') }}
    </p>

    <section
      v-for="version in versions"
      :key="version.version"
      class="mb-5 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <header class="px-4 py-3 border-b border-slate-50 dark:border-slate-700">
        <h2
          class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('VERSION', { version: version.version }) }}
          <span class="ml-1 text-sm font-normal text-slate-500">
            · {{ dateOf(version) }}
          </span>
        </h2>
        <p
          v-if="version.summary"
          class="m-0 mt-0.5 text-sm text-slate-600 dark:text-slate-300"
        >
          {{ version.summary }}
        </p>
      </header>
      <ol class="px-4 m-0 list-none">
        <li
          v-for="item in itemsOf(version)"
          :key="item.key"
          class="flex gap-3 py-3 border-b last:border-b-0 border-slate-50 dark:border-slate-700"
        >
          <fluent-icon
            :icon="item.seen ? 'checkmark-circle' : 'megaphone'"
            size="18"
            class="mt-0.5 flex-shrink-0"
            :class="item.seen ? 'text-green-600' : 'text-woot-500'"
          />
          <div class="flex-1 min-w-0">
            <p class="m-0 text-xs uppercase text-slate-400">
              <span
                class="px-1.5 py-0.5 mr-1 rounded normal-case"
                :class="
                  item.kind === 'new'
                    ? 'bg-green-50 text-green-700 dark:bg-green-900/30 dark:text-green-300'
                    : 'bg-amber-50 text-amber-700 dark:bg-amber-900/30 dark:text-amber-300'
                "
              >
                {{ t(`KIND.${item.kind}`) }}
              </span>
              {{ item.module_title }}
              <span v-if="item.important" class="normal-case text-woot-600">
                · {{ t('IMPORTANT') }}
              </span>
            </p>
            <p class="m-0 font-medium text-slate-800 dark:text-slate-100">
              {{ item.title }}
            </p>
            <p class="m-0 mt-0.5 text-sm text-slate-600 dark:text-slate-300">
              {{ item.text }}
            </p>
            <div class="flex flex-wrap gap-2 mt-2">
              <woot-button
                v-if="item.path"
                size="small"
                @click="$emit('go', item)"
              >
                {{ t('GO') }}
              </woot-button>
              <woot-button
                size="small"
                variant="smooth"
                :is-loading="busy === item.key"
                @click="$emit('learn', item)"
              >
                {{ t('LEARN') }}
              </woot-button>
              <woot-button
                v-if="!item.seen"
                size="small"
                variant="clear"
                color-scheme="secondary"
                :is-loading="busy === item.key"
                @click="$emit('seen', item)"
              >
                {{ t('SEEN') }}
              </woot-button>
              <span
                v-else
                class="self-center text-xs text-green-700 dark:text-green-300"
              >
                {{ t('ALREADY_SEEN') }}
              </span>
            </div>
          </div>
        </li>
      </ol>
      <!-- Correcciones: solo el Administrador (el servidor no las manda a los demás) -->
      <div
        v-if="version.corrections && version.corrections.length"
        class="px-4 py-3 border-t border-slate-50 dark:border-slate-700"
      >
        <button
          type="button"
          class="flex items-center gap-1 text-sm font-medium text-slate-600 dark:text-slate-300"
          @click="toggleCorrections(version.version)"
        >
          <fluent-icon
            :icon="
              openCorrections[version.version]
                ? 'chevron-down'
                : 'chevron-right'
            "
            size="14"
          />
          {{ t('CORRECTIONS', { n: version.corrections.length }) }}
          <span class="text-xs font-normal text-slate-400">
            · {{ t('ADMIN_ONLY') }}
          </span>
        </button>
        <ul
          v-if="openCorrections[version.version]"
          class="pl-5 mt-2 mb-0 text-sm list-disc text-slate-600 dark:text-slate-300"
        >
          <li v-for="(text, index) in version.corrections" :key="index">
            {{ text }}
          </li>
        </ul>
      </div>
    </section>
  </div>
</template>
