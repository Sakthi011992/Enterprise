import { metrics } from '../../common/logging/metrics';
import { MetricsController, tokenMatches } from './metrics.controller';

describe('metrics', () => {
  const repo: any = { countOutboxPending: jest.fn(async () => 4), countSyncPending: jest.fn(async () => 1) };
  const ctl = new MetricsController(repo);
  const saved = process.env.METRICS_TOKEN;
  afterEach(() => {
    if (saved === undefined) delete process.env.METRICS_TOKEN;
    else process.env.METRICS_TOKEN = saved;
  });

  it('refuses without a matching bearer token, and always when METRICS_TOKEN is unset', async () => {
    process.env.METRICS_TOKEN = 's3cret';
    await expect(ctl.scrape(undefined)).rejects.toMatchObject({ status: 401 });
    await expect(ctl.scrape('Bearer wrong')).rejects.toMatchObject({ status: 401 });
    await expect(ctl.scrape('s3cret')).rejects.toMatchObject({ status: 401 });
    process.env.METRICS_TOKEN = '';
    await expect(ctl.scrape('Bearer ')).rejects.toMatchObject({ status: 401 });
    expect(tokenMatches('Bearer x', undefined)).toBe(false);
  });

  it('serves Prometheus text with counters, histogram buckets and gauges', async () => {
    process.env.METRICS_TOKEN = 's3cret';
    metrics.reset();
    metrics.inc('http_requests_total', { route: '/orders', status: 200 });
    metrics.inc('http_requests_total', { route: '/orders', status: 200 });
    metrics.observeDuration('/orders', 30);
    metrics.observeDuration('/orders', 700);
    const text = await ctl.scrape('Bearer s3cret');
    expect(text).toContain('# TYPE http_requests_total counter');
    expect(text).toContain('http_requests_total{route="/orders",status="200"} 2');
    expect(text).toContain('http_request_duration_ms_bucket{le="50",route="/orders"} 1');
    expect(text).toContain('http_request_duration_ms_bucket{le="1000",route="/orders"} 2');
    expect(text).toContain('http_request_duration_ms_bucket{le="+Inf",route="/orders"} 2');
    expect(text).toContain('http_request_duration_ms_sum{route="/orders"} 730');
    expect(text).toContain('queue_outbox_pending 4');
    expect(text).toContain('channel_sync_pending 1');
    expect(text.endsWith('\n')).toBe(true);
  });
});
