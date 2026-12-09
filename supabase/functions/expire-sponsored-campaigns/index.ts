import { createClient } from 'npm:@supabase/supabase-js@2';
Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('Method not allowed', { status: 405 });
  const secret = Deno.env.get('CRON_SECRET');
  if (!secret || req.headers.get('x-cron-secret') !== secret) return new Response('Unauthorized', { status: 401 });
  const client = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
  const now = new Date().toISOString();
  const { data, error } = await client.from('tl_sponsored_campaigns')
    .update({ status: 'completed' }).eq('status', 'active').lt('ends_at', now).select('id');
  if (error) {
    console.error('campaign expiry failed:', error.message);
    return new Response('Failed', { status: 500 });
  }
  return Response.json({ expired: data?.length ?? 0 });
});
