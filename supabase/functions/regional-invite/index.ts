import { createClient } from 'npm:@supabase/supabase-js@2';
Deno.serve(async (req: Request) => {
  const origin = Deno.env.get('REGIONAL_WEB_ORIGIN');
  const headers = {'Content-Type':'application/json','Cache-Control':'no-store','Vary':'Origin', ...(origin && req.headers.get('origin')===origin ? {'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS'} : {})};
  const reply = (status:number, data:object) => new Response(JSON.stringify(data),{status,headers});
  if (req.headers.get('origin') && req.headers.get('origin')!==origin) return reply(403,{error:'Origen no autorizado'});
  if(req.method==='OPTIONS') return new Response(null,{status:204,headers});
  if(req.method!=='POST') return reply(405,{error:'Método no permitido'});
  const jwt=req.headers.get('authorization');
  const url=Deno.env.get('SUPABASE_URL'), anon=Deno.env.get('SUPABASE_ANON_KEY'), secret=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if(!url||!anon||!secret||!origin||!jwt?.startsWith('Bearer ')) return reply(401,{error:'Configuración o sesión no válida'});
  const userClient=createClient(url,anon,{global:{headers:{Authorization:jwt}},auth:{persistSession:false,autoRefreshToken:false}});
  const verified=await userClient.auth.getUser(jwt.slice(7));
  if(verified.error||!verified.data.user) return reply(401,{error:'Sesión no válida'});
  let p:Record<string,unknown>;
  try { const body=await req.text(); if(body.length>4096)return reply(400,{error:'Datos inválidos'});p=JSON.parse(body); }catch{return reply(400,{error:'Datos inválidos'});}
  if(!p||typeof p.email!=='string'||typeof p.nombre!=='string'||!Number.isSafeInteger(p.centro_id)||Number(p.centro_id)<=0) return reply(400,{error:'Datos inválidos'});
  const email=p.email.trim().toLowerCase(), nombre=p.nombre.trim();
  const reserved=await userClient.rpc('regional_reservar_invitacion',{p_email:email,p_nombre:nombre,p_centro:p.centro_id});
  if(reserved.error||!reserved.data)return reply(403,{error:'Invitación no autorizada o duplicada'});
  const service=createClient(url,secret,{auth:{persistSession:false,autoRefreshToken:false}});
  // No password supplied; user sets it after accepting the Auth invitation.
  const invited=await service.auth.admin.inviteUserByEmail(email,{data:{nombre},redirectTo:origin});
  if(invited.error||!invited.data.user){await service.from('regional_invitaciones').update({estado:'Revision'}).eq('id',reserved.data).eq('estado','Reservada');return reply(409,{error:'Invitación requiere reconciliación'});}
  const finalized=await service.rpc('regional_finalizar_invitacion',{p_id:reserved.data,p_usuario:invited.data.user.id});
  if(finalized.error){
    // Never delete an Auth user based solely on email; record the partial failure.
    await service.from('regional_invitaciones').update({estado:'Revision',usuario_id:invited.data.user.id}).eq('id',reserved.data).eq('estado','Reservada');
    return reply(409,{error:'Invitación requiere reconciliación'});
  }
  return reply(200,{estado:'Pendiente'});
});
