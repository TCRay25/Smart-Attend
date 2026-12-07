// Supabase Edge Function: submit-presence
//
// Accepts ONLY raw sensor/location telemetry from authenticated students,
// verifies JWT, Play Integrity verdict, mock-location flag, timestamp freshness
// (<= 30s), nonce uniqueness, rate limit, full-payload HMAC-SHA256 using the
// student's bound device secret, required GPS building geofence, and computes
// presence_state + confidence server-side from Wi-Fi RTT / Wi-Fi fingerprints.
// Writes exclusively via the service-role-only `record_verified_presence` RPC.

import { createClient } from 'npm:@supabase/supabase-js@2';
import { GoogleAuth } from 'npm:google-auth-library@9';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function canonicalStringify(value: unknown): string {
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

async function hmacSha256Hex(secret: string, message: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    enc.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('HMAC', key, enc.encode(message));
  return Array.from(new Uint8Array(sig))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

async function sha256Hex(message: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(message),
  );
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function parseIpv4(ip: string): number | null {
  const parts = ip.trim().split('.');
  if (parts.length !== 4) return null;
  let num = 0;
  for (const p of parts) {
    const n = Number(p);
    if (!Number.isInteger(n) || n < 0 || n > 255) return null;
    num = (num << 8) | n;
  }
  return num >>> 0;
}

function ipInCidr(ip: string, cidr: string): boolean {
  const [net, bitsStr] = cidr.split('/');
  const ipNum = parseIpv4(ip);
  const netNum = parseIpv4(net ?? '');
  if (ipNum === null || netNum === null) return false;
  const bits = bitsStr === undefined ? 32 : Number(bitsStr);
  if (!Number.isInteger(bits) || bits < 0 || bits > 32) return false;
  const mask = bits === 0 ? 0 : (~0 << (32 - bits)) >>> 0;
  return (ipNum & mask) === (netNum & mask);
}

function extractClientIp(req: Request): string | null {
  const fwd = req.headers.get('x-forwarded-for');
  if (fwd) {
    const first = fwd.split(',')[0]?.trim();
    if (first) return first;
  }
  return req.headers.get('cf-connecting-ip')?.trim() ?? null;
}

function estimateBleDistanceM(rssi: number, txPowerAt1m = -59, n = 2.4): number {
  return Math.pow(10, (txPowerAt1m - rssi) / (10 * n));
}

function computeWifiAnchorSimilarity(
  studentWifi: Array<Record<string, unknown>>,
  anchorWifi: Array<Record<string, unknown>>,
  rssiTol: number,
): { score: number; overlap: number; meanDiff: number | null } {
  const anchorMap = new Map<string, number>();
  for (const s of anchorWifi) {
    const b = String(s.bssid ?? '').toLowerCase().trim();
    if (b && typeof s.rssi === 'number') anchorMap.set(b, s.rssi);
  }
  const studentMap = new Map<string, number>();
  for (const s of studentWifi) {
    const b = String(s.bssid ?? '').toLowerCase().trim();
    if (b && typeof s.rssi === 'number') studentMap.set(b, s.rssi);
  }
  if (anchorMap.size === 0 || studentMap.size === 0) {
    return { score: 0, overlap: 0, meanDiff: null };
  }

  let overlap = 0;
  let sumDiff = 0;
  for (const [bssid, aRssi] of anchorMap.entries()) {
    if (studentMap.has(bssid)) {
      overlap++;
      sumDiff += Math.abs(studentMap.get(bssid)! - aRssi);
    }
  }
  if (overlap === 0) return { score: 0, overlap: 0, meanDiff: null };

  const unionSize = anchorMap.size + studentMap.size - overlap;
  const jaccard = unionSize > 0 ? overlap / unionSize : 0;
  const meanDiff = sumDiff / overlap;
  const rssiScore = Math.max(0, 1 - meanDiff / Math.max(rssiTol * 2.5, 20));
  const combined = Math.min(1, Math.max(0, jaccard * 0.45 + rssiScore * 0.55));
  return { score: combined, overlap, meanDiff };
}

function haversineMeters(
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

function isPointInRect(
  x: number,
  y: number,
  originX: number,
  originY: number,
  width: number,
  length: number,
): boolean {
  return x >= originX && x <= originX + width && y >= originY && y <= originY + length;
}

function solveRtt2D(
  anchors: Array<{ x: number; y: number; rangeM: number }>,
): { x: number; y: number } | null {
  if (anchors.length < 3) return null;
  const ref = anchors[0];
  let a11 = 0, a12 = 0, a22 = 0, b1 = 0, b2 = 0;
  for (let i = 1; i < anchors.length; i++) {
    const a = anchors[i];
    const r0 = 2 * (a.x - ref.x);
    const r1 = 2 * (a.y - ref.y);
    const rhs =
      (ref.rangeM ** 2 - a.rangeM ** 2) -
      (ref.x ** 2 - a.x ** 2) -
      (ref.y ** 2 - a.y ** 2);
    a11 += r0 * r0;
    a12 += r0 * r1;
    a22 += r1 * r1;
    b1 += r0 * rhs;
    b2 += r1 * rhs;
  }
  const det = a11 * a22 - a12 * a12;
  if (Math.abs(det) < 1e-6) return null;
  return {
    x: (a22 * b1 - a12 * b2) / det,
    y: (a11 * b2 - a12 * b1) / det,
  };
}

async function verifyPlayIntegrity(
  integrityToken: string,
  expectedRequestHash: string,
  packageName: string,
  credentialsJson: string,
): Promise<string | null> {
  const auth = new GoogleAuth({
    credentials: JSON.parse(credentialsJson),
    scopes: ['https://www.googleapis.com/auth/playintegrity'],
  });
  const client = await auth.getClient();
  const access = await client.getAccessToken();
  if (!access.token) return 'Could not obtain Google access token.';

  const res = await fetch(
    `https://playintegrity.googleapis.com/v1/${encodeURIComponent(packageName)}:decodeIntegrityToken`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${access.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ integrityToken }),
    },
  );
  if (!res.ok) return 'Play Integrity verification request failed.';
  const data = await res.json();
  const payload = data?.tokenPayloadExternal;
  if (!payload) return 'Malformed Play Integrity response.';
  if (payload.requestDetails?.requestPackageName !== packageName) {
    return 'Play Integrity package mismatch.';
  }
  if (payload.requestDetails?.requestHash !== expectedRequestHash) {
    return 'Play Integrity request hash mismatch.';
  }
  const appVerdict = payload.appIntegrity?.appRecognitionVerdict;
  const deviceVerdicts: string[] = payload.deviceIntegrity?.deviceRecognitionVerdict ?? [];
  if (appVerdict !== 'PLAY_RECOGNIZED') {
    return 'App build is not Play-recognized.';
  }
  if (!deviceVerdicts.includes('MEETS_DEVICE_INTEGRITY')) {
    return 'Device failed Play Integrity check.';
  }
  return null;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) return json({ error: 'Missing Authorization header.' }, 401);

    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      return json({ error: 'Supabase server environment is not configured.' }, 500);
    }

    // 1. Authenticate caller JWT
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });
    const { data: { user }, error: userErr } = await userClient.auth.getUser();
    if (userErr || !user) return json({ error: 'Invalid or expired session.' }, 401);

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    const body = await req.json();
    const {
      payload,
      signature,
      integrity_token: integrityToken,
    } = body ?? {};

    if (!payload || typeof payload !== 'object' || typeof signature !== 'string') {
      return json({ error: 'Missing signed payload or signature.' }, 400);
    }

    const {
      session_id: sessionId,
      room_id: roomId,
      timestamp_ms: timestampMs,
      nonce,
      latitude,
      longitude,
      gps_accuracy_m: gpsAccuracyM,
      is_mock_location: isMockLocation,
      wifi_samples: wifiSamples = [],
      ble_rssi: bleRssi,
      ble_beacon_id: bleBeaconId,
      device_rssi: deviceRssi = [],
    } = payload as Record<string, unknown>;
    // Never trust any client-supplied presence_state; always compute server-side.

    if (typeof sessionId !== 'string' || typeof nonce !== 'string' || nonce.trim().length < 8) {
      return json({ error: 'Invalid session_id or nonce.' }, 400);
    }

    // 2. Reject mock location
    if (isMockLocation === true) {
      return json({ error: 'Mock location detected. Check-in rejected.' }, 403);
    }

    // 3. Reject stale timestamps (> 30s)
    if (typeof timestampMs !== 'number' || Math.abs(Date.now() - timestampMs) > 30_000) {
      return json({ error: 'Stale or invalid probe timestamp (>30s).' }, 400);
    }

    // 4. Require GPS coordinates
    if (
      typeof latitude !== 'number' ||
      typeof longitude !== 'number' ||
      !Number.isFinite(latitude) ||
      !Number.isFinite(longitude) ||
      (latitude === 0 && longitude === 0)
    ) {
      return json({ error: 'Valid GPS coordinates are required for check-in.' }, 400);
    }

    // 5. Verify fresh Play Integrity verdict when configured
    const canonical = canonicalStringify(payload);
    const packageName = Deno.env.get('PLAY_INTEGRITY_PACKAGE_NAME');
    const credentialsJson = Deno.env.get('GOOGLE_SERVICE_ACCOUNT_JSON');
    if (packageName && credentialsJson) {
      if (typeof integrityToken !== 'string' || !integrityToken) {
        return json({ error: 'Fresh Play Integrity token is required.' }, 403);
      }
      const reqHash = await sha256Hex(canonical);
      const integrityErr = await verifyPlayIntegrity(
        integrityToken,
        reqHash,
        packageName,
        credentialsJson,
      );
      if (integrityErr) {
        return json({ error: integrityErr }, 403);
      }
    }

    // 6. Verify approved bound device & full-payload HMAC-SHA256
    const { data: device, error: devErr } = await adminClient
      .from('devices')
      .select('id, device_secret, status')
      .eq('user_id', user.id)
      .eq('status', 'approved')
      .maybeSingle();

    if (devErr || !device) {
      return json({ error: 'Device is not approved. Bind this phone first.' }, 403);
    }

    const expectedSig = await hmacSha256Hex(device.device_secret, canonical);
    if (expectedSig.toLowerCase() !== signature.toLowerCase()) {
      return json({ error: 'Payload HMAC signature is invalid.' }, 403);
    }

    // 7. Verify session open, within window, and enrollment
    const { data: session, error: sessErr } = await adminClient
      .from('class_sessions')
      .select(
        'id, course_id, room_id, zone_layout_id, status, starts_at, ends_at, anchor_lat, anchor_lon, anchor_accuracy_m, anchor_wifi, zone_size, zone_radius_m, anchor_updated_at, ble_beacon_id',
      )
      .eq('id', sessionId)
      .maybeSingle();

    if (sessErr || !session) return json({ error: 'Session not found.' }, 404);
    if (session.status !== 'open') return json({ error: 'This attendance session is closed.' }, 400);
    if (session.ends_at && Date.now() > new Date(session.ends_at).getTime()) {
      return json({ error: 'The attendance detection window has ended.' }, 400);
    }

    const { data: enrollment } = await adminClient
      .from('course_enrollments')
      .select('student_id')
      .eq('course_id', session.course_id)
      .eq('student_id', user.id)
      .maybeSingle();
    if (!enrollment) return json({ error: 'You are not enrolled in this course.' }, 403);

    const targetRoomId = session.room_id ?? (typeof roomId === 'string' ? roomId : null);

    // 8. Fetch settings server-side (including soft campus CIDR allowlist)
    const { data: settings } = await adminClient
      .from('settings')
      .select('min_confidence_score, rssi_match_tolerance_db, allowed_campus_cidrs')
      .eq('id', 1)
      .maybeSingle();
    const minConfidence = Number(settings?.min_confidence_score ?? 0.65);
    const rssiTol = Number(settings?.rssi_match_tolerance_db ?? 12);
    const campusCidrs: string[] = Array.isArray(settings?.allowed_campus_cidrs)
      ? settings.allowed_campus_cidrs.map((c: unknown) => String(c))
      : [];
    const clientIp = extractClientIp(req);
    const campusIpMatch =
      campusCidrs.length === 0
        ? true
        : (clientIp !== null && campusCidrs.some((cidr) => ipInCidr(clientIp, cidr)));

    let presenceState = 'uncertain';
    let positioningMethod = 'uncalibrated';
    let confidenceScore = 0.25;
    let computedX: number | null = null;
    let computedY: number | null = null;
    let distanceFromRoomM: number | null = null;
    let trilaterationFallback = false;
    let onlineDeviceCount = 0;
    let message = 'Location uncertain. Routed for teacher review.';

    // 8.0 Fixed zone device RSSI trilateration when >= 3 online devices report RSSI
    const fiveMinAgoIso = new Date(Date.now() - 5 * 60 * 1000).toISOString();
    let devQuery = adminClient
      .from('zone_devices')
      .select('id, layout_id, mac, x_m, y_m, tx_power_dbm, path_loss_n, last_seen_at')
      .eq('is_active', true)
      .gte('last_seen_at', fiveMinAgoIso);
    if (session.zone_layout_id) {
      devQuery = devQuery.eq('layout_id', session.zone_layout_id);
    }
    const { data: onlineDevices } = await devQuery;
    onlineDeviceCount = onlineDevices?.length ?? 0;

    if (onlineDevices && onlineDevices.length >= 3) {
      const rssiById = new Map<string, number>();
      const rssiByMac = new Map<string, number>();
      if (Array.isArray(deviceRssi)) {
        for (const item of deviceRssi as Array<Record<string, unknown>>) {
          const r = item.rssi;
          if (typeof r !== 'number' || !Number.isFinite(r) || r >= 0) continue;
          if (typeof item.device_id === 'string' && item.device_id) {
            rssiById.set(item.device_id, r);
          }
          if (typeof item.mac === 'string' && item.mac) {
            rssiByMac.set(item.mac.toLowerCase(), r);
          }
        }
      }
      if (Array.isArray(wifiSamples)) {
        for (const s of wifiSamples as Array<Record<string, unknown>>) {
          const b = String(s.bssid ?? '').toLowerCase();
          if (b && typeof s.rssi === 'number' && !rssiByMac.has(b)) {
            rssiByMac.set(b, s.rssi);
          }
        }
      }

      const anchors: Array<{ x: number; y: number; rangeM: number }> = [];
      let layoutId: string | null = session.zone_layout_id ?? null;
      for (const dev of onlineDevices) {
        const rssi = rssiById.get(dev.id) ?? rssiByMac.get(String(dev.mac ?? '').toLowerCase());
        if (rssi !== undefined) {
          const tx = Number(dev.tx_power_dbm ?? -59);
          const n = Number(dev.path_loss_n ?? 2.4);
          const rangeM = estimateBleDistanceM(rssi, tx, n);
          anchors.push({ x: Number(dev.x_m), y: Number(dev.y_m), rangeM });
          layoutId ??= dev.layout_id ?? null;
        }
      }

      if (anchors.length >= 3 && layoutId) {
        const { data: layout } = await adminClient
          .from('zone_layouts')
          .select('width_m, length_m')
          .eq('id', layoutId)
          .maybeSingle();
        const pos = solveRtt2D(anchors);
        if (pos && layout) {
          computedX = Number(pos.x.toFixed(2));
          computedY = Number(pos.y.toFixed(2));
          const inside = isPointInRect(
            pos.x,
            pos.y,
            0,
            0,
            Number(layout.width_m),
            Number(layout.length_m),
          );
          positioningMethod = 'zone_fusion';
          const baseConf = inside ? 0.9 : 0.82;
          confidenceScore = Number(
            Math.max(0.1, baseConf - (campusIpMatch ? 0 : 0.15)).toFixed(3),
          );
          if (inside && confidenceScore >= minConfidence) {
            presenceState = 'detected';
            distanceFromRoomM = 0;
            message = `Trilaterated inside zone at (${computedX}m, ${computedY}m). Marked Present.`;
          } else if (inside) {
            presenceState = 'uncertain';
            message = `Inside zone at (${computedX}m, ${computedY}m) but off-campus IP lowered confidence.`;
          } else {
            presenceState = 'undetected';
            message = `Trilaterated outside zone at (${computedX}m, ${computedY}m).`;
          }
        }
      }
    } else {
      trilaterationFallback = true;
    }

    const hasZoneAnchor =
      typeof session.anchor_lat === 'number' &&
      typeof session.anchor_lon === 'number' &&
      Number.isFinite(session.anchor_lat) &&
      Number.isFinite(session.anchor_lon) &&
      !(session.anchor_lat === 0 && session.anchor_lon === 0);

    if (computedX === null && hasZoneAnchor) {
      const zoneRadiusM = Number(session.zone_radius_m ?? 22);
      const studentAcc = typeof gpsAccuracyM === 'number' ? gpsAccuracyM : 20;
      const anchorAcc = typeof session.anchor_accuracy_m === 'number'
        ? session.anchor_accuracy_m
        : 15;
      const gpsDist = haversineMeters(
        latitude,
        longitude,
        Number(session.anchor_lat),
        Number(session.anchor_lon),
      );
      distanceFromRoomM = gpsDist;

      // 8a. GPS score against teacher anchor
      const effectiveRadius = zoneRadiusM + Math.min(studentAcc + anchorAcc, 30) * 0.5;
      let gpsScore = 0;
      if (gpsDist <= effectiveRadius) {
        gpsScore = Math.max(0.55, 1 - gpsDist / Math.max(effectiveRadius * 1.6, 1));
      } else if (gpsDist <= effectiveRadius * 1.8) {
        gpsScore = 0.35;
      } else {
        gpsScore = 0.05;
      }

      // 8b. Wi-Fi similarity to teacher's latest anchor_wifi
      const anchorWifi = Array.isArray(session.anchor_wifi)
        ? (session.anchor_wifi as Array<Record<string, unknown>>)
        : [];
      const studentWifi = Array.isArray(wifiSamples)
        ? (wifiSamples as Array<Record<string, unknown>>)
        : [];
      const wifiSim = computeWifiAnchorSimilarity(studentWifi, anchorWifi, rssiTol);

      // 8c. BLE proximity to teacher beacon
      const beaconMatches =
        !session.ble_beacon_id ||
        !bleBeaconId ||
        String(bleBeaconId) === String(session.ble_beacon_id);
      let bleScore: number | null = null;
      let bleDistM: number | null = null;
      if (typeof bleRssi === 'number' && Number.isFinite(bleRssi) && bleRssi < 0 && beaconMatches) {
        bleDistM = estimateBleDistanceM(bleRssi);
        if (bleDistM <= zoneRadiusM) {
          bleScore = Math.max(0.7, 1 - bleDistM / Math.max(zoneRadiusM * 1.5, 1));
        } else if (bleDistM <= zoneRadiusM * 1.6) {
          bleScore = 0.4;
        } else {
          bleScore = 0.1;
        }
      }

      // 8d. Weighted fusion across available signals
      let weightSum = 0.4;
      let weighted = gpsScore * 0.4;
      const usedSignals = ['gps'];

      if (wifiSim.overlap > 0) {
        weightSum += 0.35;
        weighted += wifiSim.score * 0.35;
        usedSignals.push('wifi');
      }
      if (bleScore !== null) {
        weightSum += 0.35;
        weighted += bleScore * 0.35;
        usedSignals.push('ble');
      }

      const fused = Math.min(
        1,
        Math.max(0, weighted / weightSum - (campusIpMatch ? 0 : 0.15)),
      );
      confidenceScore = Number(fused.toFixed(3));
      positioningMethod = usedSignals.length >= 2
        ? 'zone_fusion'
        : bleScore !== null
          ? 'teacher_zone_ble'
          : wifiSim.overlap > 0
            ? 'teacher_zone_wifi'
            : 'teacher_zone_gps';

      if (gpsDist > Math.max(zoneRadiusM * 3, 90) && bleScore === null && wifiSim.overlap < 2) {
        presenceState = 'undetected';
        message = `Outside teacher zone (${Math.round(gpsDist)}m from anchor, radius ${Math.round(zoneRadiusM)}m).`;
      } else if (fused >= minConfidence) {
        presenceState = 'detected';
        message = `Verified inside teacher zone (${Math.round(gpsDist)}m from anchor · ${usedSignals.join('+').toUpperCase()}). Marked Present.`;
      } else if (fused >= 0.42) {
        presenceState = 'uncertain';
        message = `Near zone boundary (${Math.round(gpsDist)}m from anchor). Marked Uncertain for teacher review.`;
      } else {
        presenceState = 'undetected';
        message = `Outside teacher zone (${Math.round(gpsDist)}m from anchor).`;
      }
    } else if (targetRoomId) {
      const { data: room } = await adminClient
        .from('rooms')
        .select('id, building_id, floor_id, code, origin_x_m, origin_y_m, width_m, length_m')
        .eq('id', targetRoomId)
        .maybeSingle();

      if (room) {
        const { data: building } = await adminClient
          .from('buildings')
          .select('latitude, longitude, geofence_radius_m')
          .eq('id', room.building_id)
          .maybeSingle();

        const acc = typeof gpsAccuracyM === 'number' ? gpsAccuracyM : 25;
        let outsideGeofence = false;
        if (building && building.latitude !== 0 && building.longitude !== 0) {
          const dist = haversineMeters(
            latitude,
            longitude,
            Number(building.latitude),
            Number(building.longitude),
          );
          distanceFromRoomM = dist;
          if (acc <= 35 && dist > Number(building.geofence_radius_m) + acc) {
            outsideGeofence = true;
            presenceState = 'undetected';
            positioningMethod = 'building_geofence';
            confidenceScore = 0.9;
            message = `Outside building perimeter (${Math.round(dist)}m away).`;
          }
        }

        if (!outsideGeofence && Array.isArray(wifiSamples) && wifiSamples.length > 0) {
          // Tier 1: Server-side Wi-Fi RTT multilateration
          const { data: aps } = await adminClient
            .from('room_access_points')
            .select('bssid, pos_x_m, pos_y_m, supports_rtt')
            .eq('floor_id', room.floor_id);

          const rttAps = new Map<string, { x: number; y: number }>();
          for (const ap of aps ?? []) {
            if (ap.supports_rtt && ap.bssid) {
              rttAps.set(String(ap.bssid).toLowerCase(), {
                x: Number(ap.pos_x_m),
                y: Number(ap.pos_y_m),
              });
            }
          }

          const anchors: Array<{ x: number; y: number; rangeM: number }> = [];
          for (const s of wifiSamples as Array<Record<string, unknown>>) {
            const bssid = String(s.bssid ?? '').toLowerCase();
            const rttMm = s.rtt_distance_mm;
            if (typeof rttMm === 'number' && rttMm >= 0 && rttAps.has(bssid)) {
              const ap = rttAps.get(bssid)!;
              anchors.push({ x: ap.x, y: ap.y, rangeM: rttMm / 1000 });
            }
          }

          if (anchors.length >= 3) {
            const pos = solveRtt2D(anchors);
            if (pos) {
              computedX = pos.x;
              computedY = pos.y;
              positioningMethod = 'wifi_rtt';
              const inside = isPointInRect(
                pos.x,
                pos.y,
                Number(room.origin_x_m),
                Number(room.origin_y_m),
                Number(room.width_m),
                Number(room.length_m),
              );
              if (inside) {
                presenceState = 'detected';
                confidenceScore = 0.92;
                distanceFromRoomM = 0;
                message = 'Verified inside classroom via server-side Wi-Fi RTT. Marked Present.';
              } else {
                presenceState = 'undetected';
                confidenceScore = 0.85;
                message = 'Server-side Wi-Fi RTT placed device outside selected classroom.';
              }
            }
          }

          // Tier 2: Server-side Wi-Fi RSSI fingerprint matching
          if (presenceState === 'uncertain') {
            const { data: fps } = await adminClient
              .from('room_wifi_fingerprints')
              .select('samples')
              .eq('room_id', room.id);

            const liveRssi = new Map<string, number>();
            for (const s of wifiSamples as Array<Record<string, unknown>>) {
              const bssid = String(s.bssid ?? '').toLowerCase();
              if (bssid && typeof s.rssi === 'number') {
                liveRssi.set(bssid, s.rssi);
              }
            }

            let bestMeanDiff = Number.POSITIVE_INFINITY;
            let bestOverlap = 0;
            for (const fp of fps ?? []) {
              const refSamples = Array.isArray(fp.samples) ? fp.samples : [];
              let sumDiff = 0;
              let overlap = 0;
              for (const rs of refSamples as Array<Record<string, unknown>>) {
                const b = String(rs.bssid ?? '').toLowerCase();
                if (liveRssi.has(b) && typeof rs.rssi === 'number') {
                  sumDiff += Math.abs(liveRssi.get(b)! - rs.rssi);
                  overlap++;
                }
              }
              if (overlap >= 2) {
                const meanDiff = sumDiff / overlap;
                if (meanDiff < bestMeanDiff) {
                  bestMeanDiff = meanDiff;
                  bestOverlap = overlap;
                }
              }
            }

            if (bestOverlap >= 2 && bestMeanDiff <= rssiTol) {
              const score = Math.max(0.65, Math.min(0.95, 1 - bestMeanDiff / (rssiTol * 2.5)));
              if (score >= minConfidence) {
                presenceState = 'detected';
                positioningMethod = 'wifi_fingerprint';
                confidenceScore = score;
                distanceFromRoomM = 0;
                message = 'Verified inside classroom via server-side Wi-Fi fingerprint. Marked Present.';
              }
            }
          }
        }
      }
    }

    // 9. Persist via service-role-only RPC (enforces nonce uniqueness & rate limit)
    const { data: rpcResult, error: rpcErr } = await adminClient.rpc(
      'record_verified_presence',
      {
        p_student_id: user.id,
        p_session_id: sessionId,
        p_device_id: device.id,
        p_presence_state: presenceState,
        p_positioning_method: positioningMethod,
        p_confidence_score: confidenceScore,
        p_computed_x_m: computedX,
        p_computed_y_m: computedY,
        p_distance_from_room_m: distanceFromRoomM,
        p_signal_summary: {
          latitude,
          longitude,
          gps_accuracy_m: gpsAccuracyM ?? null,
          wifi_sample_count: Array.isArray(wifiSamples) ? wifiSamples.length : 0,
          ble_rssi: typeof bleRssi === 'number' ? bleRssi : null,
          zone_size: session.zone_size ?? null,
          zone_radius_m: session.zone_radius_m ?? null,
          campus_ip_match: campusIpMatch,
          online_zone_devices: onlineDeviceCount,
          trilateration_fallback: trilaterationFallback,
        },
        p_nonce: nonce,
      },
    );

    if (rpcErr) {
      return json({ error: rpcErr.message }, 400);
    }

    return json({
      ...rpcResult,
      message,
    });
  } catch (err) {
    return json({ error: err instanceof Error ? err.message : String(err) }, 500);
  }
});
