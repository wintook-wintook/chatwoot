// «Elegir de Drive» (2026-12-11): abre el selector de Google con el Drive de la empresa y regresa lo que se eligió
// ([{ id, name, mimeType, url }]). Carga https://apis.google.com/js/api.js la primera vez.
let loading = null;

const loadPicker = () => {
  if (window.google && window.google.picker) return Promise.resolve();
  if (!loading) {
    loading = new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = 'https://apis.google.com/js/api.js';
      script.onload = () => window.gapi.load('picker', { callback: resolve });
      script.onerror = reject;
      document.head.appendChild(script);
    });
  }
  return loading;
};

export const pickFromDrive = async ({ token, apiKey, appId, locale }) => {
  await loadPicker();
  const { picker } = window.google;
  return new Promise(resolve => {
    const docs = new picker.DocsView()
      .setIncludeFolders(true)
      .setSelectFolderEnabled(false);
    new picker.PickerBuilder()
      .addView(docs)
      .enableFeature(picker.Feature.MULTISELECT_ENABLED)
      .setOAuthToken(token)
      .setDeveloperKey(apiKey)
      .setAppId(appId)
      .setLocale(locale || 'es')
      .setCallback(data => {
        if (data.action === picker.Action.PICKED) resolve(data.docs || []);
        if (data.action === picker.Action.CANCEL) resolve([]);
      })
      .build()
      .setVisible(true);
  });
};

export default pickFromDrive;
