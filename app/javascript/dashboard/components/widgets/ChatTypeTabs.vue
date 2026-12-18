<script setup>
import { computed, ref } from 'vue';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import wootConstants from 'dashboard/constants/globals';

const props = defineProps({
  items: {
    type: Array,
    default: () => [],
  },
  activeTab: {
    type: String,
    default: wootConstants.ASSIGNEE_TYPE.ME,
  },
});

const emit = defineEmits(['chatTabChange']);

// 2026-12-18: una pestaña puede traer `options` (p. ej. «No asignadas» › Sin asignar / En campaña): al hacerle clic se
// abre un menú con cada vista y su número.
const menuIndex = ref(-1);
const menuLeft = ref(0);
const root = ref(null);

const activeTabIndex = computed(() => {
  return props.items.findIndex(item => item.key === props.activeTab);
});

const menuItem = computed(() => props.items[menuIndex.value] || null);

const openMenu = index => {
  const tabs = root.value ? root.value.querySelectorAll('.tabs-title') : [];
  menuLeft.value = tabs[index] ? tabs[index].offsetLeft : 0;
  menuIndex.value = index;
};

const closeMenu = () => {
  menuIndex.value = -1;
};

const onTabChange = selectedTabIndex => {
  if (selectedTabIndex >= 0 && selectedTabIndex < props.items.length) {
    const selectedItem = props.items[selectedTabIndex];
    if (selectedItem.options && selectedItem.options.length) {
      if (menuIndex.value === selectedTabIndex) closeMenu();
      else openMenu(selectedTabIndex);
    }
    if (selectedItem.key !== props.activeTab) {
      emit('chatTabChange', selectedItem.key);
    }
  }
};

const pick = option => {
  closeMenu();
  if (option.key !== props.activeTab) emit('chatTabChange', option.key);
};

const keyboardEvents = {
  'Alt+KeyN': {
    action: () => {
      closeMenu();
      if (props.activeTab === wootConstants.ASSIGNEE_TYPE.ALL) {
        onTabChange(0);
      } else {
        const nextIndex = (activeTabIndex.value + 1) % props.items.length;
        onTabChange(nextIndex);
        closeMenu();
      }
    },
  },
};

useKeyboardEvents(keyboardEvents);
</script>

<template>
  <div ref="root" class="relative">
    <woot-tabs
      :index="activeTabIndex"
      class="w-full px-4 py-0 tab--chat-type"
      @change="onTabChange"
    >
      <woot-tabs-item
        v-for="item in items"
        :key="item.key"
        :name="
          item.options && item.options.length ? `${item.name} ▾` : item.name
        "
        :count="item.count"
      />
    </woot-tabs>
    <div
      v-if="menuItem"
      v-on-clickaway="closeMenu"
      class="absolute z-30 py-1 bg-white border rounded-md shadow-lg top-full min-w-[11rem] border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      :style="{ left: `${menuLeft + 16}px` }"
      data-test="chat-tab-menu"
    >
      <button
        v-for="option in menuItem.options"
        :key="option.key"
        type="button"
        class="flex items-center justify-between w-full gap-3 px-3 py-1.5 text-sm text-left hover:bg-slate-50 dark:hover:bg-slate-700"
        :class="
          option.key === activeTab
            ? 'font-medium text-woot-600'
            : 'text-slate-700 dark:text-slate-100'
        "
        :data-test="`chat-tab-option-${option.key}`"
        @click="pick(option)"
      >
        <span>{{ option.name }}</span>
        <span class="text-xs text-slate-500">{{ option.count }}</span>
      </button>
    </div>
  </div>
</template>

<style scoped lang="scss">
.tab--chat-type {
  ::v-deep {
    .tabs {
      @apply p-0;
    }
  }
}
</style>
