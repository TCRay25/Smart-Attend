// Pure TypeScript validation & zone scoring helpers for submit-presence.
// Zero Deno/Supabase runtime dependencies so it can be unit-tested directly
// with `deno test` or `node --test`.

export type ZoneSize = 'small' | 'medium' | 'large';
export type PresenceState = 'detected' | 'uncertain' | 'undetected';

export interface WifiSample {
  bssid: string;
  rssi: number;
}

export interface GpsReading {
  lat: number;
  lon: number;
  accuracy: number;
}

export interface BleReading {
  rssi: number | null;
  seen: boolean;
  beaconId?: string;
}

export interface RawProbeInput {
  sessionId: string;
  timestampMs: number;
  nonce: string;
  gps: GpsReading | null;
  wifi: WifiSample[];
  ble: BleReading;
  offline: boolean;
  isMockLocation: boolean;
}

export interface ZoneAnchor {
  lat: number | null;
  lon: number | null;
  accuracyM: number;
  wifi: WifiSample[];
  zoneSize: ZoneSize;
  zoneRadiusM: number;
  anchorBleId: string;
}

export interface ZoneScoringConfig {
  bleThresholds: Record<ZoneSize, number>;
  radiiM: Record<ZoneSize, number>;
  weights: {
    gps: number;
    wifi: number;
    ble: number;
  };
}

export const DEFAULT_ZONE_CONFIG: ZoneScoringConfig = {
  bleThresholds: { small: -65, medium: -72, large: -78 },
  radiiM: { small: 6, medium: 9, large: 14 },
  weights: { gps: 0.35, wifi: 0.35, ble: 0.30 },
};

export interface ZoneScoreResult {
  presenceState: PresenceState;
  confidenceScore: number;
  distanceM: number | null;
  positioningMethod: 'zone_anchor';
  explanation: string;
  gpsScore: number | null;
  wifiScore: number | null;
  bleScore: number | null;
}

const FORBIDDEN_CLIENT_FIELDS = [
  'presence_state',
  'confidence',
  'confidence_score',
  'computed_x_m',
  'computed_y_m',
  'x',
  'y',
];

export function canonicalStringify(value: unknown): string {
  if (value === null || typeof value !== 'object') {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    return `[${value.map((v) => canonicalStringify(v)).join(',')}]`;
  }
  const obj = value as Record<string, unknown>;
  const keys = Object.keys(obj).sort();
  return `{${keys
    .map((k) => `${JSON.stringify(k)}:${canonicalStringify(obj[k])}`)
    .join(',')}}`;
}

export function validateProbeInput(
  payload: unknown,
): { ok: true; value: RawProbeInput } | { ok: false; error: string } {
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
    return { ok: false, error: 'Payload must be a JSON object.' };
  }
  const obj = payload as Record<string, unknown>;

  for (const forbidden of FORBIDDEN_CLIENT_FIELDS) {
    if (Object.prototype.hasOwnProperty.call(obj, forbidden)) {
      return {
        ok: false,
        error: `Client-supplied field "${forbidden}" is not accepted.`,
      };
    }
  }

  const sessionId = typeof obj.session_id === 'string' ? obj.session_id.trim() : '';
  if (!sessionId) {
    return { ok: false, error: 'session_id is required.' };
  }

  const nonce = typeof obj.nonce === 'string' ? obj.nonce.trim() : '';
  if (nonce.length < 8) {
    return { ok: false, error: 'nonce must be at least 8 characters.' };
  }

  // Accept timestamp (epoch ms or ISO string) or timestamp_ms
  let timestampMs: number | null = null;
  if (typeof obj.timestamp_ms === 'number' && Number.isFinite(obj.timestamp_ms)) {
    timestampMs = obj.timestamp_ms;
  } else if (typeof obj.timestamp === 'number' && Number.isFinite(obj.timestamp)) {
    // Support seconds or milliseconds
    timestampMs = obj.timestamp < 1e12 ? obj.timestamp * 1000 : obj.timestamp;
  } else if (typeof obj.timestamp === 'string' && obj.timestamp.trim() !== '') {
    const parsed = Date.parse(obj.timestamp);
    if (Number.isFinite(parsed)) timestampMs = parsed;
  }
  if (timestampMs === null) {
    return { ok: false, error: 'Valid timestamp is required.' };
  }

  // GPS: accept nested gps: {lat, lon, accuracy} or legacy flat latitude/longitude/gps_accuracy_m
  let gps: GpsReading | null = null;
  if (obj.gps && typeof obj.gps === 'object' && !Array.isArray(obj.gps)) {
    const g = obj.gps as Record<string, unknown>;
    if (
      typeof g.lat === 'number' &&
      typeof g.lon === 'number' &&
      Number.isFinite(g.lat) &&
      Number.isFinite(g.lon) &&
      !(g.lat === 0 && g.lon === 0)
    ) {
      gps = {
        lat: g.lat,
        lon: g.lon,
        accuracy:
          typeof g.accuracy === 'number' && Number.isFinite(g.accuracy) && g.accuracy >= 0
            ? g.accuracy
            : 20,
      };
    }
  } else if (
    typeof obj.latitude === 'number' &&
    typeof obj.longitude === 'number' &&
    Number.isFinite(obj.latitude) &&
    Number.isFinite(obj.longitude) &&
    !(obj.latitude === 0 && obj.longitude === 0)
  ) {
    gps = {
      lat: obj.latitude,
      lon: obj.longitude,
      accuracy:
        typeof obj.gps_accuracy_m === 'number' &&
        Number.isFinite(obj.gps_accuracy_m) &&
        obj.gps_accuracy_m >= 0
          ? obj.gps_accuracy_m
          : 20,
    };
  }

  // Wi-Fi: accept wifi or wifi_samples
  const rawWifi = Array.isArray(obj.wifi)
    ? obj.wifi
    : Array.isArray(obj.wifi_samples)
      ? obj.wifi_samples
      : [];
  const wifi: WifiSample[] = [];
  for (const item of rawWifi) {
    if (!item || typeof item !== 'object') continue;
    const rec = item as Record<string, unknown>;
    const bssid = typeof rec.bssid === 'string' ? rec.bssid.trim().toLowerCase() : '';
    const rssi = rec.rssi;
    if (bssid && typeof rssi === 'number' && Number.isFinite(rssi) && rssi < 0) {
      wifi.push({ bssid, rssi });
    }
  }

  // BLE: accept ble: {rssi, seen} or legacy ble_rssi / ble_beacon_id
  let ble: BleReading = { rssi: null, seen: false };
  if (obj.ble && typeof obj.ble === 'object' && !Array.isArray(obj.ble)) {
    const b = obj.ble as Record<string, unknown>;
    const seen = b.seen === true;
    const rssi =
      typeof b.rssi === 'number' && Number.isFinite(b.rssi) && b.rssi < 0 ? b.rssi : null;
    const beaconId = typeof b.beacon_id === 'string' ? b.beacon_id.trim() : undefined;
    ble = { rssi, seen: seen && rssi !== null, beaconId };
  } else if (
    typeof obj.ble_rssi === 'number' &&
    Number.isFinite(obj.ble_rssi) &&
    obj.ble_rssi < 0
  ) {
    ble = {
      rssi: obj.ble_rssi,
      seen: true,
      beaconId: typeof obj.ble_beacon_id === 'string' ? obj.ble_beacon_id.trim() : undefined,
    };
  }

  return {
    ok: true,
    value: {
      sessionId,
      timestampMs,
      nonce,
      gps,
      wifi,
      ble,
      offline: obj.offline === true,
      isMockLocation: obj.is_mock_location === true,
    },
  };
}

export function validateProbeTimestamp(
  timestampMs: number,
  nowMs: number,
  offline: boolean,
  offlineGraceSeconds: number,
): { ok: true } | { ok: false; error: string } {
  const ageMs = nowMs - timestampMs;
  // Always reject probes more than 30s in the future
  if (ageMs < -30_000) {
    return { ok: false, error: 'Probe timestamp is too far in the future (>30s).' };
  }
  if (!offline) {
    if (ageMs > 30_000) {
      return { ok: false, error: 'Stale probe timestamp (>30s).' };
    }
    return { ok: true };
  }
  const maxOfflineMs = Math.max(30, offlineGraceSeconds) * 1000;
  if (ageMs > maxOfflineMs) {
    return {
      ok: false,
      error: `Offline probe exceeds grace window (${offlineGraceSeconds}s).`,
    };
  }
  return { ok: true };
}

export function haversineMeters(
  lat1: number,
  lon1: number,
  lat2: number,
  lon2: number,
): number {
  const R = 6371000;
  const toRad = (d: number) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/**
 * Cosine similarity over shared BSSIDs' RSSI vectors.
 * RSSI dBm values are shifted to positive signal strength `max(1, rssi + 100)`
 * so stronger signals carry higher magnitude, then multiplied by an overlap
 * coverage factor so matching only 1 out of many APs cannot over-score.
 */
export function computeWifiCosineSimilarity(
  studentWifi: WifiSample[],
  anchorWifi: WifiSample[],
): { score: number | null; sharedCount: number } {
  const anchorMap = new Map<string, number>();
  for (const s of anchorWifi) {
    const b = s.bssid.trim().toLowerCase();
    if (b && Number.isFinite(s.rssi) && s.rssi < 0) {
      anchorMap.set(b, s.rssi);
    }
  }
  const studentMap = new Map<string, number>();
  for (const s of studentWifi) {
    const b = s.bssid.trim().toLowerCase();
    if (b && Number.isFinite(s.rssi) && s.rssi < 0) {
      studentMap.set(b, s.rssi);
    }
  }

  if (anchorMap.size === 0 || studentMap.size === 0) {
    return { score: null, sharedCount: 0 };
  }

  let dot = 0;
  let normA = 0;
  let normS = 0;
  let shared = 0;
  let sumAbsDiff = 0;

  for (const [bssid, aRssi] of anchorMap.entries()) {
    const sRssi = studentMap.get(bssid);
    if (sRssi !== undefined) {
      shared++;
      const aVal = Math.max(1, aRssi + 100);
      const sVal = Math.max(1, sRssi + 100);
      dot += aVal * sVal;
      normA += aVal * aVal;
      normS += sVal * sVal;
      sumAbsDiff += Math.abs(sRssi - aRssi);
    }
  }

  if (shared === 0 || normA === 0 || normS === 0) {
    return { score: 0, sharedCount: 0 };
  }

  const cosine = dot / (Math.sqrt(normA) * Math.sqrt(normS));
  // Penalize large absolute RSSI shift when only 1 AP is shared (cosine of 1D vectors is always 1)
  const meanDiff = sumAbsDiff / shared;
  const magnitudePenalty = Math.max(0.25, 1 - meanDiff / 45);
  const coverage = Math.min(1, shared / Math.min(3, anchorMap.size));
  const combined = Math.min(1, Math.max(0, cosine * magnitudePenalty * (0.4 + 0.6 * coverage)));

  return { score: Number(combined.toFixed(4)), sharedCount: shared };
}

export function scoreBleRssi(
  ble: BleReading,
  zoneSize: ZoneSize,
  anchorBleId: string,
  config: ZoneScoringConfig = DEFAULT_ZONE_CONFIG,
): number | null {
  if (!ble.seen || ble.rssi === null || !Number.isFinite(ble.rssi) || ble.rssi >= 0) {
    return null;
  }
  if (anchorBleId && ble.beaconId && ble.beaconId.toLowerCase() !== anchorBleId.toLowerCase()) {
    return 0;
  }
  const threshold = config.bleThresholds[zoneSize] ?? -72;
  const diff = threshold - ble.rssi; // <= 0 means at or stronger than threshold
  if (diff <= 0) return 1.0;
  if (diff <= 8) return Number((1.0 - (diff / 8) * 0.45).toFixed(4)); // 0.55..1.0
  if (diff <= 16) return Number((0.55 - ((diff - 8) / 8) * 0.40).toFixed(4)); // 0.15..0.55
  return 0.05;
}

export function scoreGpsDistance(
  gps: GpsReading | null,
  anchor: ZoneAnchor,
  config: ZoneScoringConfig = DEFAULT_ZONE_CONFIG,
): { score: number | null; distanceM: number | null; effectiveRadiusM: number } {
  const radius =
    Number.isFinite(anchor.zoneRadiusM) && anchor.zoneRadiusM > 0
      ? anchor.zoneRadiusM
      : (config.radiiM[anchor.zoneSize] ?? 9);

  if (
    !gps ||
    anchor.lat === null ||
    anchor.lon === null ||
    !Number.isFinite(anchor.lat) ||
    !Number.isFinite(anchor.lon) ||
    (anchor.lat === 0 && anchor.lon === 0)
  ) {
    return { score: null, distanceM: null, effectiveRadiusM: radius };
  }

  const dist = haversineMeters(gps.lat, gps.lon, anchor.lat, anchor.lon);
  const allowance = Math.min(gps.accuracy + anchor.accuracyM, 25) * 0.5;
  const effectiveRadiusM = radius + allowance;

  let score: number;
  if (dist <= effectiveRadiusM) {
    score = Math.max(0.75, 1 - (dist / Math.max(effectiveRadiusM, 1)) * 0.25);
  } else if (dist <= effectiveRadiusM * 1.8) {
    const ratio = (dist - effectiveRadiusM) / Math.max(effectiveRadiusM * 0.8, 1);
    score = 0.65 - ratio * 0.35; // 0.30..0.65
  } else {
    score = 0.05;
  }

  return {
    score: Number(score.toFixed(4)),
    distanceM: Number(dist.toFixed(2)),
    effectiveRadiusM: Number(effectiveRadiusM.toFixed(2)),
  };
}

export function scoreZonePresence(
  input: RawProbeInput,
  anchor: ZoneAnchor,
  config: ZoneScoringConfig = DEFAULT_ZONE_CONFIG,
): ZoneScoreResult {
  const gpsRes = scoreGpsDistance(input.gps, anchor, config);
  const wifiRes = computeWifiCosineSimilarity(input.wifi, anchor.wifi);
  const bleScore = scoreBleRssi(input.ble, anchor.zoneSize, anchor.anchorBleId, config);

  let weightSum = 0;
  let weighted = 0;
  const signalsUsed: string[] = [];

  if (gpsRes.score !== null) {
    weightSum += config.weights.gps;
    weighted += gpsRes.score * config.weights.gps;
    signalsUsed.push('GPS');
  }
  if (wifiRes.score !== null) {
    weightSum += config.weights.wifi;
    weighted += wifiRes.score * config.weights.wifi;
    signalsUsed.push('Wi-Fi');
  }
  if (bleScore !== null) {
    weightSum += config.weights.ble;
    weighted += bleScore * config.weights.ble;
    signalsUsed.push('BLE');
  }

  const rawScore = weightSum > 0 ? weighted / weightSum : 0;
  const confidenceScore = Number(Math.min(1, Math.max(0, rawScore)).toFixed(3));

  let presenceState: PresenceState;
  if (confidenceScore >= 0.7) {
    presenceState = 'detected';
  } else if (confidenceScore >= 0.4) {
    presenceState = 'uncertain';
  } else {
    presenceState = 'undetected';
  }

  // Missing GPS caps the result at uncertain
  const missingGps = input.gps === null;
  let explanation: string;

  if (missingGps && presenceState === 'detected') {
    presenceState = 'uncertain';
    explanation =
      `GPS reading missing; result capped at uncertain (${signalsUsed.join(' + ')} score ${(confidenceScore * 100).toFixed(0)}%).`;
  } else if (presenceState === 'detected') {
    explanation =
      `Verified inside class zone via ${signalsUsed.join(' + ')} (score ${(confidenceScore * 100).toFixed(0)}%).`;
  } else if (presenceState === 'uncertain') {
    explanation = missingGps
      ? `GPS reading missing; marked uncertain for teacher review (score ${(confidenceScore * 100).toFixed(0)}%).`
      : `Near zone boundary (${signalsUsed.join(' + ') || 'no signals'}, score ${(confidenceScore * 100).toFixed(0)}%). Marked uncertain for teacher review.`;
  } else {
    explanation =
      `Outside class zone (${signalsUsed.join(' + ') || 'no signals'}, score ${(confidenceScore * 100).toFixed(0)}%).`;
  }

  return {
    presenceState,
    confidenceScore,
    distanceM: gpsRes.distanceM,
    positioningMethod: 'zone_anchor',
    explanation,
    gpsScore: gpsRes.score,
    wifiScore: wifiRes.score,
    bleScore,
  };
}
