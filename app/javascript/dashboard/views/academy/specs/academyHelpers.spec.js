import {
  TRAINING,
  WELCOME,
  defaultTab,
  modulesOf,
  shouldShowWelcome,
  nextModuleKey,
  percent,
  stepBlockedKey,
  stepTypeKey,
  usesPractice,
} from '../academyHelpers';

describe('academyHelpers', () => {
  it('sigue con el primer módulo sin terminar', () => {
    const modules = [
      { key: 'conversaciones', status: 'done' },
      { key: 'contactos', status: 'in_progress' },
      { key: 'casos', status: 'pending' },
    ];
    expect(nextModuleKey(modules)).toBe('contactos');
    expect(nextModuleKey([{ key: 'a', status: 'done' }])).toBeNull();
    expect(nextModuleKey(undefined)).toBeNull();
  });

  it('porcentaje sin dividir entre cero', () => {
    expect(percent(1, 3)).toBe(33);
    expect(percent(0, 0)).toBe(0);
  });

  it('dice qué le falta a un paso bloqueado', () => {
    expect(stepBlockedKey({ blocked: true, needs: 'practice_contact' })).toBe(
      'BLOCKED'
    );
    expect(stepBlockedKey({ blocked: true, needs: 'practice_case' })).toBe(
      'BLOCKED_CASE'
    );
    expect(
      stepBlockedKey({ blocked: false, needs: 'practice_case' })
    ).toBeNull();
    expect(stepBlockedKey({ blocked: true, status: 'done' })).toBeNull();
  });

  it('la etiqueta del paso: lección, ejercicio o nivel de configuración', () => {
    expect(stepTypeKey({ kind: 'lesson' })).toBe('LESSON');
    expect(stepTypeKey({ kind: 'exercise' })).toBe('EXERCISE');
    expect(stepTypeKey({ kind: 'setup', level: 'required' })).toBe(
      'LEVEL.required'
    );
  });

  it('la tarjeta del Cliente de práctica solo si algún módulo lo usa', () => {
    const setupOnly = [{ steps: [{ key: 'foto', kind: 'setup' }] }];
    expect(usesPractice(setupOnly)).toBe(false);
    expect(
      usesPractice([{ steps: [{ key: 'nota', needs: 'practice_contact' }] }])
    ).toBe(true);
  });
});

describe('Bienvenida (2026-12-04)', () => {
  const welcome = (status = 'pending') => ({
    key: 'bienvenida',
    tab: 'welcome',
    status,
  });
  const training = { key: 'perfil', status: 'pending' };

  it('separa los módulos por pestaña (sin tab = Mi capacitación)', () => {
    const mods = [welcome(), training];
    expect(modulesOf(mods, WELCOME).map(m => m.key)).toEqual(['bienvenida']);
    expect(modulesOf(mods, TRAINING).map(m => m.key)).toEqual(['perfil']);
  });

  it('abre en Mi capacitación; en Bienvenida solo si la liga lo pide', () => {
    expect(defaultTab([welcome(), training])).toBe(TRAINING);
    expect(defaultTab([welcome(), training], 'welcome')).toBe(WELCOME);
    expect(defaultTab([welcome('done'), training], 'welcome')).toBe(WELCOME);
    expect(defaultTab([training], 'welcome')).toBe(TRAINING);
  });

  it('lleva a Bienvenida una vez, solo en una cuenta nueva', () => {
    const now = new Date('2026-12-04T12:00:00Z');
    const fresh = { id: 1, created_at: '2026-12-01T12:00:00Z' };
    const old = { id: 1, created_at: '2026-10-01T12:00:00Z' };
    expect(shouldShowWelcome({ uiSettings: {}, account: fresh, now })).toBe(
      true
    );
    expect(
      shouldShowWelcome({
        uiSettings: { welcome_seen: true },
        account: fresh,
        now,
      })
    ).toBe(false);
    expect(shouldShowWelcome({ uiSettings: {}, account: old, now })).toBe(
      false
    );
    expect(shouldShowWelcome({ uiSettings: {}, account: null, now })).toBe(
      false
    );
  });
});
