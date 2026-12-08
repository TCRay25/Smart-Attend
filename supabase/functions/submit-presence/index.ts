// Supabase Edge Function: submit-presence (Part 9A)
//
// Accepts ONLY raw sensor/location telemetry from authenticated students:
//   session_id, timestamp, nonce, gps {lat, lon, accuracy},
//   wifi [{bssid, rssi}], ble {rssi, seen}, offline, integrity_token, signature.
// NEVER accepts presence_state, confidence, or x/y from the client.
//
// Verifies JWT, active student role, enrollment (with Part 7 enrolled_at rule),
// session open & within window, approved device, HMAC-SHA256 over canonical JSON,
// timestamp freshness (<=30s live or <=settings.offline_grace_seconds offline),
// Play Integrity (when REQUIRE_INTEGRITY=true via verify-integrity), scores
// GPS + Wi-Fi cosine similarity + BLE RSSI against the latest teacher anchor,
// and writes exclusively via the service-role-only `record_presence_result` RPC.

import { createClient } from 'npm:@supabase/supabase-js@2';
import {
  DEFAULT_ZONE_CONFIG,
  type WifiSample,
  type ZoneAnchor,
  type ZoneScoringConfig,
  type ZoneSize,
  canonicalStringify,
  scoreZonePresence,
  validateProbeInput,
  validateProbeTimestamp,
} from './scoring.ts';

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

function timingSafeEqualHex(a: string, b: string): boolean {
  const aLow = a.toLowerCase();
  const bLow = b.toLowerCase();
  if (aLow.length !== bLow.length) return false;
  let diff = 0;
  for (let i = 0; i < aLow.length; i++) {
    diff |= aLow.charCodeAt(i) ^ bLow.charCodeAt(i);
  }
  return diff === 0;
}

function parseAnchorWifi(raw: unknown): WifiSample[] {
  if (!Array.isArray(raw)) return [];
  const out: WifiSample[] = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const rec = item as Record<string, unknown>;
    const bssid = typeof rec.bssid === 'string' ? rec.bssid.trim().toLowerCase() : '';
    const rssi = rec.rssi;
    if (bssid && typeof rssi === 'number' && Number.isFinite(rssi) && rssi < 0) {
      out.push({ bssid, rssi });
    }
  }
  return out;
}

async function verifyIntegrityViaFunction(
  supabaseUrl: string,
  anonKey: string,
  authHeader: string,
  integrityToken: string,
  device: { fingerprint_hash: string; platform: string; model: string; os_version: string; device_secret: string },
): Promise<string | null> {
  const res = await fetch(`${supabaseUrl}/functions/v1/verify-integrity`, {
    method: 'POST',
    headers: {
      Authorization: authHeader,
      apikey: anonKey,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      integrity_token: integrityToken,
      fingerprint_hash: device.fingerprint_hash,
      platform: device.platform,
      model: device.model,
      os_version: device.os_version,
      device_secret: device.device_secret,
    }),
  });
  if (!res.ok) {
    try {
      const errBody = await res.json();
      return String(errBody?.error ?? 'Play Integrity verification failed.');
    } catch {
      return 'Play Integrity verification failed.';
    }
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

    // 1. Verify JWT
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });
    const { data: { user }, error: userErr } = await userClient.auth.getUser();
    if (userErr || !user) return json({ error: 'Invalid or expired session.' }, 401);

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    // 2. Verify active student role
    const { data: profile, error: profErr } = await adminClient
      .from('users')
      .select('id, role, status')
      .eq('id', user.id)
      .maybeSingle();

    if (profErr || !profile || profile.role !== 'student' || profile.status !== 'active') {
      return json({ error: 'Active student account is required.' }, 403);
    }

    // 3. Parse & strictly validate raw probe payload
    const body = await req.json();
    const {
      payload,
      signature: topSignature,
      integrity_token: topIntegrityToken,
    } = (body ?? {}) as Record<string, unknown>;

    // Support either { payload: {...}, signature, integrity_token } or flat body with signature
    const rawPayloadObj =
      payload && typeof payload === 'object' && !Array.isArray(payload)
        ? (payload as Record<string, unknown>)
        : (() => {
            const clone: Record<string, unknown> = { ...(body ?? {}) };
            delete clone.signature;
            delete clone.integrity_token;
            return clone;
          })();

    const signature =
      typeof topSignature === 'string'
        ? topSignature
        : typeof (body as Record<string, unknown>)?.signature === 'string'
          ? String((body as Record<string, unknown>).signature)
          : '';

    const integrityToken =
      typeof topIntegrityToken === 'string'
        ? topIntegrityToken
        : typeof (body as Record<string, unknown>)?.integrity_token === 'string'
          ? String((body as Record<string, unknown>).integrity_token)
          : '';

    if (!signature) {
      return json({ error: 'Missing payload HMAC signature.' }, 400);
    }

    const parsed = validateProbeInput(rawPayloadObj);
    if (!parsed.ok) {
      return json({ error: parsed.error }, 400);
    }
    const probe = parsed.value;

    if (probe.isMockLocation) {
      return json({ error: 'Mock location detected. Check-in rejected.' }, 403);
    }

    // 4. Load settings (grace period, BLE thresholds, radii, score weights)
    const { data: settingsRow } = await adminClient
      .from('settings')
      .select(
        'offline_grace_seconds, zone_ble_rssi_small, zone_ble_rssi_medium, zone_ble_rssi_large, zone_radius_small_m, zone_radius_medium_m, zone_radius_large_m, zone_weight_gps, zone_weight_wifi, zone_weight_ble',
      )
      .eq('id', 1)
      .maybeSingle();

    const offlineGraceSeconds = Number(settingsRow?.offline_grace_seconds ?? 300);
    const tsCheck = validateProbeTimestamp(
      probe.timestampMs,
      Date.now(),
      probe.offline,
      offlineGraceSeconds,
    );
    if (!tsCheck.ok) {
      return json({ error: tsCheck.error }, 400);
    }

    // 5. Verify approved device & HMAC-SHA256 over canonical JSON of whole payload
    const { data: device, error: devErr } = await adminClient
      .from('devices')
      .select('id, fingerprint_hash, platform, model, os_version, device_secret, status')
      .eq('user_id', user.id)
      .eq('status', 'approved')
      .maybeSingle();

    if (devErr || !device) {
      return json({ error: 'Device is not approved. Bind this phone first.' }, 403);
    }

    const canonical = canonicalStringify(rawPayloadObj);
    const expectedSig = await hmacSha256Hex(device.device_secret, canonical);
    if (!timingSafeEqualHex(expectedSig, signature)) {
      return json({ error: 'Payload HMAC signature is invalid.' }, 403);
    }

    // 6. Optional Play Integrity verification via existing verify-integrity function
    const requireIntegrity = (Deno.env.get('REQUIRE_INTEGRITY') ?? 'false').toLowerCase() === 'true';
    if (requireIntegrity) {
      if (!integrityToken) {
        return json({ error: 'Play Integrity token is required.' }, 403);
      }
      const integrityErr = await verifyIntegrityViaFunction(
        supabaseUrl,
        anonKey,
        authHeader,
        integrityToken,
        device,
      );
      if (integrityErr) {
        return json({ error: integrityErr }, 403);
      }
    }

    // 7. Verify session open, not past ends_at (respecting offline grace), and enrollment with enrolled_at rule
    const { data: session, error: sessErr } = await adminClient
      .from('class_sessions')
      .select(
        'id, course_id, status, starts_at, ends_at, zone_size, zone_radius_m, anchor_lat, anchor_lon, anchor_accuracy_m, anchor_wifi, anchor_ble_id, ble_beacon_id',
      )
      .eq('id', probe.sessionId)
      .maybeSingle();

    if (sessErr || !session) return json({ error: 'Session not found.' }, 404);

    const endsAtMs = session.ends_at ? new Date(session.ends_at).getTime() : null;
    if (session.status !== 'open') {
      const withinGrace =
        probe.offline && endsAtMs !== null && Date.now() <= endsAtMs + offlineGraceSeconds * 1000;
      if (!withinGrace) {
        return json({ error: 'This attendance session is closed.' }, 400);
      }
    } else if (endsAtMs !== null) {
      const limitMs = probe.offline ? endsAtMs + offlineGraceSeconds * 1000 : endsAtMs;
      if (Date.now() > limitMs) {
        return json({ error: 'The attendance detection window has ended.' }, 400);
      }
    }

    const { data: enrollment } = await adminClient
      .from('course_enrollments')
      .select('student_id, enrolled_at')
      .eq('course_id', session.course_id)
      .eq('student_id', user.id)
      .maybeSingle();

    if (!enrollment) {
      return json({ error: 'You are not enrolled in this course.' }, 403);
    }
    const startsAtMs = new Date(session.starts_at).getTime();
    const enrolledAtMs = new Date(enrollment.enrolled_at).getTime();
    if (startsAtMs < enrolledAtMs - 15 * 60 * 1000) {
      return json({ error: 'You were enrolled after this session started.' }, 403);
    }

    // 8. Fetch latest anchor snapshot (preferring latest session_anchor_history if present)
    const { data: latestAnchorRow } = await adminClient
      .from('session_anchor_history')
      .select('anchor_lat, anchor_lon, anchor_accuracy_m, anchor_wifi')
      .eq('session_id', session.id)
      .order('captured_at', { ascending: false })
      .limit(1)
      .maybeSingle();

    const zoneSize = (['small', 'medium', 'large'].includes(String(session.zone_size))
      ? session.zone_size
      : 'medium') as ZoneSize;

    const config: ZoneScoringConfig = {
      bleThresholds: {
        small: Number(settingsRow?.zone_ble_rssi_small ?? DEFAULT_ZONE_CONFIG.bleThresholds.small),
        medium: Number(settingsRow?.zone_ble_rssi_medium ?? DEFAULT_ZONE_CONFIG.bleThresholds.medium),
        large: Number(settingsRow?.zone_ble_rssi_large ?? DEFAULT_ZONE_CONFIG.bleThresholds.large),
      },
      radiiM: {
        small: Number(settingsRow?.zone_radius_small_m ?? DEFAULT_ZONE_CONFIG.radiiM.small),
        medium: Number(settingsRow?.zone_radius_medium_m ?? DEFAULT_ZONE_CONFIG.radiiM.medium),
        large: Number(settingsRow?.zone_radius_large_m ?? DEFAULT_ZONE_CONFIG.radiiM.large),
      },
      weights: {
        gps: Number(settingsRow?.zone_weight_gps ?? DEFAULT_ZONE_CONFIG.weights.gps),
        wifi: Number(settingsRow?.zone_weight_wifi ?? DEFAULT_ZONE_CONFIG.weights.wifi),
        ble: Number(settingsRow?.zone_weight_ble ?? DEFAULT_ZONE_CONFIG.weights.ble),
      },
    };

    const anchor: ZoneAnchor = {
      lat:
        typeof latestAnchorRow?.anchor_lat === 'number'
          ? latestAnchorRow.anchor_lat
          : typeof session.anchor_lat === 'number'
            ? session.anchor_lat
            : null,
      lon:
        typeof latestAnchorRow?.anchor_lon === 'number'
          ? latestAnchorRow.anchor_lon
          : typeof session.anchor_lon === 'number'
            ? session.anchor_lon
            : null,
      accuracyM:
        typeof latestAnchorRow?.anchor_accuracy_m === 'number'
          ? latestAnchorRow.anchor_accuracy_m
          : typeof session.anchor_accuracy_m === 'number'
            ? session.anchor_accuracy_m
            : 15,
      wifi: parseAnchorWifi(latestAnchorRow?.anchor_wifi ?? session.anchor_wifi),
      zoneSize,
      zoneRadiusM:
        typeof session.zone_radius_m === 'number' && session.zone_radius_m > 0
          ? session.zone_radius_m
          : config.radiiM[zoneSize],
      anchorBleId: String(session.anchor_ble_id ?? session.ble_beacon_id ?? ''),
    };

    // 9. Compute server-side score
    const scored = scoreZonePresence(probe, anchor, config);

    // 10. Persist via service-role-only record_presence_result RPC
    //     (enforces nonce uniqueness and 6 probes/min rate limit)
    const { data: rpcResult, error: rpcErr } = await adminClient.rpc(
      'record_presence_result',
      {
        p_student_id: user.id,
        p_session_id: session.id,
        p_device_id: device.id,
        p_presence_state: scored.presenceState,
        p_positioning_method: scored.positioningMethod,
        p_confidence_score: scored.confidenceScore,
        p_distance_m: scored.distanceM,
        p_computed_x_m: null,
        p_computed_y_m: null,
        p_signal_summary: {
          gps_present: probe.gps !== null,
          gps_accuracy_m: probe.gps?.accuracy ?? null,
          wifi_sample_count: probe.wifi.length,
          ble_seen: probe.ble.seen,
          ble_rssi: probe.ble.rssi,
          gps_score: scored.gpsScore,
          wifi_score: scored.wifiScore,
          ble_score: scored.bleScore,
          offline: probe.offline,
        },
        p_nonce: probe.nonce,
        p_is_offline: probe.offline,
      },
    );

    if (rpcErr) {
      const msg = rpcErr.message ?? 'Could not record presence.';
      const status = msg.toLowerCase().includes('rate limit') ? 429 : 400;
      return json({ error: msg }, status);
    }

    // Never return secrets or anchor coordinates/Wi-Fi data to the student.
    return json({
      status: rpcResult?.status ?? (scored.presenceState === 'detected' ? 'present' : 'absent'),
      presence_state: scored.presenceState,
      confidence_score: scored.confidenceScore,
      positioning_method: scored.positioningMethod,
      offline: probe.offline,
      explanation: scored.explanation,
      message: scored.explanation,
    });
  } catch (err) {
    return json({ error: err instanceof Error ? err.message : String(err) }, 500);
  }
});
