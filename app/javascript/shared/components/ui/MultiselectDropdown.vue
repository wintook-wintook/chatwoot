<script>
import Thumbnail from 'dashboard/components/widgets/Thumbnail.vue';
import MultiselectDropdownItems from 'shared/components/ui/MultiselectDropdownItems.vue';
export default {
  components: {
    Thumbnail,
    MultiselectDropdownItems,
  },
  props: {
    options: {
      type: Array,
      default: () => [],
    },
    selectedItem: {
      type: Object,
      default: () => ({}),
    },
    hasThumbnail: {
      type: Boolean,
      default: true,
    },
    multiselectorTitle: {
      type: String,
      default: '',
    },
    multiselectorPlaceholder: {
      type: String,
      default: 'None',
    },
    noSearchResult: {
      type: String,
      default: 'No results found',
    },
    inputPlaceholder: {
      type: String,
      default: 'Search',
    },
    // Más ancho que el botón, abierto hacia la izquierda: en columnas angostas (datos del contacto) los valores
    // largos no se cortan.
    wide: {
      type: Boolean,
      default: false,
    },
    // Solo muestra el valor (p. ej. el rol solo ve la conversación): no abre la lista.
    disabled: {
      type: Boolean,
      default: false,
    },
  },
  data() {
    return {
      showSearchDropdown: false,
    };
  },
  computed: {
    hasValue() {
      if (this.selectedItem && this.selectedItem.id) {
        return true;
      }
      return false;
    },
  },
  methods: {
    toggleDropdown() {
      if (this.disabled) return;
      this.showSearchDropdown = !this.showSearchDropdown;
      // Si abre cerca del final de una columna con scroll, se recorre para que se vea completo.
      if (this.showSearchDropdown) {
        this.$nextTick(() =>
          this.$refs.pane?.scrollIntoView?.({ block: 'nearest' })
        );
      }
    },

    onCloseDropdown() {
      this.showSearchDropdown = false;
    },

    onClickSelectItem(value) {
      this.$emit('click', value);
      this.onCloseDropdown();
    },
  },
};
</script>

<template>
  <div
    v-on-clickaway="onCloseDropdown"
    class="relative w-full mb-2"
    @keyup.esc="onCloseDropdown"
  >
    <woot-button
      variant="hollow"
      color-scheme="secondary"
      class="w-full border border-solid border-slate-100 dark:border-slate-700 px-2 hover:border-slate-75 dark:hover:border-slate-600"
      :is-disabled="disabled"
      @click="toggleDropdown"
    >
      <div class="flex gap-1">
        <Thumbnail
          v-if="hasValue && hasThumbnail"
          :src="selectedItem.thumbnail"
          size="24px"
          :status="selectedItem.availability_status"
          :username="selectedItem.name"
        />
        <div class="flex justify-between w-full min-w-0 items-center">
          <h4
            v-if="!hasValue"
            class="text-ellipsis text-sm text-slate-800 dark:text-slate-100"
          >
            {{ multiselectorPlaceholder }}
          </h4>
          <h4
            v-else
            class="items-center leading-tight overflow-hidden whitespace-nowrap text-ellipsis text-sm text-slate-800 dark:text-slate-100"
            :title="selectedItem.name"
          >
            {{ selectedItem.name }}
          </h4>
          <i
            v-if="!disabled"
            class="icon text-slate-600 mr-1"
            :class="showSearchDropdown ? 'ion-chevron-up' : 'ion-chevron-down'"
          />
        </div>
      </div>
    </woot-button>
    <div
      ref="pane"
      :class="{
        'dropdown-pane--open': showSearchDropdown,
        'dropdown-pane--wide': wide,
      }"
      class="dropdown-pane"
    >
      <div class="flex justify-between items-center mb-1">
        <h4
          class="text-sm text-slate-800 dark:text-slate-100 m-0 overflow-hidden whitespace-nowrap text-ellipsis"
        >
          {{ multiselectorTitle }}
        </h4>
        <woot-button
          icon="dismiss"
          size="tiny"
          color-scheme="secondary"
          variant="clear"
          @click="onCloseDropdown"
        />
      </div>
      <MultiselectDropdownItems
        v-if="showSearchDropdown"
        :options="options"
        :selected-items="[selectedItem]"
        :has-thumbnail="hasThumbnail"
        :input-placeholder="inputPlaceholder"
        :no-search-result="noSearchResult"
        @click="onClickSelectItem"
      />
    </div>
  </div>
</template>

<style lang="scss" scoped>
.dropdown-pane {
  @apply box-border top-[2.625rem] w-full;
}

.dropdown-pane--wide {
  @apply w-auto min-w-full max-w-[18rem] ltr:left-auto ltr:right-0 rtl:right-auto rtl:left-0;
  width: max-content;
}
</style>
