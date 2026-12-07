import { formatDuration } from '../durationText';

const t = (key, v) => {
  const texts = {
    'REPORT.DURATION.SECONDS': `${v?.n} s`,
    'REPORT.DURATION.MINUTES': `${v?.n} min`,
    'REPORT.DURATION.HOURS': `${v?.n} h`,
    'REPORT.DURATION.HOURS_MINUTES': `${v?.h} h ${v?.m} min`,
  };
  return texts[key];
};
const tc = (key, n) => (n === 1 ? `${n} día` : `${n} días`);

describe('formatDuration', () => {
  it('writes the time the way people read it', () => {
    expect(formatDuration(0, t, tc)).toBe('--');
    expect(formatDuration(null, t, tc)).toBe('--');
    expect(formatDuration(45, t, tc)).toBe('45 s');
    expect(formatDuration(90, t, tc)).toBe('2 min');
    expect(formatDuration(3 * 3600 + 20 * 60, t, tc)).toBe('3 h 20 min');
    expect(formatDuration(15 * 3600, t, tc)).toBe('15 h');
    expect(formatDuration(86400 + 4 * 3600, t, tc)).toBe('1 día 4 h');
    expect(formatDuration(17 * 86400, t, tc)).toBe('17 días');
  });
});
