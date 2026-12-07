// Supabase Edge Function: device-heartbeat
//
// Called periodically by fixed BLE/Wi-Fi zone devices (or a local gateway script)
// with their device_id, mac, or ip_address to mark them online (last_seen_at = now()).

import { createClient } from 'npm:@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-heartbeat-secret',
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function extractClientIp(req: Request): string | null {
  const forwarded = req.headers.get('x-forwarded-for');
  if (forwarded) {
    const first = forwarded.split(',')[0]?.trim();
    if (first) return first;
  }
  const cfIp = req.headers.get('cf-connecting-ip')?.trim();
  if (cfIp) return cfIp;
  return null;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const expectedSecret = Deno.env.get('DEVICE_HEARTBEAT_SECRET');
    if (expectedSecret) {
      const provided = req.headers.get('x-heartbeat-secret')?.trim();
      if (!provided || provided !== expectedSecret) {
        return json({ error: 'Unauthorized device heartbeat.' }, 401);
      }
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!supabaseUrl || !serviceRoleKey) {
      return json({ error: 'Supabase server environment is not configured.' }, 500);
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    const body = await req.json().catch(() => ({}));
    const deviceId = typeof body?.device_id === 'string' ? body.device_id.trim() : '';
    const mac = typeof body?.mac === 'string' ? body.mac.trim().toLowerCase() : '';
    const ipAddress =
      (typeof body?.ip_address === 'string' && body.ip_address.trim()) ||
      extractClientIp(req) ||
      '';

    if (!deviceId && !mac && !ipAddress) {
      return json({ error: 'Provide device_id, mac, or ip_address.' }, 400);
    }

    let query = adminClient.from('zone_devices').select('id, name, ip_address, mac');
    if (deviceId) {
      query = query.eq('id', deviceId);
    } else if (mac) {
      query = query.ilike('mac', mac);
    } else {
      query = query.eq('ip_address', ipAddress);
    }

    const { data: device, error: findErr } = await query.maybeSingle();
    if (findErr || !device) {
      return json({ error: 'Zone device not found.' }, 404);
    }

    const nowIso = new Date().toISOString();
    const updatePayload: Record<string, unknown> = {
      last_seen_at: nowIso,
      is_active: true,
    };
    if (ipAddress && !device.ip_address) {
      updatePayload.ip_address = ipAddress;
    }

    const { error: updateErr } = await adminClient
      .from('zone_devices')
      .update(updatePayload)
      .eq('id', device.id);

    if (updateErr) {
      return json({ error: updateErr.message }, 400);
    }

    return json({
      ok: true,
      device_id: device.id,
      name: device.name,
      last_seen_at: nowIso,
    });
  } catch (err) {
    return json({ error: err instanceof Error ? err.message : String(err) }, 500);
  }
});
