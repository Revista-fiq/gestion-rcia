-- RCIA: plazos aprobados, sin retroactividad. Instalar antes de publicar el panel.
-- La activación es explícita (ver GUIA-PLAZOS-VIGENTES.md). No encola al instalar.
begin;
create table if not exists public.rcia_politica_plazos (
 unica boolean primary key default true check(unica), activada_en timestamptz
);
insert into public.rcia_politica_plazos(unica) values(true) on conflict do nothing;
create table if not exists public.rcia_calendario_editorial (
 fecha date primary key, habil boolean not null, fuente text not null
);
insert into public.rcia_calendario_editorial
select d::date, extract(isodow from d) between 1 and 5 and not (
 d::date between '2026-12-21' and '2026-12-31' or d::date between '2027-03-22' and '2027-04-02'
 or d::date between '2027-07-16' and '2027-08-05'), 'https://uady.mx/assets/Calendario2026_2027.pdf'
from generate_series(date '2026-08-06',date '2027-08-05',interval '1 day') d
on conflict(fecha) do nothing;
create table if not exists public.rcia_reglas_plazos (
 etapa text primary key, etiqueta text not null, cantidad integer not null check(cantidad between 0 and 365),
 unidad text not null check(unidad in ('habil','natural','semana','mismo_dia')),
 publico boolean not null default false
);
insert into public.rcia_reglas_plazos values
('revision_documental','Revisión documental y asignación',5,'habil',true),
('pertinencia','Pertinencia y decisión de arbitraje',5,'habil',false),
('anonimizacion','Preparación de versión anonimizada',3,'habil',false),
('invitacion','Respuesta a invitación',5,'habil',false),
('dictamen','Dictamen',21,'habil',false),
('integracion_primera','Integración y ratificación',5,'habil',false),
('comunicacion','Comunicación al autor',0,'mismo_dia',false),
('primera_decision_meta','Meta interna de primera decisión',8,'semana',false),
('primera_decision_estimacion','Estimación de primera decisión (8–12 semanas)',12,'semana',true),
('correccion_menor','Correcciones menores',4,'semana',true),
('correccion_mayor','Correcciones mayores',6,'semana',true),
('requerimiento_final','Requerimiento final',10,'habil',true),
('segunda_ronda_meta','Meta orientativa de segunda ronda',4,'semana',true),
('verificacion_correccion','Verificación de corrección completa',5,'habil',false),
('dictamen_adicional','Dictamen adicional',10,'natural',false),
('integracion_adicional','Integración del dictamen adicional',3,'habil',false),
('produccion_meta','Meta de producción',10,'habil',true),
('maquetacion','Corrección de estilo y maquetación',5,'habil',false),
('galeras','Revisión de galeras',3,'habil',true),
('publicacion','Ajustes finales y publicación',2,'habil',false)
on conflict(etapa) do nothing;
create table if not exists public.rcia_expedientes_plazos (
 manuscript_id uuid primary key references public.manuscripts(id) on delete cascade,
 incorporado_en timestamptz not null default now()
);
create table if not exists public.rcia_vencimientos (
 id uuid primary key default gen_random_uuid(), manuscript_id uuid not null references public.rcia_expedientes_plazos(manuscript_id) on delete cascade,
 etapa text not null references public.rcia_reglas_plazos(etapa), clave text not null,
 assignment_id uuid references public.review_assignments(id), inicio date not null, vence date,
 cantidad integer not null, unidad text not null, registrado_por uuid, registrado_en timestamptz not null default now(),
 cerrado_en timestamptz, cerrado_por uuid, unique(manuscript_id,etapa,clave)
);
create table if not exists public.rcia_prorrogas_plazos (
 id uuid primary key default gen_random_uuid(), vencimiento_id uuid not null references public.rcia_vencimientos(id),
 anterior date not null, nueva date not null, motivo text not null, registrado_por uuid not null, registrado_en timestamptz not null default now()
);
do $$ declare t text; begin
foreach t in array array['rcia_politica_plazos','rcia_calendario_editorial','rcia_reglas_plazos','rcia_expedientes_plazos','rcia_vencimientos','rcia_prorrogas_plazos'] loop
execute format('alter table public.%I enable row level security',t);
execute format('revoke all on public.%I from public,anon,authenticated',t);
end loop; end $$;
create or replace function public.rcia_fecha_plazo(inicio date,n integer,unidad text) returns date
language plpgsql stable security definer set search_path='' as $$
declare d date:=inicio; habil boolean;
begin
 if inicio is null or n is null or n<0 or n>365 then return null; end if;
 if unidad='mismo_dia' then return inicio; elsif unidad='natural' then return inicio+n;
 elsif unidad='semana' then return inicio+7*n; elsif unidad<>'habil' or unidad is null then return null; end if;
 while n>0 loop d:=d+1;
 select c.habil into habil from public.rcia_calendario_editorial c where c.fecha=d;
 if not found then return null; end if; if habil then n:=n-1; end if;
 end loop; return d;
end $$;
create or replace function public.rcia_abrir_plazo(mid uuid,etapa_id text,clave_id text,aid uuid,inicio_fecha date,actor uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare r public.rcia_reglas_plazos; nuevo uuid;
begin
 if not exists(select 1 from public.rcia_expedientes_plazos where manuscript_id=mid) then return null; end if;
 select * into strict r from public.rcia_reglas_plazos where etapa=etapa_id;
 insert into public.rcia_vencimientos(manuscript_id,etapa,clave,assignment_id,inicio,vence,cantidad,unidad,registrado_por)
 values(mid,etapa_id,clave_id,aid,inicio_fecha,public.rcia_fecha_plazo(inicio_fecha,r.cantidad,r.unidad),r.cantidad,r.unidad,actor)
 on conflict(manuscript_id,etapa,clave) do nothing returning id into nuevo;
 return nuevo;
end $$;
create or replace function public.rcia_plazo_nuevo_manuscrito() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from public.rcia_politica_plazos where activada_en is not null and now()>=activada_en) then
 insert into public.rcia_expedientes_plazos(manuscript_id) values(new.id) on conflict do nothing;
 perform public.rcia_abrir_plazo(new.id,'revision_documental','inicial',null,(new.fecha_recepcion at time zone 'America/Merida')::date,null);
 end if; return new;
end $$;
drop trigger if exists rcia_plazo_nuevo on public.manuscripts;
create trigger rcia_plazo_nuevo after insert on public.manuscripts for each row execute function public.rcia_plazo_nuevo_manuscrito();
create or replace function public.rcia_plazo_asignacion() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.rcia_expedientes_plazos where manuscript_id=new.manuscript_id) then return new; end if;
 if tg_op='UPDATE' and new.estado is distinct from old.estado and new.estado<>'pendiente' then
 update public.rcia_vencimientos set cerrado_en=now() where assignment_id=new.id and etapa='invitacion' and cerrado_en is null;
 if new.estado='aceptada' and exists(select 1 from public.manuscripts where id=new.manuscript_id and archivo_anonimizado_url is not null) then
 perform public.rcia_abrir_plazo(new.manuscript_id,case when exists(select 1 from public.rcia_entregas_correccion where manuscript_id=new.manuscript_id) then 'dictamen_adicional' else 'dictamen' end,new.id::text,new.id,(now() at time zone 'America/Merida')::date,null);
 elsif new.estado in ('entregada','declinada','cerrada') then
 update public.rcia_vencimientos set cerrado_en=now() where assignment_id=new.id and cerrado_en is null;
 end if; end if; return new;
end $$;
drop trigger if exists rcia_plazo_asignacion on public.review_assignments;
create trigger rcia_plazo_asignacion after update of estado on public.review_assignments for each row execute function public.rcia_plazo_asignacion();
create or replace function public.rcia_plazo_entrega() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 update public.rcia_vencimientos set cerrado_en=new.fecha where manuscript_id=new.manuscript_id and etapa in ('correccion_menor','correccion_mayor','requerimiento_final') and cerrado_en is null;
 perform public.rcia_abrir_plazo(new.manuscript_id,'verificacion_correccion',new.ronda_id::text,null,(new.fecha at time zone 'America/Merida')::date,null);
 perform public.rcia_abrir_plazo(new.manuscript_id,'segunda_ronda_meta',new.ronda_id::text,null,(new.fecha at time zone 'America/Merida')::date,null);
 return new;
end $$;
drop trigger if exists rcia_plazo_entrega on public.rcia_entregas_correccion;
create trigger rcia_plazo_entrega after insert on public.rcia_entregas_correccion for each row execute function public.rcia_plazo_entrega();

create or replace function public.rcia_editor_plazos(mid uuid) returns boolean
language sql stable security definer set search_path='' as $$
select exists(select 1 from public.profiles p join public.manuscripts m on m.id=mid
where p.id=auth.uid() and p.activo and public.rcia_sin_conflicto(mid)
and (p.role='editor' or (p.role='editor_area' and m.editor_area_asignado_id=p.id and m.area_tematica=any(p.areas_asignadas))))
$$;
create or replace function public.rcia_leer_plazos(mid uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare editorial boolean:=public.rcia_editor_plazos(mid); autor boolean:=public.rcia_acceso_correccion(mid,true); items jsonb;
begin
 if not editorial and not autor and not exists(select 1 from public.review_assignments a join public.profiles p on p.id=a.reviewer_id where a.manuscript_id=mid and p.id=auth.uid() and p.activo and p.role='revisor' and public.rcia_sin_conflicto(mid)) then raise exception 'Sin acceso'; end if;
 if not exists(select 1 from public.rcia_expedientes_plazos where manuscript_id=mid) then return jsonb_build_object('aplica',false); end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id,'etapa',v.etapa,'etiqueta',r.etiqueta,'inicio',v.inicio,'vence',v.vence,'cantidad',v.cantidad,'unidad',v.unidad,'cerrado_en',v.cerrado_en,'assignment_id',case when autor and not editorial then null else v.assignment_id end) order by v.registrado_en),'[]'::jsonb) into items
 from public.rcia_vencimientos v join public.rcia_reglas_plazos r on r.etapa=v.etapa
 where v.manuscript_id=mid and (editorial or (autor and r.publico) or (not autor and exists(select 1 from public.review_assignments a where a.id=v.assignment_id and a.reviewer_id=auth.uid())));
 return jsonb_build_object('aplica',true,'editorial',editorial,'plazos',items);
end $$;
-- Registrar hitos cuya fecha real no puede inferirse de un cambio de estado.
create or replace function public.rcia_registrar_hito_plazo(mid uuid,etapa_id text,inicio_fecha date,aid uuid default null) returns uuid
language plpgsql security definer set search_path='' as $$
declare clave_hito text; nuevo uuid;
begin
 if not public.rcia_editor_plazos(mid) or not exists(select 1 from public.rcia_expedientes_plazos where manuscript_id=mid) then raise exception 'Sin acceso o expediente previo'; end if;
 if inicio_fecha is null or inicio_fecha>(now() at time zone 'America/Merida')::date or inicio_fecha<(select (fecha_recepcion at time zone 'America/Merida')::date from public.manuscripts where id=mid) then raise exception 'Fecha de hito inválida'; end if;
 perform 1 from public.manuscripts where id=mid for update;
 if etapa_id not in ('pertinencia','anonimizacion','invitacion','dictamen','integracion_primera','comunicacion','primera_decision_estimacion','correccion_menor','correccion_mayor','requerimiento_final','dictamen_adicional','integracion_adicional','produccion_meta','galeras','publicacion') then raise exception 'Hito no permitido'; end if;
 if etapa_id in ('invitacion','dictamen','dictamen_adicional') then
 if aid is null or not exists(select 1 from public.review_assignments where id=aid and manuscript_id=mid and ((etapa_id='invitacion' and estado='pendiente') or (etapa_id<>'invitacion' and estado='aceptada'))) then raise exception 'Asignación no vigente'; end if;
 clave_hito:=aid::text;
 if etapa_id in ('dictamen','dictamen_adicional') and exists(select 1 from public.rcia_vencimientos where assignment_id=aid and etapa in ('dictamen','dictamen_adicional')) then raise exception 'Ya existe un plazo de dictamen'; end if;
 else
 if aid is not null then raise exception 'Este plazo no corresponde a un revisor'; end if;
 clave_hito:='inicial';
 if etapa_id in ('correccion_menor','correccion_mayor','requerimiento_final') then
 select id::text into clave_hito from public.status_log where manuscript_id=mid and estado_nuevo='en_correccion' and estado_anterior is distinct from estado_nuevo order by fecha desc,id desc limit 1;
 if clave_hito is null or not exists(select 1 from public.manuscripts where id=mid and estado='en_correccion') or exists(select 1 from public.rcia_entregas_correccion where ronda_id::text=clave_hito) then raise exception 'No hay ronda abierta'; end if;
 if etapa_id in ('correccion_menor','correccion_mayor') and exists(select 1 from public.rcia_vencimientos where manuscript_id=mid and rcia_vencimientos.clave=clave_hito and etapa in ('correccion_menor','correccion_mayor')) then raise exception 'Ya existe un plazo de corrección para esta ronda'; end if;
 end if; end if;
 nuevo:=public.rcia_abrir_plazo(mid,etapa_id,clave_hito,aid,inicio_fecha,auth.uid());
 if nuevo is null then raise exception 'El hito ya está registrado'; end if;
 if etapa_id='primera_decision_estimacion' then perform public.rcia_abrir_plazo(mid,'primera_decision_meta','inicial',null,inicio_fecha,auth.uid()); end if;
 if etapa_id='comunicacion' then update public.rcia_vencimientos set cerrado_en=now()
 where manuscript_id=mid and etapa in ('integracion_primera','primera_decision_meta','primera_decision_estimacion') and cerrado_en is null; end if;
 if etapa_id='pertinencia' then update public.rcia_vencimientos set cerrado_en=now() where manuscript_id=mid and etapa='revision_documental' and cerrado_en is null; end if;
 if etapa_id='produccion_meta' then perform public.rcia_abrir_plazo(mid,'maquetacion','inicial',null,inicio_fecha,auth.uid()); end if;
 return nuevo;
end $$;
create or replace function public.rcia_cerrar_plazo(vid uuid) returns void
language plpgsql security definer set search_path='' as $$
declare v public.rcia_vencimientos;
begin
 select * into strict v from public.rcia_vencimientos where id=vid for update;
 if not public.rcia_editor_plazos(v.manuscript_id) then raise exception 'Sin acceso'; end if;
 update public.rcia_vencimientos set cerrado_en=now(),cerrado_por=auth.uid() where id=vid and cerrado_en is null;
end $$;
create or replace function public.rcia_prorrogar_plazo(vid uuid,n integer,motivo text) returns date
language plpgsql security definer set search_path='' as $$
declare v public.rcia_vencimientos; original date; nueva date;
begin
 select * into strict v from public.rcia_vencimientos where id=vid for update;
 if not public.rcia_editor_plazos(v.manuscript_id) or v.cerrado_en is not null or v.vence is null or coalesce(length(btrim(motivo)),0)<5 then raise exception 'Prórroga no válida'; end if;
 if exists(select 1 from public.rcia_prorrogas_plazos where vencimiento_id=vid) then raise exception 'Ya se registró una prórroga'; end if;
 if v.etapa='dictamen' and n between 1 and 7 then nueva:=public.rcia_fecha_plazo(v.vence,n,'habil');
 elsif v.etapa in ('correccion_menor','correccion_mayor') and n between 1 and 14 and exists(select 1 from public.profiles where id=auth.uid() and role='editor' and activo) then nueva:=v.vence+n;
 else raise exception 'Prórroga fuera del límite autorizado'; end if;
 if nueva is null then raise exception 'Calendario sin cobertura'; end if;
 insert into public.rcia_prorrogas_plazos(vencimiento_id,anterior,nueva,motivo,registrado_por) values(vid,v.vence,nueva,btrim(motivo),auth.uid());
 update public.rcia_vencimientos set vence=nueva where id=vid; return nueva;
end $$;
revoke all on function public.rcia_fecha_plazo(date,integer,text),public.rcia_abrir_plazo(uuid,text,text,uuid,date,uuid),public.rcia_plazo_nuevo_manuscrito(),public.rcia_plazo_asignacion(),public.rcia_plazo_entrega(),public.rcia_editor_plazos(uuid) from public,anon,authenticated;
revoke all on function public.rcia_leer_plazos(uuid),public.rcia_registrar_hito_plazo(uuid,text,date,uuid),public.rcia_cerrar_plazo(uuid),public.rcia_prorrogar_plazo(uuid,integer,text) from public,anon;
grant execute on function public.rcia_leer_plazos(uuid),public.rcia_registrar_hito_plazo(uuid,text,date,uuid),public.rcia_cerrar_plazo(uuid),public.rcia_prorrogar_plazo(uuid,integer,text) to authenticated;
notify pgrst,'reload schema';
commit;
