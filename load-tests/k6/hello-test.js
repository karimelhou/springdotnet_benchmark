// Load test script for k6 to benchmark the "/hello" endpoint
// Usage: k6 run hello-test.js --env TARGET_URL=http://localhost:8080/hello --env APP_NAME=spring-boot

import http from 'k6/http';
import { check, sleep } from 'k6';
import { Rate, Trend, Counter } from 'k6/metrics';

// Custom metrics for KPI tracking
const errorRate = new Rate('error_rate');
const reqDuration = new Trend('req_duration_custom');
const reqCount = new Counter('req_count');

const TARGET_URL = __ENV.TARGET_URL || 'http://localhost:8080/hello';
const APP_NAME = __ENV.APP_NAME || 'unknown';

export let options = {
    stages: [
        { duration: '10s', target: 10 },   // Ramp up to 10 users
        { duration: '20s', target: 50 },   // Ramp up to 50 users
        { duration: '30s', target: 100 },  // Ramp up to 100 users
        { duration: '30s', target: 100 },  // Stay at 100 users
        { duration: '10s', target: 0 },    // Ramp down
    ],
    thresholds: {
        http_req_duration: ['p(95)<500', 'p(99)<1000'],
        error_rate: ['rate<0.01'],
    },
    tags: {
        app: APP_NAME,
    },
};

export default function () {
    const res = http.get(TARGET_URL);

    const success = check(res, {
        'status is 200': (r) => r.status === 200,
        'response body is Hello, World!': (r) => r.body && r.body.includes('Hello, World!'),
        'response time < 100ms': (r) => r.timings.duration < 100,
        'response time < 200ms': (r) => r.timings.duration < 200,
        'response time < 500ms': (r) => r.timings.duration < 500,
    });

    errorRate.add(!success);
    reqDuration.add(res.timings.duration);
    reqCount.add(1);

    sleep(0.1); // Small pause between requests
}

export function handleSummary(data) {
    // Safe accessor helper
    const getVal = (metric, key) => {
        try { return data.metrics[metric].values[key]; } catch(e) { return 0; }
    };
    const fmt = (v) => typeof v === 'number' ? v.toFixed(2) : '0';

    const totalReqs = getVal('http_reqs', 'count');
    const failedReqs = getVal('http_req_failed', 'passes'); // http_req_failed counts failures
    const errorPct = totalReqs > 0 ? ((failedReqs / totalReqs) * 100) : 0;

    const summary = {
        app: APP_NAME,
        timestamp: new Date().toISOString(),
        metrics: {
            total_requests: totalReqs,
            avg_response_time_ms: fmt(getVal('http_req_duration', 'avg')),
            min_response_time_ms: fmt(getVal('http_req_duration', 'min')),
            max_response_time_ms: fmt(getVal('http_req_duration', 'max')),
            p90_response_time_ms: fmt(getVal('http_req_duration', 'p(90)')),
            p95_response_time_ms: fmt(getVal('http_req_duration', 'p(95)')),
            p99_response_time_ms: fmt(getVal('http_req_duration', 'p(99)')),
            requests_per_second: fmt(getVal('http_reqs', 'rate')),
            error_rate: fmt(errorPct) + '%',
            data_received_mb: fmt(getVal('data_received', 'count') / 1024 / 1024),
            data_sent_mb: fmt(getVal('data_sent', 'count') / 1024 / 1024),
        },
    };

    return {
        [`load-tests/results/${APP_NAME}-result.json`]: JSON.stringify(summary, null, 2),
        stdout: generateTextReport(summary),
    };
}

function generateTextReport(summary) {
    return `
=====================================
  BENCHMARK RESULTS: ${summary.app.toUpperCase()}
=====================================
  Timestamp:          ${summary.timestamp}
  Total Requests:     ${summary.metrics.total_requests}
  Requests/sec:       ${summary.metrics.requests_per_second}
  
  Response Times:
    Average:          ${summary.metrics.avg_response_time_ms} ms
    Min:              ${summary.metrics.min_response_time_ms} ms
    Max:              ${summary.metrics.max_response_time_ms} ms
    P90:              ${summary.metrics.p90_response_time_ms} ms
    P95:              ${summary.metrics.p95_response_time_ms} ms
    P99:              ${summary.metrics.p99_response_time_ms} ms
  
  Error Rate:         ${summary.metrics.error_rate}
  Data Received:      ${summary.metrics.data_received_mb} MB
  Data Sent:          ${summary.metrics.data_sent_mb} MB
=====================================
`;
}