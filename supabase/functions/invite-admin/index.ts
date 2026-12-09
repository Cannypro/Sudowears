import { createClient } from 'npm:@supabase/supabase-js@2';
const configuredOrigin=Deno.env.get('APP_BASE_URL');
const cors={ 'Access-Control-Allow-Origin':configuredOrigin?(new URL(configuredOrigin).origin):'null','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin' };
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async(req)=>{
  const origin=req.headers.get('origin');if(origin&&(!configuredOrigin||origin!==new URL(configuredOrigin).origin))return json({error:'Origin not allowed.'},403);
  if(req.method==='OPTIONS')return new Response('ok',{headers:cors});
  if(req.method!=='POST')return json({error:'Method not allowed'},405);
  try{
    const authorization=req.headers.get('Authorization');
    if(!authorization?.startsWith('Bearer '))return json({error:'Sign in is required.'},401);
    const url=Deno.env.get('SUPABASE_URL');
    const anon=Deno.env.get('SUPABASE_ANON_KEY');
    const service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    const baseUrl=Deno.env.get('APP_BASE_URL');
    if(!url||!anon||!service||!baseUrl)return json({error:'Admin invitation service is not configured.'},503);
    const token=authorization.slice(7);
    const userClient=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
    const {data:userData,error:userError}=await userClient.auth.getUser(token);
    if(userError||!userData.user)return json({error:'Your session could not be verified.'},401);
    const admin=createClient(url,service,{auth:{persistSession:false}});
    const {data:role}=await admin.from('tl_user_roles').select('role').eq('user_id',userData.user.id).eq('role','super_admin').maybeSingle();
    if(!role)return json({error:'Only the super administrator can invite administrators.'},403);
    const body=await req.json();
    const email=String(body?.email||'').trim().toLowerCase();
    const selectedRole=String(body?.role||'');
    if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))return json({error:'Enter a valid email address.'},400);
    if(!['admin','finance_admin','moderator','support_admin'].includes(selectedRole))return json({error:'That administrator role cannot be invited.'},400);
    const {data:invitation,error:insertError}=await admin.from('tl_admin_invitations').insert({email,role:selectedRole,invited_by:userData.user.id,status:'pending'}).select('id').single();
    if(insertError)return json({error:insertError.code==='23505'?'There is already a pending invitation for this email.': 'Could not save the invitation.'},409);
    const {error:inviteError}=await admin.auth.admin.inviteUserByEmail(email,{redirectTo:`${baseUrl.replace(/\/$/,'')}/#/sign-in`});
    if(inviteError){await admin.from('tl_admin_invitations').update({status:'revoked'}).eq('id',invitation.id);return json({error:inviteError.message},409);}
    await admin.from('tl_admin_audit_logs').insert({actor_id:userData.user.id,action:'admin_invitation_created',target_type:'admin_invitation',target_id:invitation.id,reason:`Invited ${email} as ${selectedRole}`});
    return json({ok:true,message:'Invitation email sent. The invited person receives the role only after accepting with the invited email.'});
  }catch(error){console.error('invite-admin:',error instanceof Error?error.message:'unknown');return json({error:'Could not send administrator invitation.'},500);}
});
