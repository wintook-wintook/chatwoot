// Versión nueva de la aplicación (2026-11-30): Dali y Mi ruta se quedan abiertas en el celular, a veces por
// días. Se compara el archivo compilado con el que cargó esta página contra el que sirve hoy el servidor
// (GET /app_version); si cambió, hay versión nueva.

const PACK = '/packs/js/application';

// El archivo de la aplicación que cargó esta página (null si no se sabe, p. ej. en desarrollo con el servidor
// de webpack: entonces nunca avisa).
export const loadedPack = (doc = document) => {
  const script = Array.from(doc.scripts || []).find(
    s => s.src && s.src.includes(PACK)
  );
  if (!script) return null;
  try {
    return new URL(script.src, window.location.origin).pathname;
  } catch {
    return null;
  }
};

export const isNewVersion = (loaded, current) =>
  !!loaded && !!current && loaded !== current;

export const checkNewVersion = async () => {
  const loaded = loadedPack();
  if (!loaded) return false;
  try {
    const res = await fetch('/app_version', { cache: 'no-store' });
    if (!res.ok) return false;
    const { pack } = await res.json();
    return isNewVersion(loaded, pack);
  } catch {
    return false;
  }
};

// Recarga completa: trae la versión nueva.
export const reloadApp = () => window.location.reload();
