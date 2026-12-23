// k6 load test: 5 virtual users search orders for 3 minutes.
import http from 'k6/http';
import { check } from 'k6';

export const options = { vus: 5, duration: '3m' };

export default function () {
  const n = Math.floor(Math.random() * 5000);
  const res = http.get(`http://localhost:8000/orders?item=item-${n}&limit=10`);
  check(res, { 'status is 200': (r) => r.status === 200 });
}
