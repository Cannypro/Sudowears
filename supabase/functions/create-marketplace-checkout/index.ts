import { createClient } from 'npm:@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': (Deno.env.get('APP_BASE_URL') ? new URL(Deno.env.get('APP_BASE_URL')!).origin : 'null'),
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  const requestOrigin = req.headers.get('origin');
  const configuredOrigin = Deno.env.get('APP_BASE_URL');
  if (requestOrigin && (!configuredOrigin || requestOrigin !== new URL(configuredOrigin).origin)) return json({ error: 'Origin not allowed.' }, 403);
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader?.startsWith('Bearer ')) return json({ error: 'Sign in before checkout.' }, 401);

    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const secretKey = Deno.env.get('FLW_SECRET_KEY');
    const baseUrl = Deno.env.get('APP_BASE_URL');
    const mode = Deno.env.get('FLW_MODE') ?? 'test';
    const liveEnabled = Deno.env.get('ALLOW_LIVE_CHECKOUT') === 'true';

    if (!secretKey || !baseUrl) return json({ error: 'Payment service is not configured.' }, 503);
    if (!['test', 'live'].includes(mode)) return json({ error: 'Invalid payment environment configuration.' }, 500);
    if (mode === 'live' && !liveEnabled) return json({ error: 'Live checkout has not been explicitly enabled.' }, 403);

    const token = authHeader.slice('Bearer '.length);
    const authClient = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { persistSession: false } });
    const { data: userResult, error: userError } = await authClient.auth.getUser(token);
    if (userError || !userResult.user || !userResult.user.email) return json({ error: 'Your session could not be verified.' }, 401);

    const { items, delivery_note } = await req.json();
    if (!Array.isArray(items) || items.length < 1 || items.length > 20) return json({ error: 'Your bag is empty or too large.' }, 400);

    const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
    const txRef = `TL-${crypto.randomUUID()}`;
    const { data: order, error: orderError } = await admin.rpc('tl_create_order_for_checkout', {
      p_buyer_id: userResult.user.id,
      p_items: items,
      p_delivery_note: typeof delivery_note === 'string' ? delivery_note.slice(0, 1000) : '',
      p_tx_ref: txRef,
      p_environment: mode,
    });
    if (orderError || !order) return json({ error: orderError?.message ?? 'Could not prepare the order.' }, 400);

    const { data: payout, error: payoutError } = await admin.from('tl_seller_payment_accounts')
      .select('subaccount_id,onboarding_status').eq('seller_id', order.seller_id).maybeSingle();
    if (payoutError || !payout?.subaccount_id || payout.onboarding_status !== 'ready') {
      await admin.rpc('tl_fail_order_payment', { p_order_id: order.order_id, p_tx_ref: txRef, p_status: 'failed' });
      return json({ error: 'This seller is not ready to receive marketplace payments yet. Please contact support.' }, 409);
    }

    const sellerAmount = Number((Number(order.seller_allocation_kobo) / 100).toFixed(2));
    const amount = Number((Number(order.subtotal_kobo) / 100).toFixed(2));
    const { error: ledgerError } = await admin.from('tl_unified_payments').insert({
      user_id: userResult.user.id, purpose: 'marketplace_order', order_id: order.order_id,
      provider: 'flutterwave', provider_reference: txRef, currency: 'NGN',
      gross_amount_kobo: Number(order.subtotal_kobo), platform_fee_kobo: Number(order.commission_kobo),
      seller_allocation_kobo: Number(order.seller_allocation_kobo), payment_status: 'pending',
      environment: mode, metadata: { split_model: 'seller_fixed_allocation_90_percent' },
    });
    if (ledgerError) {
      await admin.rpc('tl_fail_order_payment', { p_order_id: order.order_id, p_tx_ref: txRef, p_status: 'failed' });
      return json({ error: 'Could not create the payment record.' }, 500);
    }
    const payload = {
      tx_ref: txRef,
      amount,
      currency: 'NGN',
      redirect_url: `${baseUrl.replace(/\/$/, '')}/?payment=1`,
      payment_options: 'card',
      customer: { email: userResult.user.email, name: userResult.user.user_metadata?.full_name ?? userResult.user.email },
      customizations: { title: 'Thrift Link', description: 'Secure marketplace checkout', logo: '' },
      meta: { order_id: order.order_id, buyer_id: userResult.user.id, split_model: 'seller_fixed_allocation_90_percent' },
      subaccounts: [{
        id: payout.subaccount_id,
        transaction_charge_type: 'flat_subaccount',
        transaction_charge: sellerAmount,
      }],
    };

    const response = await fetch('https://api.flutterwave.com/v3/payments', {
      method: 'POST',
      headers: { Authorization: `Bearer ${secretKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    const provider = await response.json();
    if (!response.ok || provider.status !== 'success' || !provider.data?.link) {
      await admin.rpc('tl_fail_order_payment', { p_order_id: order.order_id, p_tx_ref: txRef, p_status: 'failed' });
      await admin.from('tl_unified_payments').update({ payment_status: 'failed' }).eq('provider', 'flutterwave').eq('provider_reference', txRef);
      return json({ error: 'Flutterwave could not start the checkout. Please try again or contact support.' }, 502);
    }

    return json({ checkout_url: provider.data.link, order_id: order.order_id, tx_ref: txRef });
  } catch (error) {
    console.error('create-marketplace-checkout failed:', error instanceof Error ? error.message : 'unknown error');
    return json({ error: 'Checkout could not be started. Please try again.' }, 500);
  }
});
