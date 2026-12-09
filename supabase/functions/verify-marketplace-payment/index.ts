import { createClient } from 'npm:@supabase/supabase-js@2';
const cors={ 'Access-Control-Allow-Origin':(Deno.env.get('APP_BASE_URL') ? new URL(Deno.env.get('APP_BASE_URL')!).origin : 'null'),'Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS' };
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async(req)=>{
 const requestOrigin=req.headers.get('origin');const configuredOrigin=Deno.env.get('APP_BASE_URL');if(requestOrigin&&(!configuredOrigin||requestOrigin!==new URL(configuredOrigin).origin))return reply({error:'Origin not allowed.'},403);
 if(req.method==='OPTIONS')return new Response('ok',{headers:cors});
 if(req.method!=='POST')return reply({error:'Method not allowed'},405);
 try{
  const auth=req.headers.get('Authorization');if(!auth?.startsWith('Bearer '))return reply({error:'Sign in required.'},401);
  const url=Deno.env.get('SUPABASE_URL')!,anon=Deno.env.get('SUPABASE_ANON_KEY')!,service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,secret=Deno.env.get('FLW_SECRET_KEY');
  if(!secret)return reply({error:'Payment verification is not configured.'},503);
  const token=auth.slice(7);const authClient=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
  const {data:userData,error:userError}=await authClient.auth.getUser(token);if(userError||!userData.user)return reply({error:'Session is invalid.'},401);
  const {tx_ref,transaction_id}=await req.json();if(typeof tx_ref!=='string'||typeof transaction_id!=='string')return reply({error:'Missing transaction reference.'},400);
  const admin=createClient(url,service,{auth:{persistSession:false}});
  const providerResponse=await fetch(`https://api.flutterwave.com/v3/transactions/${encodeURIComponent(transaction_id)}/verify`,{headers:{Authorization:`Bearer ${secret}`} });
  const provider=await providerResponse.json();const d=provider?.data;
  if(!providerResponse.ok||provider.status!=='success'||!d||String(d.id)!==String(transaction_id))return reply({error:'Flutterwave has not confirmed this payment yet.'},409);
  const {data:order}=await admin.from('tl_orders').select('*').eq('tx_ref',tx_ref).eq('buyer_id',userData.user.id).maybeSingle();
  if(order){
   const amount=Number(order.total_kobo)/100;
   const sameRef=d.tx_ref===tx_ref;const sameAmount=Math.abs(Number(d.amount)-amount)<0.01;const sameCurrency=d.currency==='NGN';
   if(d.status==='successful'&&sameRef&&sameAmount&&sameCurrency){
    const feeKobo=Number.isFinite(Number(d.app_fee))?Math.round(Number(d.app_fee)*100):null;
    const {error}=await admin.rpc('tl_confirm_order_payment',{p_order_id:order.id,p_tx_ref:tx_ref,p_provider_transaction_id:String(d.id),p_provider_fee_kobo:feeKobo});
    if(error)return reply({error:'Payment was verified but order reconciliation needs support review.'},409);
    const {error:ledgerError}=await admin.from('tl_unified_payments').upsert({user_id:order.buyer_id,purpose:'marketplace_order',order_id:order.id,provider:'flutterwave',provider_reference:tx_ref,provider_transaction_id:String(d.id),currency:'NGN',gross_amount_kobo:Number(order.total_kobo),platform_fee_kobo:Number(order.commission_kobo),seller_allocation_kobo:Number(order.seller_allocation_kobo),provider_fee_kobo:feeKobo,payment_status:'successful',environment:order.payment_environment,confirmed_at:new Date().toISOString()},{onConflict:'provider,provider_reference'});
    if(ledgerError)return reply({error:'Payment is confirmed but the payment ledger needs support reconciliation.'},409);
    return reply({status:'verified',order_id:order.id});
   }
   if(['failed','cancelled'].includes(String(d.status))){await admin.rpc('tl_fail_order_payment',{p_order_id:order.id,p_tx_ref:tx_ref,p_status:d.status==='cancelled'?'cancelled':'failed'});await admin.from('tl_unified_payments').update({payment_status:d.status==='cancelled'?'cancelled':'failed'}).eq('provider','flutterwave').eq('provider_reference',tx_ref);return reply({status:d.status,error:'Payment was not successful.'},402);}
  }
  const {data:campaign}=await admin.from('tl_sponsored_campaigns').select('*').eq('payment_ref',tx_ref).eq('owner_id',userData.user.id).maybeSingle();
  if(campaign){
   const amount=Number(campaign.price_kobo)/100;
   if(d.status==='successful'&&d.tx_ref===tx_ref&&d.currency==='NGN'&&Math.abs(Number(d.amount)-amount)<0.01){
    const {error}=await admin.from('tl_sponsored_campaigns').update({status:'paid_pending_review'}).eq('id',campaign.id);
    if(error)return reply({error:'Payment verified but campaign update needs support review.'},409);
    const {error:ledgerError}=await admin.from('tl_unified_payments').upsert({user_id:campaign.owner_id,purpose:'sponsorship',campaign_id:campaign.id,provider:'flutterwave',provider_reference:tx_ref,provider_transaction_id:String(d.id),currency:'NGN',gross_amount_kobo:Number(campaign.price_kobo),platform_fee_kobo:0,seller_allocation_kobo:0,provider_fee_kobo:Number.isFinite(Number(d.app_fee))?Math.round(Number(d.app_fee)*100):null,payment_status:'successful',environment:Deno.env.get('FLW_MODE')??'test',confirmed_at:new Date().toISOString()},{onConflict:'provider,provider_reference'});
    if(ledgerError)return reply({error:'Campaign is confirmed but the payment ledger needs support reconciliation.'},409);
    return reply({status:'verified',campaign_id:campaign.id});
   }
  }
  return reply({status:'pending',message:'Payment is still being confirmed or could not be matched to this account.'},202);
 }catch(error){console.error('verify payment error:',error instanceof Error?error.message:'unknown');return reply({error:'Could not verify payment. Please contact support.'},500);}
});
