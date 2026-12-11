// v-read-only="true" — la vista de solo lectura de una campaña que ya salió (CampaignWizard ?view=1): apaga los
// campos y botones de adentro, también los que se pintan después (pestañas, componentes que cargan solos). Siguen
// sirviendo las pestañas (role="tab" o data-view-ok): solo cambian qué se ve, no guardan nada.
const FIELDS =
  'input, textarea, select, button:not([role="tab"]):not([data-view-ok])';

function apply(el) {
  el.querySelectorAll(FIELDS).forEach(node => {
    if (!node.disabled) node.disabled = true;
  });
  el.querySelectorAll('[contenteditable="true"]').forEach(node => {
    node.setAttribute('contenteditable', 'false');
  });
}

function start(el) {
  apply(el);
  if (el.readOnlyObserver || typeof MutationObserver === 'undefined') return;
  const observer = new MutationObserver(() => apply(el));
  observer.observe(el, {
    childList: true,
    subtree: true,
    attributes: true,
    attributeFilter: ['disabled', 'contenteditable'],
  });
  el.readOnlyObserver = observer;
}

function stop(el) {
  if (!el.readOnlyObserver) return;
  el.readOnlyObserver.disconnect();
  delete el.readOnlyObserver;
}

export default {
  inserted(el, { value }) {
    if (value) start(el);
  },
  componentUpdated(el, { value }) {
    if (value) start(el);
    else stop(el);
  },
  unbind: stop,
};
