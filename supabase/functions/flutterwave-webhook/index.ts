import { createClient } from 'npm:@supabase/supabase-js@2';
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json'}});
function constantTimeEqual(left:string,right:string){
  const length=Math.max(left.length,right.length);let difference=left.length^right.length;
  for(let i=0;i<length;i++)difference|=(left.charCodeAt(i)||0)^(right.charCodeAt(i)||0);
  return difference===0;
}
Deno.serve(async(req)=>{
 if(req.method!=='POST')return reply({error:'Method not allowed'},405);
 try{
  const expected=Deno.env.get('FLW_WEBHOOK_SECRET_HASH');const supplied=req.headers.get('verif-hash');
  if(!expected||!supplied||!constantTimeEqual(supplied,expected))return reply({error:'Invalid webhook signature'},401);
  const payload=await req.json();const txId=payload?.data?.id;const txRef=payload?.data?.tx_ref;
  if(!txId||typeof txRef!=='string')return reply({received:true,ignored:true});
  const url=Deno.env.get('SUPABASE_URL')!,service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,secret=Deno.env.get('FLW_SECRET_KEY');
  if(!secret||!service)return reply({error:'Webhook server not configured'},503);
  const admin=createClient(url,service,{auth:{persistSession:false}});
  const verify=await fetch(`https://api.flutterwave.com/v3/transactions/${encodeURIComponent(String(txId))}/verify`,{headers:{Authorization:`Bearer ${secret}`}});
  const provider=await verify.json();const d=provider?.data;
  if(!verify.ok||provider.status!=='success'||!d||String(d.id)!==String(txId)||d.tx_ref!==txRef)return reply({error:'Provider verification failed'},502);
  const {data:order}=await admin.from('tl_orders').select('*').eq('tx_ref',txRef).maybeSingle();
  if(order){
   const amountMatches=Math.abs(Number(d.amount)-Number(order.total_kobo)/100)<0.01;
   if(d.status==='successful'&&d.currency==='NGN'&&amountMatches){
    const feeKobo=Number.isFinite(Number(d.app_fee))?Math.round(Number(d.app_fee)*100):null;
    const {error}=await admin.rpc('tl_confirm_order_payment',{p_order_id:order.id,p_tx_ref:txRef,p_provider_transaction_id:String(d.id),p_provider_fee_kobo:feeKobo});
    if(error)return reply({error:'Order reconciliation failed'},500);
    const {error:ledgerError}=await admin.from('tl_unified_payments').upsert({user_id:order.buyer_id,purpose:'marketplace_order',order_id:order.id,provider:'flutterwave',provider_reference:txRef,provider_transaction_id:String(d.id),currency:'NGN',gross_amount_kobo:Number(order.total_kobo),platform_fee_kobo:Number(order.commission_kobo),seller_allocation_kobo:Number(order.seller_allocation_kobo),provider_fee_kobo:feeKobo,payment_status:'successful',environment:order.payment_environment,confirmed_at:new Date().toISOString()},{onConflict:'provider,provider_reference'});
    if(ledgerError)return reply({error:'Payment ledger reconciliation failed'},500);
    return reply({received:true,processed:true});
   }
   if(['failed','cancelled'].includes(String(d.status))){
    await admin.rpc('tl_fail_order_payment',{p_order_id:order.id,p_tx_ref:txRef,p_status:d.status==='cancelled'?'cancelled':'failed'});
    await admin.from('tl_unified_payments').update({payment_status:d.status==='cancelled'?'cancelled':'failed'}).eq('provider','flutterwave').eq('provider_reference',txRef);
   }
   return reply({received:true,processed:false});
  }
  const {data:campaign}=await admin.from('tl_sponsored_campaigns').select('*').eq('payment_ref',txRef).maybeSingle();
  if(campaign&&d.status==='successful'&&d.currency==='NGN'&&Math.abs(Number(d.amount)-Number(campaign.price_kobo)/100)<0.01){
   const {error}=await admin.from('tl_sponsored_campaigns').update({status:'paid_pending_review'}).eq('id',campaign.id);
   if(error)return reply({error:'Campaign reconciliation failed'},500);
   const {error:ledgerError}=await admin.from('tl_unified_payments').upsert({user_id:campaign.owner_id,purpose:'sponsorship',campaign_id:campaign.id,provider:'flutterwave',provider_reference:txRef,provider_transaction_id:String(d.id),currency:'NGN',gross_amount_kobo:Number(campaign.price_kobo),platform_fee_kobo:0,seller_allocation_kobo:0,provider_fee_kobo:Number.isFinite(Number(d.app_fee))?Math.round(Number(d.app_fee)*100):null,payment_status:'successful',environment:Deno.env.get('FLW_MODE')??'test',confirmed_at:new Date().toISOString()},{onConflict:'provider,provider_reference'});
   if(ledgerError)return reply({error:'Campaign payment ledger reconciliation failed'},500);
   return reply({received:true,processed:true});
  }
  return reply({received:true,ignored:true});
 }catch(error){console.error('webhook error:',error instanceof Error?error.message:'unknown');return reply({error:'Webhook processing failed'},500);}
});
