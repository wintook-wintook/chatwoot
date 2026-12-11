import { ref } from 'vue';
import { useReportMetrics } from '../useReportMetrics';
import { useMapGetter } from 'dashboard/composables/store';
import { summary, botSummary } from './fixtures/reportFixtures';

vi.mock('dashboard/composables/store');
vi.mock('dashboard/composables/useI18n', () => ({
  useI18n: () => ({
    t: (key, values) => `${key}:${JSON.stringify(values)}`,
    tc: (key, n, values) => `${key}:${n}:${JSON.stringify(values)}`,
  }),
}));

describe('useReportMetrics', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    useMapGetter.mockReturnValue(ref(summary));
  });

  it('calculates trend correctly', () => {
    const { calculateTrend } = useReportMetrics();

    expect(calculateTrend('conversations_count')).toBe(124900);
    expect(calculateTrend('incoming_messages_count')).toBe(0);
    expect(calculateTrend('avg_first_response_time')).toBe(123);
  });

  it('returns 0 for trend when previous value is not available', () => {
    const { calculateTrend } = useReportMetrics();

    expect(calculateTrend('non_existent_key')).toBe(0);
  });

  it('identifies average metric types correctly', () => {
    const { isAverageMetricType } = useReportMetrics();

    expect(isAverageMetricType('avg_first_response_time')).toBe(true);
    expect(isAverageMetricType('avg_resolution_time')).toBe(true);
    expect(isAverageMetricType('reply_time')).toBe(true);
    expect(isAverageMetricType('conversations_count')).toBe(false);
  });

  it('displays metrics correctly for account', () => {
    const { displayMetric } = useReportMetrics();

    expect(displayMetric('conversations_count')).toBe('5,000');
    expect(displayMetric('incoming_messages_count')).toBe('5');
  });

  it('shows times in minutes, hours or days (typical time)', () => {
    useMapGetter.mockReturnValue(
      ref({ ...summary, reply_time: 90, avg_first_response_time: 0 })
    );
    const { displayMetric, isAverageMetricType } = useReportMetrics();

    expect(displayMetric('reply_time')).toBe('REPORT.DURATION.MINUTES:{"n":2}');
    expect(displayMetric('avg_first_response_time')).toBe('--');
    expect(isAverageMetricType('ai_reply_time')).toBe(true);
  });

  it('displays the metric for bot', () => {
    const customKey = 'getBotSummary';
    useMapGetter.mockReturnValue(ref(botSummary));
    const { displayMetric } = useReportMetrics(customKey);

    expect(displayMetric('bot_resolutions_count')).toBe('10');
    expect(displayMetric('bot_handoffs_count')).toBe('20');
  });

  it('handles non-existent metrics', () => {
    const { displayMetric } = useReportMetrics();

    expect(displayMetric('non_existent_key')).toBe('0');
  });
});
