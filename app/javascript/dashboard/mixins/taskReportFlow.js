// Reporte de cierre — antes de concluir, se pide el reporte; al mandarlo, sigue lo que
// quedó en espera. Va con <TaskReportModal :item="reportItem" @close @reported>.
//
// Si el reporte ya se mandó pero el paso de concluir falló (lo que quedó en espera
// devuelve false o lanza un error), el reporte queda en el servidor pendiente. Al
// reintentar concluir esa misma tarea no se vuelve a pedir: se concluye directo y el
// servidor cierra el reporte que ya tiene (y si se pidiera otra vez, lo reusa).
const itemKey = item =>
  item && item.id ? `${item.type || 'task'}:${item.id}` : null;

export default {
  data() {
    return { reportItem: null, afterReport: null, reportedPending: {} };
  },
  methods: {
    askReport(item, then) {
      const key = itemKey(item);
      if (key && this.reportedPending[key]) {
        this.runAfterReport(key, then, this.reportedPending[key]);
        return;
      }
      this.reportItem = item;
      this.afterReport = then;
    },
    cancelReport() {
      this.reportItem = null;
      this.afterReport = null;
    },
    // result: lo que eligió en el reporte (en una cita, { status: 'held' | 'no_show' }).
    onReported(result) {
      const then = this.afterReport;
      const key = itemKey(this.reportItem);
      this.cancelReport();
      if (!then) return undefined;
      return this.runAfterReport(key, then, result || {});
    },
    // Concluye; si falla, recuerda que el reporte ya está mandado.
    async runAfterReport(key, then, result) {
      if (key)
        this.reportedPending = { ...this.reportedPending, [key]: result };
      let ok;
      try {
        ok = await then(result);
      } catch (error) {
        ok = false;
        throw error;
      } finally {
        if (key && ok !== false) {
          const { [key]: _done, ...rest } = this.reportedPending;
          this.reportedPending = rest;
        }
      }
      return ok;
    },
  },
};
