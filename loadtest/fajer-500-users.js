/**
 * Fajr al-Andalus (فجر الأندلس) — k6 500-player load test.
 *
 * Simulates 500 concurrent players performing the core loop:
 * 1) Register (unique device_id per VU, honoring device-based anti-cheat)
 * 2) Open city (GET /api/v1/city)
 * 3) Upgrade a building (POST /api/v1/city/buildings/{id}/upgrade)
 * 4) Train troops (POST /api/v1/city/troops/train)
 * 5) Load world map chunk & dispatch a march (GET /api/v1/map/chunk -> POST /api/v1/map/march)
 *
 * Run:
 *   k6 run -e BASE_URL=https://staging.example.com/api/v1 loadtest/fajer-500-users.js
 */

import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  stages: [
    { duration: '1m', target: 100 },
    { duration: '2m', target: 500 },
    { duration: '3m', target: 500 },
    { duration: '1m', target: 0 },
  ],
  thresholds: {
    http_req_failed: ['rate<0.02'],
    http_req_duration: ['p(95)<800', 'p(99)<1500'],
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://127.0.0.1:8080/api/v1';

export default function () {
  const runTag = `${__VU}_${__ITER}_${Date.now()}`;
  const jsonHeaders = { 'Content-Type': 'application/json', Accept: 'application/json' };

  // 1) Register a fresh player with a unique device_id
  const regPayload = JSON.stringify({
    name: `k6_${__VU}_${__ITER}`.slice(0, 20),
    email: `k6_${runTag}@loadtest.local`,
    password: 'password123',
    password_confirmation: 'password123',
    device_name: 'k6-runner',
    device_id: `k6-dev-${runTag}`,
  });

  const regRes = http.post(`${BASE_URL}/auth/register`, regPayload, { headers: jsonHeaders });
  const regOk = check(regRes, {
    'register 201': (r) => r.status === 201,
    'has auth token': (r) => Boolean(r.json('token')),
  });
  if (!regOk) {
    sleep(1);
    return;
  }

  const token = regRes.json('token');
  const authHeaders = {
    'Content-Type': 'application/json',
    Accept: 'application/json',
    Authorization: `Bearer ${token}`,
  };

  sleep(0.5);

  // 2) Open City
  const cityRes = http.get(`${BASE_URL}/city`, { headers: authHeaders });
  check(cityRes, { 'city 200': (r) => r.status === 200 });
  if (cityRes.status !== 200) {
    sleep(1);
    return;
  }

  const city = cityRes.json();
  const buildings = city.buildings || [];
  const palace = buildings.find((b) => b.type === 'palace') || buildings[0];

  sleep(0.5);

  // 3) Upgrade a building (e.g., farm or palace)
  const farm = buildings.find((b) => b.type === 'farm') || palace;
  if (farm && farm.id) {
    const upgRes = http.post(`${BASE_URL}/city/buildings/${farm.id}/upgrade`, '{}', {
      headers: authHeaders,
    });
    check(upgRes, { 'upgrade 200 or 422': (r) => r.status === 200 || r.status === 422 });
  }

  sleep(0.5);

  // 4) Train troops in Barracks
  const trainRes = http.post(
    `${BASE_URL}/city/troops/train`,
    JSON.stringify({ type: 'infantry', tier: 1, count: 10 }),
    { headers: authHeaders }
  );
  check(trainRes, { 'train 200 or 422': (r) => r.status === 200 || r.status === 422 });

  sleep(0.5);

  // 5) Load map chunk around player's city & dispatch a gathering/PvE march if a tile is available
  const cx = city.x || 100;
  const cy = city.y || 100;
  const mapRes = http.get(`${BASE_URL}/map/chunk?x=${cx}&y=${cy}&radius=6`, {
    headers: authHeaders,
  });
  check(mapRes, { 'map chunk 200': (r) => r.status === 200 });

  if (mapRes.status === 200) {
    const tiles = mapRes.json('tiles') || [];
    const targetTile = tiles.find(
      (t) => t.type === 'wheat_field' || t.type === 'forest' || t.type === 'bandit'
    );
    if (targetTile && targetTile.id) {
      const marchRes = http.post(
        `${BASE_URL}/map/march`,
        JSON.stringify({
          tile_id: targetTile.id,
          formation: 'balanced',
          troops: { infantry: { 1: 5 } },
        }),
        { headers: authHeaders }
      );
      check(marchRes, { 'march 200 or 422': (r) => r.status === 200 || r.status === 422 });
    }
  }

  sleep(1);
}
