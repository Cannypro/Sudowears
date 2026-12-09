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
    const url=Deno.env.get('SUPABASE_URL');const anon=Deno.env.get('SUPABASE_ANON_KEY');const service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if(!url||!anon||!service)return json({error:'Invitation acceptance is not configured.'},503);
    const token=authorization.slice(7);
    const userClient=createClient(url,anon,{global:{headers:{Authorization:`Bearer ${token}`}},auth:{persistSession:false}});
    const {data:userData,error:userError}=await userClient.auth.getUser(token);
    const user=userData?.user;
    if(userError||!user?.email||!user.email_confirmed_at)return json({error:'A verified sign-in is required.'},401);
    const admin=createClient(url,service,{auth:{persistSession:false}});
    const now=new Date().toISOString();
    const {data:invitation,error}=await admin.from('tl_admin_invitations').select('*').eq('email',user.email.toLowerCase()).eq('status','pending').gt('expires_at',now).maybeSingle();
    if(error)return json({error:'Could not check administrator invitations.'},500);
    if(!invitation)return json({accepted:false,message:'No pending invitation was found for this verified email.'});
    const {error:roleError}=await admin.from('tl_user_roles').upsert({user_id:user.id,role:invitation.role,granted_by:invitation.invited_by},{onConflict:'user_id,role'});
    if(roleError)return json({error:'Could not grant the invited role.'},500);
    const {error:updateError}=await admin.from('tl_admin_invitations').update({status:'accepted',accepted_by:user.id,accepted_at:now}).eq('id',invitation.id).eq('status','pending');
    if(updateError)return json({error:'Role was granted but invitation history could not be updated. Contact the super administrator.'},500);
    await admin.from('tl_admin_audit_logs').insert({actor_id:invitation.invited_by,action:'admin_invitation_accepted',target_type:'user',target_id:user.id,reason:`Accepted ${invitation.role} invitation`});
    return json({accepted:true,role:invitation.role,message:'Administrator invitation accepted.'});
  }catch(error){console.error('accept-admin-invitation:',error instanceof Error?error.message:'unknown');return json({error:'Could not accept administrator invitation.'},500);}
});
