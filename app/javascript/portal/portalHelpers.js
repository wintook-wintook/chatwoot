import slugifyWithCounter from '@sindresorhus/slugify';
import Vue from 'vue';

import PublicArticleSearch from './components/PublicArticleSearch.vue';
import TableOfContents from './components/TableOfContents.vue';
import PortalCommunity from './components/PortalCommunity.vue';
import PortalChat from './components/PortalChat.vue';
import { initializeTheme } from './portalThemeHelper.js';
import { directive as onClickaway } from 'vue-clickaway';

export const getHeadingsfromTheArticle = () => {
  const rows = [];
  const articleElement = document.getElementById('cw-article-content');
  articleElement.querySelectorAll('h1, h2, h3').forEach(element => {
    const slug = slugifyWithCounter(element.innerText);
    element.id = slug;
    element.className = 'scroll-mt-24 heading';
    element.innerHTML += `<a class="permalink text-slate-600 ml-3" href="#${slug}" title="${element.innerText}" data-turbolinks="false">#</a>`;
    rows.push({
      slug,
      title: element.innerText,
      tag: element.tagName.toLowerCase(),
    });
  });
  return rows;
};

export const openExternalLinksInNewTab = () => {
  const { customDomain, hostURL } = window.portalConfig;
  const isSameHost =
    window.location.href.includes(customDomain) ||
    window.location.href.includes(hostURL);

  // Modify external links only on articles page
  const isOnArticlePage =
    isSameHost && document.querySelector('#cw-article-content') !== null;

  document.addEventListener('click', event => {
    if (!isOnArticlePage) return;

    // Some of the links come wrapped in strong tag through prosemirror

    const isTagAnchor = event.target.tagName === 'A';
    const isParentTagAnchor =
      event.target.tagName === 'STRONG' &&
      event.target.parentNode.tagName === 'A';

    if (isTagAnchor || isParentTagAnchor) {
      const link = isTagAnchor ? event.target : event.target.parentNode;

      const isInternalLink =
        link.hostname === window.location.hostname ||
        link.href.includes(customDomain) ||
        link.href.includes(hostURL);

      if (!isInternalLink) {
        link.target = '_blank';
        link.rel = 'noopener noreferrer'; // Security and performance benefits
        // Prevent default if you want to stop the link from opening in the current tab
        event.stopPropagation();
      }
    }
  });
};

export const InitializationHelpers = {
  navigateToLocalePage: () => {
    const allLocaleSwitcher = document.querySelector('.locale-switcher');

    if (!allLocaleSwitcher) {
      return false;
    }

    const { portalSlug } = allLocaleSwitcher.dataset;
    allLocaleSwitcher.addEventListener('change', event => {
      window.location = `/hc/${portalSlug}/${event.target.value}/`;
    });
    return false;
  },

  initializeSearch: () => {
    const isSearchContainerAvailable = document.querySelector('#search-wrap');
    if (isSearchContainerAvailable) {
      new Vue({
        components: { PublicArticleSearch },
        directives: {
          'on-clickaway': onClickaway,
        },
        template: '<PublicArticleSearch />',
      }).$mount('#search-wrap');
    }
  },

  initializeTableOfContents: () => {
    const isOnArticlePage = document.querySelector('#cw-hc-toc');
    if (isOnArticlePage) {
      new Vue({
        components: { TableOfContents },
        data: { rows: getHeadingsfromTheArticle() },
        template: '<table-of-contents :rows="rows" />',
      }).$mount('#cw-hc-toc');
    }
  },

  // Centro de ayuda · Comunidad (F1): solo existe el contenedor si el portal la prendió.
  initializeCommunity: () => {
    const element = document.querySelector('#cw-hc-community');
    if (!element) return;
    const { portalSlug, articleSlug, locale, translations } = element.dataset;
    let parsed = {};
    try {
      parsed = JSON.parse(translations || '{}');
    } catch (e) {
      parsed = {};
    }
    new Vue({
      render: h =>
        h(PortalCommunity, {
          props: {
            portalSlug,
            articleSlug,
            locale: locale || 'es',
            translations: parsed,
            accentColor: window.portalConfig.portalColor || '',
          },
        }),
    }).$mount(element);
  },

  // Centro de ayuda · Comunidad (F5): el contenedor solo existe si el portal prendió el chat. «Artículo | Pregúntale»
  // en la barra alterna entre el contenido de la página y el chat, en el mismo lugar y del mismo ancho. #preguntale
  // en la dirección abre directo el chat; al volver, la página regresa a donde estaba.
  initializeChat: () => {
    const element = document.querySelector('#cw-hc-chat');
    const read = document.querySelector('#cw-hc-read');
    const chatPage = document.querySelector('#cw-hc-chat-page');
    const main = document.querySelector('#portal main');
    const footer = document.querySelector('#cw-hc-footer');
    const buttons = document.querySelectorAll('#cw-hc-mode [data-hc-mode]');
    if (!element || !read || !chatPage) return;
    const { portalSlug, articleSlug, hasWidget, translations } =
      element.dataset;
    let parsed = {};
    try {
      parsed = JSON.parse(translations || '{}');
    } catch (e) {
      parsed = {};
    }
    const accent = window.portalConfig.portalColor || '#1f93ff';
    const state = Vue.observable({ active: false });
    let readScroll = 0;

    const paint = mode => {
      buttons.forEach(button => {
        const on = button.dataset.hcMode === mode;
        button.setAttribute('aria-pressed', on ? 'true' : 'false');
        button.style.backgroundColor = on ? accent : '';
        button.style.color = on ? '#fff' : '';
      });
    };
    const setMode = mode => {
      const chat = mode === 'chat';
      if (chat === state.active) return;
      if (chat) readScroll = window.scrollY;
      read.classList.toggle('hidden', chat);
      chatPage.classList.toggle('hidden', !chat);
      chatPage.classList.toggle('flex', chat);
      // En el chat la página mide lo que la pantalla: solo se desplaza la conversación
      if (footer) footer.classList.toggle('hidden', chat);
      if (main) {
        main.classList.toggle('min-h-screen', !chat);
        main.classList.toggle('h-screen', chat);
        main.classList.toggle('overflow-hidden', chat);
        main.style.height = chat ? '100dvh' : '';
      }
      state.active = chat;
      paint(mode);
      const { pathname, search, hash } = window.location;
      // La plática abierta va en la dirección: #preguntale-123 (PortalChat.vue)
      const chatHash = hash.startsWith('#preguntale') ? hash : '#preguntale';
      window.history.replaceState(
        window.history.state,
        '',
        `${pathname}${search}${chat ? chatHash : ''}`
      );
      window.scrollTo(0, chat ? 0 : readScroll);
    };
    buttons.forEach(button =>
      button.addEventListener('click', () => setMode(button.dataset.hcMode))
    );
    paint('read');

    new Vue({
      render: h =>
        h(PortalChat, {
          props: {
            portalSlug,
            articleSlug: articleSlug || '',
            translations: parsed,
            hasWidget: hasWidget === 'true',
            accentColor: window.portalConfig.portalColor || '',
            active: state.active,
          },
        }),
    }).$mount(element);
    if (window.location.hash.startsWith('#preguntale')) setMode('chat');
    // Del foro al chat (docs/foro_a_chat_soporte_plan.md F1): un comentario con problema de cuenta abre el chat.
    window.addEventListener('hc:ask', () => setMode('chat'));
  },

  appendPlainParamToURLs: () => {
    document.getElementsByTagName('a').forEach(aTagElement => {
      if (aTagElement.href && aTagElement.href.includes('/hc/')) {
        const url = new URL(aTagElement.href);
        url.searchParams.set('show_plain_layout', 'true');

        aTagElement.setAttribute('href', url);
      }
    });
  },

  initializeThemesInPortal: initializeTheme,

  initialize: () => {
    openExternalLinksInNewTab();
    InitializationHelpers.initializeCommunity();
    InitializationHelpers.initializeChat();
    if (window.portalConfig.isPlainLayoutEnabled === 'true') {
      InitializationHelpers.appendPlainParamToURLs();
    } else {
      InitializationHelpers.initializeThemesInPortal();
      InitializationHelpers.navigateToLocalePage();
      InitializationHelpers.initializeSearch();
      InitializationHelpers.initializeTableOfContents();
    }
  },

  onLoad: () => {
    InitializationHelpers.initialize();
    if (window.location.hash) {
      if ('scrollRestoration' in window.history) {
        window.history.scrollRestoration = 'manual';
      }

      const a = document.createElement('a');
      a.href = window.location.hash;
      a['data-turbolinks'] = false;
      a.click();
    }
  },
};
