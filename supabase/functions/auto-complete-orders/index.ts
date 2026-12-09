import { createClient } from 'npm:@supabase/supabase-js@2';
Deno.serve(async(req)=>{
  if(req.method!=='POST')return new Response('Method not allowed',{status:405});
  const secret=Deno.env.get('CRON_SECRET');
  if(!secret||req.headers.get('x-cron-secret')!==secret)return new Response('Unauthorized',{status:401});
  const client=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false}});
  const {data,error}=await client.rpc('tl_auto_complete_orders');
  if(error){console.error('auto complete failed:',error.message);return new Response('Failed',{status:500});}
  return Response.json({completed:Number(data||0)});
});
