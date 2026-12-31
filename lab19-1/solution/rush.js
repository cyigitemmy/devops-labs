// The first morning of the term: at every bell (each 6 seconds), all families
// press the button "Pay" at the same moment. rush.sh starts this program.
import http from 'k6/http';
import { sleep } from 'k6';

const families = Number(__ENV.FAMILIES);
export const options = {
  vus: families,                      // "virtual users"
  duration: `${__ENV.SECONDS}s`,
  thresholds: {
    http_req_failed: ['rate<0.01'],        // of 100 payments, 99 succeed
    http_req_duration: ['p(95)<5000'],     // of 100, 95 within five seconds
  },
};

export default function () {
  http.post(__ENV.PAGE + '/payments', { student: 'Amina Bello', amount: '25000' },
    { redirects: 0, timeout: '10s' });
  sleep(6 - (Date.now() / 1000) % 6); // wait for the next bell
}

export function handleSummary(data) {
  const time = data.metrics.http_req_duration.values;
  const wrong = data.metrics.http_req_failed.values;
  const missed = Object.values(data.metrics).some(
    (m) => Object.values(m.thresholds || {}).some((t) => !t.ok));
  const report = { families, requests: wrong.passes + wrong.fails, failed: wrong.passes,
    p95: Math.round(time['p(95)']) / 1000, targets: options.thresholds, met: !missed };
  return { [__ENV.REPORT]: JSON.stringify(report, null, 1) + '\n' };
}
