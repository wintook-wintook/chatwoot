<script>
import KanbanConversationCard from './KanbanConversationCard.vue';

export default {
  name: 'KanbanColumn',

  components: {
    KanbanConversationCard,
  },

  props: {
    typeProcess: {
      type: Object,
      required: true,
    },
    processId: {
      type: [String, Number],
      required: true,
    },
    labelFilter: {
      type: String,
      default: null,
    },
    assigneeFilter: {
      type: String,
      default: 'me',
    },
    teamId: {
      type: [String, Number],
      default: 0,
    },
    foldersId: {
      type: [String, Number],
      default: 0,
    },
    conversationType: {
      type: String,
      default: '',
    },
    // Embudo de contactos — en Convertido/Descartado, solo lo que llegó en estos días (0 = todo, -1 = hoy)
    closedDays: {
      type: Number,
      default: 30,
    },
  },

  data() {
    return {
      loading: false,
      error: null,
      columnConversations: [],
      lastLoadTime: null,
      draggingConversation: null,
      isDragOver: false,
      olderCount: 0,
      showOlder: false,
    };
  },

  computed: {
    isClosedColumn() {
      return ['converted', 'discarded'].includes(this.typeProcess.stage_kind);
    },
    limitsByDays() {
      return this.isClosedColumn && this.closedDays !== 0 && !this.showOlder;
    },
  },

  watch: {
    closedDays() {
      this.showOlder = false;
      this.loadConversations();
    },
  },

  async mounted() {
    // Delay diferente para cada columna para evitar conflictos
    const columnDelays = {
      9: 0, // Nuevo - carga inmediatamente
      10: 300, // En Progreso - 300ms después
      11: 600, // Esperando Cliente - 600ms después
      12: 900, // Resuelto - 900ms después
    };

    const delay = columnDelays[this.typeProcess.id] || 0;

    setTimeout(async () => {
      await this.loadConversations();
    }, delay);
  },

  methods: {
    // === CARGA DE CONVERSACIONES ===
    async loadConversations() {
      this.loading = true;
      this.error = null;
      this.lastLoadTime = new Date().toLocaleTimeString();

      try {
        // Construir filtros
        const filters = {
          kanban_type_process_id: this.processId,
          kanban_process_id: this.typeProcess.id,
        };
        if (this.limitsByDays && this.closedDays === -1) {
          // «Hoy»: desde la medianoche de quien lo ve (su hora).
          const midnight = new Date();
          midnight.setHours(0, 0, 0, 0);
          filters.closed_since = midnight.toISOString();
        } else if (this.limitsByDays) filters.closed_days = this.closedDays;

        // Agregar assignee si no es 'all'
        if (this.assigneeFilter && this.assigneeFilter !== 'all') {
          if (this.assigneeFilter === 'me') {
            const currentUser = await this.$store.getters.getCurrentUser;
            if (currentUser && currentUser.id) {
              filters.assignee_id = currentUser.id;
            }
          } else {
            filters.assignee_id = this.assigneeFilter;
          }
        }

        // Obtener datos directamente del dispatch
        const dispatchResult = await this.$store.dispatch(
          'kanbanConversations/filterByBothKanban',
          filters
        );

        // Extraer conversaciones usando función auxiliar
        const conversations =
          this.extractConversationsFromResponse(dispatchResult);

        // Asignar directamente
        this.columnConversations = [...conversations];
        const meta =
          dispatchResult && dispatchResult.data && dispatchResult.data.meta;
        this.olderCount = this.limitsByDays && meta ? meta.older_count || 0 : 0;
      } catch (error) {
        this.error = error.message || 'Error al cargar conversaciones';
      } finally {
        this.loading = false;
      }
    },

    // Función auxiliar en el componente
    extractConversationsFromResponse(response) {
      if (
        response &&
        response.data &&
        response.data.data &&
        Array.isArray(response.data.data)
      ) {
        return response.data.data;
      }
      if (response && response.data && Array.isArray(response.data)) {
        return response.data;
      }
      if (response && Array.isArray(response)) {
        return response;
      }
      return [];
    },

    toggleOlder() {
      this.showOlder = !this.showOlder;
      this.loadConversations();
    },

    async refreshConversations() {
      await this.loadConversations();
    },

    // === DRAG & DROP HANDLERS ===
    onCardDragStart(conversation) {
      this.draggingConversation = conversation.id;

      // Emitir al componente padre (KanbanBoard)
      this.$emit('dragStart', conversation, this.typeProcess);
    },

    onCardDragEnd() {
      this.draggingConversation = null;
    },

    onDragEnter(event) {
      event.preventDefault();
      this.isDragOver = true;
    },

    onDragLeave(event) {
      // Solo quitar el highlight si realmente salimos de la columna
      if (!this.$el.contains(event.relatedTarget)) {
        this.isDragOver = false;
      }
    },

    onDragOver(event) {
      event.preventDefault();
      event.dataTransfer.dropEffect = 'move';
      this.isDragOver = true;
    },

    async onDrop(event) {
      event.preventDefault();
      this.isDragOver = false;

      try {
        const dragDataStr = event.dataTransfer.getData('application/json');
        if (!dragDataStr) {
          return;
        }

        const dragData = JSON.parse(dragDataStr);

        // No hacer nada si se suelta en la misma columna
        if (dragData.sourceColumnId === this.typeProcess.id) {
          return;
        }

        // Mover la conversación
        await this.moveConversationDirect(dragData.conversation);
      } catch (error) {
        this.error = 'Error al mover la conversación';
      }
    },

    async updateConversationKanbanInfo(conversation, targetProcessId) {
      const ConversationAPI = (await import('dashboard/api/conversations'))
        .default;
      await ConversationAPI.updateKanbanProcess(conversation.id, {
        kanban_type_process_id: this.processId,
        kanban_process_id: targetProcessId,
      });
      conversation.kanban_type_process_id = this.processId;
      conversation.kanban_process_id = targetProcessId;
      return true;
    },

    async moveConversationDirect(conversation) {
      const exists = this.columnConversations.find(
        conv => conv.id === conversation.id
      );
      if (exists) return;

      try {
        await this.updateConversationKanbanInfo(
          conversation,
          this.typeProcess.id
        );
        this.$toast?.success?.('Conversación movida exitosamente');
      } catch (dbError) {
        this.$toast?.error?.('Error al mover la conversación');
        this.error = 'Error al actualizar la conversación en la base de datos';
        return;
      }

      this.columnConversations.push({ ...conversation });
      this.$nextTick(() => {
        this.removeFromOtherColumns(conversation.id);
      });
    },

    removeFromOtherColumns(conversationId) {
      // Buscar todas las instancias de KanbanColumn en el DOM
      const allColumns = this.$parent.$children.filter(
        child =>
          child.$options.name === 'KanbanColumn' &&
          child.typeProcess.id !== this.typeProcess.id
      );

      allColumns.forEach(column => {
        const index = column.columnConversations.findIndex(
          conv => conv.id === conversationId
        );
        if (index !== -1) {
          column.columnConversations.splice(index, 1);
        }
      });
    },

    // === MÉTODOS PÚBLICOS ===
    removeConversation(conversationId) {
      const index = this.columnConversations.findIndex(
        conv => conv.id === conversationId
      );
      if (index !== -1) {
        this.columnConversations.splice(index, 1);
        return true;
      }
      return false;
    },

    // === UTILITIES ===
    formatDate(timestamp) {
      if (!timestamp) return 'Sin fecha';
      const date = new Date(timestamp * 1000);
      return date.toLocaleDateString() + ' ' + date.toLocaleTimeString();
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col w-80 bg-slate-100 dark:bg-slate-800 rounded-lg kanban-column"
    :class="{ 'bg-woot-50 border-2 border-woot-400 border-dashed': isDragOver }"
    @dragover="onDragOver"
    @drop="onDrop"
    @dragenter="onDragEnter"
    @dragleave="onDragLeave"
  >
    <!-- Column Header -->
    <div
      class="flex items-center justify-between p-4 border-b border-slate-200 dark:border-slate-700"
    >
      <div>
        <h3 class="font-medium text-slate-900 dark:text-slate-100">
          {{ typeProcess.type_process_name }}
        </h3>
        <p class="text-sm text-slate-500 dark:text-slate-400">
          <span v-if="loading">{{ $t('KANBAN.UI.LOADING') }}</span>
          <span v-else-if="error" class="text-red-500">{{
            $t('KANBAN.UI.ERROR')
          }}</span>
          <span v-else
            >{{ columnConversations.length }}
            {{ $t('KANBAN.BOARD.CONVERSATION') }}</span
          >
        </p>
      </div>
      <div class="flex items-center space-x-1">
        <!-- Botón de refresh -->
        <button
          class="p-1 text-slate-400 hover:text-slate-600 dark:hover:text-slate-300 transition-colors"
          :disabled="loading"
          :title="$t('KANBAN.BOARD.UPDATING_CONVERSATIONS')"
          @click="refreshConversations"
        >
          <i
            class="icon icon--font fluent-icon-arrow-clockwise"
            :class="{ 'animate-spin': loading }"
          />
        </button>

        <span
          v-if="typeProcess.default"
          class="px-2 py-1 text-xs bg-green-100 text-green-800 rounded dark:bg-green-900 dark:text-green-300"
        >
          {{ $t('KANBAN.UI.DEFAULT') }}
        </span>
        <span
          v-if="typeProcess.is_system"
          class="px-2 py-1 text-xs bg-blue-100 text-blue-800 rounded dark:bg-blue-900 dark:text-blue-300"
        >
          {{ $t('KANBAN.UI.SYSTEM') }}
        </span>
      </div>
    </div>

    <!-- Column Content -->
    <div class="flex-1 p-4 space-y-3 overflow-y-auto">
      <!-- Loading State -->
      <div v-if="loading" class="text-center py-8">
        <div class="spinner mx-auto mb-2" />
        <p class="text-slate-500 dark:text-slate-400">
          <!-- Cargando conversaciones... -->
          {{ $t('KANBAN.BOARD.LOADING_CONVERSATIONS') }}
        </p>
      </div>

      <!-- Error State -->
      <div v-else-if="error" class="text-center py-8">
        <div class="text-4xl mb-2">{{ '⚠️' }}</div>
        <p class="text-red-500 mb-2 text-sm">{{ error }}</p>
        <button
          class="px-3 py-1 text-sm bg-red-100 text-red-700 rounded hover:bg-red-200 transition-colors"
          @click="refreshConversations"
        >
          <!-- Reintentar -->
          {{ $t('KANBAN.BOARD.RETRY') }}
        </button>
      </div>

      <!-- Empty State -->
      <div
        v-else-if="columnConversations.length === 0"
        class="text-center py-8"
      >
        <div class="text-4xl mb-2">{{ '📋' }}</div>
        <p class="text-slate-500 dark:text-slate-400 mb-1">
          <!-- No hay conversaciones en esta etapa -->
          {{ $t('KANBAN.BOARD.NO_CONVERSATIONS') }}
        </p>
        <p class="text-xs text-slate-400">
          <!-- Arrastra conversaciones aquí -->
          {{ $t('KANBAN.BOARD.DRAG_CONVERSATIONS') }}
        </p>
      </div>

      <!-- Conversations List -->
      <div v-else class="space-y-3">
        <KanbanConversationCard
          v-for="conversation in columnConversations"
          :key="`${typeProcess.id}-${conversation.id}`"
          :conversation="conversation"
          :column-id="typeProcess.id"
          :active-label="labelFilter"
          :team-id="teamId"
          :folders-id="foldersId"
          :conversation-type="conversationType"
          @drag-start="onCardDragStart"
          @drag-end="onCardDragEnd"
        />
      </div>

      <!-- Embudo de contactos — lo que quedó fuera de los días elegidos, a un clic -->
      <button
        v-if="!loading && (olderCount > 0 || showOlder)"
        type="button"
        class="w-full py-1 text-xs text-center text-woot-600 dark:text-woot-300 hover:underline"
        @click="toggleOlder"
      >
        {{
          showOlder
            ? closedDays === -1
              ? $t('KANBAN.FUNNEL.CLOSED.ONLY_TODAY')
              : $t('KANBAN.FUNNEL.CLOSED.ONLY_RECENT', { days: closedDays })
            : $t('KANBAN.FUNNEL.CLOSED.OLDER', { count: olderCount })
        }}
      </button>

      <!-- Refresh Button -->
      <button
        class="w-full p-3 text-sm text-slate-600 border-2 border-dashed rounded-lg border-slate-300 dark:border-slate-600 dark:text-slate-400 hover:border-woot-500 hover:text-woot-500 transition-colors"
        :disabled="loading"
        @click="refreshConversations"
      >
        <i class="icon icon--font fluent-icon-arrow-clockwise mr-2" />
        <!-- Actualizar conversaciones -->
        {{ $t('KANBAN.BOARD.UPDATING_CONVERSATIONS') }}
      </button>
    </div>
  </div>
</template>

<style scoped>
/* === COLUMNA BASE === */
.kanban-column {
  min-width: 320px;
  max-width: 320px;
  flex-shrink: 0;
  transition: all 0.2s ease;
}

.kanban-column:hover {
  transform: translateY(-1px);
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.1);
}

/* === SPINNER === */
.spinner {
  border: 2px solid #f3f3f3;
  border-top: 2px solid #3498db;
  border-radius: 50%;
  width: 20px;
  height: 20px;
  animation: spin 1s linear infinite;
}

@keyframes spin {
  0% {
    transform: rotate(0deg);
  }
  100% {
    transform: rotate(360deg);
  }
}

.animate-spin {
  animation: spin 1s linear infinite;
}

/* === DRAG & DROP STATES === */
.kanban-column.drag-over {
  background: linear-gradient(135deg, #dbeafe 0%, #bfdbfe 100%);
  border: 2px dashed #3b82f6;
  transform: scale(1.02);
}

/* === TRANSITION EFFECTS === */
.kanban-column {
  animation: fadeInSlide 0.3s ease-out;
}

@keyframes fadeInSlide {
  from {
    opacity: 0;
    transform: translateY(10px);
  }
  to {
    opacity: 1;
    transform: translateY(0);
  }
}

/* === SCROLL === */
.overflow-y-auto {
  scrollbar-width: thin;
  scrollbar-color: rgba(148, 163, 184, 0.5) rgba(241, 245, 249, 0.3);
}

.overflow-y-auto::-webkit-scrollbar {
  width: 6px;
}

.overflow-y-auto::-webkit-scrollbar-track {
  background: rgba(241, 245, 249, 0.3);
  border-radius: 3px;
}

.overflow-y-auto::-webkit-scrollbar-thumb {
  background: rgba(148, 163, 184, 0.5);
  border-radius: 3px;
  transition: background-color 0.2s ease;
}

.overflow-y-auto::-webkit-scrollbar-thumb:hover {
  background: rgba(100, 116, 139, 0.7);
}

/* === RESPONSIVE === */
@media (max-width: 768px) {
  .kanban-column {
    min-width: 280px;
    max-width: 280px;
  }
}

/* === DARK MODE === */
@media (prefers-color-scheme: dark) {
  .overflow-y-auto {
    scrollbar-color: rgba(100, 116, 139, 0.5) rgba(30, 41, 59, 0.3);
  }

  .overflow-y-auto::-webkit-scrollbar-track {
    background: rgba(30, 41, 59, 0.3);
  }

  .overflow-y-auto::-webkit-scrollbar-thumb {
    background: rgba(100, 116, 139, 0.5);
  }

  .overflow-y-auto::-webkit-scrollbar-thumb:hover {
    background: rgba(148, 163, 184, 0.7);
  }
}

/* === ACCESIBILIDAD === */
.kanban-column:focus-within {
  outline: 2px solid rgba(59, 130, 246, 0.5);
  outline-offset: 2px;
}

/* === PERFORMANCE === */
.kanban-column {
  will-change: transform, box-shadow;
}
</style>
