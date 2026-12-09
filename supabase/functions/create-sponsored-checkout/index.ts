import { createClient } from 'npm:@supabase/supabase-js@2';
const cors={ 'Access-Control-Allow-Origin':(Deno.env.get('APP_BASE_URL') ? new URL(Deno.env.get('APP_BASE_URL')!).origin : 'null'),'Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS' };
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async(req)=>{
 const requestOrigin=req.headers.get('origin');const configuredOrigin=Deno.env.get('APP_BASE_URL');if(requestOrigin&&(!configuredOrigin||requestOrigin!==new URL(configuredOrigin).origin))return reply({error:'Origin not allowed.'},403);
 if(req.method==='OPTIONS')return new Response('ok',{headers:cors});
 if(req.method!=='POST')return reply({error:'Method not allowed'},405);
 try{
  const auth=req.headers.get('Authorization');if(!auth?.startsWith('Bearer '))return reply({error:'Sign in required.'},401);
  const url=Deno.env.get('SUPABASE_URL')!,anon=Deno.env.get('SUPABASE_ANON_KEY')!,service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,secret=Deno.env.get('FLW_SECRET_KEY'),base=Deno.env.get('APP_BASE_URL');
  const mode=Deno.env.get('FLW_MODE')??'test';if(!secret||!base)return reply({error:'Sponsorship payments are not configured.'},503);if(!['test','live'].includes(mode))return reply({error:'Invalid payment environment.'},500);if(mode==='live'&&Deno.env.get('ALLOW_LIVE_CHECKOUT')!=='true')return reply({error:'Live payments are not enabled.'},403);
  const token=auth.slice(7);const authClient=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
  const {data:userData,error:userError}=await authClient.auth.getUser(token);if(userError||!userData.user)return reply({error:'Session is invalid.'},401);
  const {campaign_id}=await req.json();if(typeof campaign_id!=='string')return reply({error:'Campaign ID is required.'},400);
  const admin=createClient(url,service,{auth:{persistSession:false}});
  const {data:campaign,error:campaignError}=await admin.from('tl_sponsored_campaigns').select('*').eq('id',campaign_id).eq('owner_id',userData.user.id).eq('status','pending_payment').maybeSingle();
  if(campaignError||!campaign)return reply({error:'Campaign was not found or is not payable.'},404);
  if(campaign.price_kobo<=0)return reply({error:'Sponsorship price has not been configured.'},409);
  if(campaign.campaign_type==='goods'){
    const {data:p}=await admin.from('tl_products').select('id,seller_id,status').eq('id',campaign.product_id).maybeSingle();
    if(!p||p.seller_id!==userData.user.id||p.status!=='approved')return reply({error:'You can only sponsor your own approved product.'},403);
  }else{
    const {data:b}=await admin.from('tl_fashion_studio_profiles').select('id,owner_id,status').eq('id',campaign.studio_profile_id).maybeSingle();
    if(!b||b.owner_id!==userData.user.id||b.status!=='approved')return reply({error:'You can only sponsor your own approved Fashion Studio profile.'},403);
  }
  const txRef=`TLS-${crypto.randomUUID()}`;
  const amount=Number((Number(campaign.price_kobo)/100).toFixed(2));
  const {error:updateError}=await admin.from('tl_sponsored_campaigns').update({payment_ref:txRef}).eq('id',campaign.id);
  if(updateError)return reply({error:'Could not prepare this campaign payment.'},500);
  const {error:ledgerError}=await admin.from('tl_unified_payments').insert({user_id:userData.user.id,purpose:'sponsorship',campaign_id:campaign.id,provider:'flutterwave',provider_reference:txRef,currency:'NGN',gross_amount_kobo:Number(campaign.price_kobo),platform_fee_kobo:0,seller_allocation_kobo:0,payment_status:'pending',environment:mode,metadata:{campaign_type:campaign.campaign_type}});
  if(ledgerError){await admin.from('tl_sponsored_campaigns').update({payment_ref:null}).eq('id',campaign.id);return reply({error:'Could not create the payment record.'},500);}
  const providerResponse=await fetch('https://api.flutterwave.com/v3/payments',{method:'POST',headers:{Authorization:`Bearer ${secret}`,'Content-Type':'application/json'},body:JSON.stringify({tx_ref:txRef,amount,currency:'NGN',redirect_url:`${base.replace(/\/$/,'')}/?payment=1`,payment_options:'card',customer:{email:userData.user.email},customizations:{title:'Thrift Link Sponsored Promotion',description:`${campaign.campaign_type==='goods'?'Sponsored goods':'Sponsored business'} campaign`},meta:{campaign_id:campaign.id,owner_id:userData.user.id,purpose:'sponsorship'}})});
  const provider=await providerResponse.json();if(!providerResponse.ok||provider.status!=='success'||!provider.data?.link){await admin.from('tl_sponsored_campaigns').update({payment_ref:null}).eq('id',campaign.id);await admin.from('tl_unified_payments').update({payment_status:'failed'}).eq('provider','flutterwave').eq('provider_reference',txRef);return reply({error:'Flutterwave could not start sponsored checkout.'},502);}
  return reply({checkout_url:provider.data.link,tx_ref:txRef,campaign_id:campaign.id});
 }catch(error){console.error('sponsored checkout error:',error instanceof Error?error.message:'unknown');return reply({error:'Could not start sponsorship checkout.'},500);}
});
