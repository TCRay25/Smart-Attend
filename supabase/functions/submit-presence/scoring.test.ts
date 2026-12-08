// Unit tests for submit-presence validation and zone scoring.
// Run with: node --test supabase/functions/submit-presence/scoring.test.ts
// Or with Deno: deno test supabase/functions/submit-presence/scoring.test.ts

import assert from 'node:assert/strict';
import test from 'node:test';

import {
  DEFAULT_ZONE_CONFIG,
  type RawProbeInput,
  type ZoneAnchor,
  canonicalStringify,
  computeWifiCosineSimilarity,
  scoreBleRssi,
  scoreZonePresence,
  validateProbeInput,
  validateProbeTimestamp,
} from './scoring.ts';

const baseAnchor: ZoneAnchor = {
  lat: 23.0184,
  lon: 89.8324,
  accuracyM: 8,
  wifi: [
    { bssid: 'aa:bb:cc:dd:ee:01', rssi: -55 },
    { bssid: 'aa:bb:cc:dd:ee:02', rssi: -62 },
    { bssid: 'aa:bb:cc:dd:ee:03', rssi: -70 },
  ],
  zoneSize: 'medium',
  zoneRadiusM: 9,
  anchorBleId: '0123456789abcdef',
};

test('canonicalStringify sorts object keys deterministically', () => {
  const a = canonicalStringify({ b: 2, a: { d: 4, c: 3 } });
  const b = canonicalStringify({ a: { c: 3, d: 4 }, b: 2 });
  assert.equal(a, b);
  assert.equal(a, '{"a":{"c":3,"d":4},"b":2}');
});

test('validateProbeInput rejects client-supplied presence_state, confidence, or x/y', () => {
  for (const forbidden of [
    'presence_state',
    'confidence',
    'confidence_score',
    'computed_x_m',
    'computed_y_m',
    'x',
    'y',
  ]) {
    const res = validateProbeInput({
      session_id: 'sess-1',
      timestamp: Date.now(),
      nonce: 'nonce-12345678',
      [forbidden]: 'spoofed',
    });
    assert.equal(res.ok, false, `Should reject forbidden field ${forbidden}`);
  }
});

test('validateProbeInput parses structured raw gps, wifi, and ble fields', () => {
  const now = Date.now();
  const res = validateProbeInput({
    session_id: 'sess-1',
    timestamp: now,
    nonce: 'nonce-12345678',
    gps: { lat: 23.0184, lon: 89.8324, accuracy: 6 },
    wifi: [{ bssid: 'AA:BB:CC:DD:EE:01', rssi: -56 }],
    ble: { rssi: -64, seen: true },
  });
  assert.equal(res.ok, true);
  if (res.ok) {
    assert.equal(res.value.sessionId, 'sess-1');
    assert.equal(res.value.gps?.lat, 23.0184);
    assert.equal(res.value.wifi[0].bssid, 'aa:bb:cc:dd:ee:01');
    assert.equal(res.value.ble.seen, true);
    assert.equal(res.value.ble.rssi, -64);
  }
});

test('validateProbeTimestamp enforces 30s live limit and offline grace window', () => {
  const now = 1_700_000_000_000;
  assert.equal(validateProbeTimestamp(now - 20_000, now, false, 300).ok, true);
  assert.equal(validateProbeTimestamp(now - 35_000, now, false, 300).ok, false);
  // Offline probe within 300s grace passes; past 300s fails
  assert.equal(validateProbeTimestamp(now - 180_000, now, true, 300).ok, true);
  assert.equal(validateProbeTimestamp(now - 310_000, now, true, 300).ok, false);
  // Future skew > 30s always fails
  assert.equal(validateProbeTimestamp(now + 40_000, now, true, 300).ok, false);
});

test('computeWifiCosineSimilarity returns high score for matching RSSI vectors and 0 for disjoint BSSIDs', () => {
  const high = computeWifiCosineSimilarity(
    [
      { bssid: 'aa:bb:cc:dd:ee:01', rssi: -56 },
      { bssid: 'aa:bb:cc:dd:ee:02', rssi: -63 },
      { bssid: 'aa:bb:cc:dd:ee:03', rssi: -71 },
    ],
    baseAnchor.wifi,
  );
  assert.equal(high.sharedCount, 3);
  assert.ok((high.score ?? 0) >= 0.9, `Expected >= 0.9, got ${high.score}`);

  const none = computeWifiCosineSimilarity(
    [{ bssid: 'ff:ff:ff:ff:ff:99', rssi: -50 }],
    baseAnchor.wifi,
  );
  assert.equal(none.sharedCount, 0);
  assert.equal(none.score, 0);
});

test('scoreBleRssi respects per-zone-size thresholds', () => {
  // Small threshold is -65: -64 passes at 1.0, -75 is weaker
  assert.equal(
    scoreBleRssi({ rssi: -64, seen: true }, 'small', '0123456789abcdef', DEFAULT_ZONE_CONFIG),
    1.0,
  );
  const weakSmall = scoreBleRssi(
    { rssi: -75, seen: true },
    'small',
    '0123456789abcdef',
    DEFAULT_ZONE_CONFIG,
  );
  // Large threshold is -78: -75 is stronger than threshold -> 1.0
  const strongLarge = scoreBleRssi(
    { rssi: -75, seen: true },
    'large',
    '0123456789abcdef',
    DEFAULT_ZONE_CONFIG,
  );
  assert.ok((weakSmall ?? 0) < 0.6);
  assert.equal(strongLarge, 1.0);
});

test('scoreZonePresence returns detected (>=0.7) when inside zone with strong signals', () => {
  const probe: RawProbeInput = {
    sessionId: 'sess-1',
    timestampMs: Date.now(),
    nonce: 'nonce-12345678',
    gps: { lat: 23.01841, lon: 89.83241, accuracy: 8 },
    wifi: [
      { bssid: 'aa:bb:cc:dd:ee:01', rssi: -56 },
      { bssid: 'aa:bb:cc:dd:ee:02', rssi: -63 },
      { bssid: 'aa:bb:cc:dd:ee:03', rssi: -71 },
    ],
    ble: { rssi: -68, seen: true },
    offline: false,
    isMockLocation: false,
  };

  const result = scoreZonePresence(probe, baseAnchor, DEFAULT_ZONE_CONFIG);
  assert.equal(result.presenceState, 'detected');
  assert.equal(result.positioningMethod, 'zone_anchor');
  assert.ok(result.confidenceScore >= 0.7);
  assert.ok(result.explanation.length > 0);
  // Ensure explanation never leaks anchor coordinates or BSSIDs
  assert.equal(result.explanation.includes('23.0184'), false);
  assert.equal(result.explanation.includes('aa:bb:cc'), false);
});

test('scoreZonePresence caps result at uncertain when GPS is missing', () => {
  const probe: RawProbeInput = {
    sessionId: 'sess-1',
    timestampMs: Date.now(),
    nonce: 'nonce-12345678',
    gps: null,
    wifi: [
      { bssid: 'aa:bb:cc:dd:ee:01', rssi: -55 },
      { bssid: 'aa:bb:cc:dd:ee:02', rssi: -62 },
      { bssid: 'aa:bb:cc:dd:ee:03', rssi: -70 },
    ],
    ble: { rssi: -60, seen: true },
    offline: false,
    isMockLocation: false,
  };

  const result = scoreZonePresence(probe, baseAnchor, DEFAULT_ZONE_CONFIG);
  assert.equal(result.presenceState, 'uncertain');
  assert.ok(result.explanation.toLowerCase().includes('gps'));
});

test('scoreZonePresence returns undetected (<0.4) when far away with no matching Wi-Fi or BLE', () => {
  const probe: RawProbeInput = {
    sessionId: 'sess-1',
    timestampMs: Date.now(),
    nonce: 'nonce-12345678',
    gps: { lat: 23.025, lon: 89.84, accuracy: 10 }, // ~1km away
    wifi: [{ bssid: '11:22:33:44:55:66', rssi: -55 }],
    ble: { rssi: null, seen: false },
    offline: false,
    isMockLocation: false,
  };

  const result = scoreZonePresence(probe, baseAnchor, DEFAULT_ZONE_CONFIG);
  assert.equal(result.presenceState, 'undetected');
  assert.ok(result.confidenceScore < 0.4);
});
