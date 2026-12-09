-- Entrega conjunta de correcciones. Requiere fases 7, 8 y resultados autor.
-- No realiza cambios retroactivos ni envía mensajes al instalar.
begin;
create table if not exists public.rcia_entregas_correccion (
 id uuid primary key,
 manuscript_id uuid not null references public.manuscripts(id) on delete cascade,
 ronda_id uuid not null unique references public.status_log(id),
 version_id uuid not null unique references public.manuscript_versions(id),
 ruta_manuscrito text not null unique,
 ruta_respuesta text not null unique,
 autor_id uuid not null references public.profiles(id),
 fecha timestamptz not null default now()
);
alter table public.rcia_entregas_correccion enable row level security;
revoke all on public.rcia_entregas_correccion from public,anon,authenticated;
grant select on public.rcia_entregas_correccion to authenticated;
create or replace function public.rcia_acceso_correccion(mid uuid, solo_autor boolean)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.manuscripts m join public.profiles p on p.id=auth.uid()
 where m.id=mid and p.activo and public.rcia_sin_conflicto(mid)
 and ((p.role='autor' and m.autor_correspondencia_id=p.id)
 or (not solo_autor and (p.role='editor' or (p.role='editor_area' and m.editor_area_asignado_id=p.id)))))
$$;
revoke all on function public.rcia_acceso_correccion(uuid,boolean) from public,anon;
grant execute on function public.rcia_acceso_correccion(uuid,boolean) to authenticated;
drop policy if exists entregas_select on public.rcia_entregas_correccion;
create policy entregas_select on public.rcia_entregas_correccion for select to authenticated
using(public.rcia_acceso_correccion(manuscript_id,false));

insert into storage.buckets(id,name,public) values('correcciones-autores','correcciones-autores',false)
on conflict(id) do update set public=false;
create or replace function public.rcia_correccion_carga(ruta text)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.manuscripts m
 where m.id::text=split_part(ruta,'/',1) and m.estado='en_correccion'
 and public.rcia_acceso_correccion(m.id,true)
 and ruta ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/(manuscrito[.](doc|docx)|respuesta[.](doc|docx|pdf))$'
 and not exists(select 1 from public.rcia_entregas_correccion e where e.ronda_id=(
 select l.id from public.status_log l where l.manuscript_id=m.id and l.estado_nuevo='en_correccion'
 and l.estado_anterior is distinct from l.estado_nuevo order by l.fecha desc,l.id desc limit 1)))
$$;
create or replace function public.rcia_correccion_lectura(ruta text)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.rcia_entregas_correccion e
 where ruta in(e.ruta_manuscrito,e.ruta_respuesta) and public.rcia_acceso_correccion(e.manuscript_id,false))
$$;
revoke all on function public.rcia_correccion_carga(text),public.rcia_correccion_lectura(text) from public,anon;
grant execute on function public.rcia_correccion_carga(text),public.rcia_correccion_lectura(text) to authenticated;
drop policy if exists correccion_insert on storage.objects;
create policy correccion_insert on storage.objects for insert to authenticated
with check(bucket_id='correcciones-autores' and public.rcia_correccion_carga(name));
drop policy if exists correccion_select on storage.objects;
create policy correccion_select on storage.objects for select to authenticated
using(bucket_id='correcciones-autores' and public.rcia_correccion_lectura(name));
drop policy if exists correccion_limite_select on storage.objects;
create policy correccion_limite_select on storage.objects as restrictive for select to authenticated
using(bucket_id<>'correcciones-autores' or public.rcia_correccion_lectura(name));
drop policy if exists correccion_limite_insert on storage.objects;
create policy correccion_limite_insert on storage.objects as restrictive for insert to authenticated
with check(bucket_id<>'correcciones-autores' or public.rcia_correccion_carga(name));
drop policy if exists correccion_limite_update on storage.objects;
create policy correccion_limite_update on storage.objects as restrictive for update to public
using(bucket_id<>'correcciones-autores') with check(bucket_id<>'correcciones-autores');
drop policy if exists correccion_limite_delete on storage.objects;
create policy correccion_limite_delete on storage.objects as restrictive for delete to public
using(bucket_id<>'correcciones-autores');

-- Incluye ambos documentos en los controles existentes de conflictos.
create or replace function public.rcia_documentos_vinculados(bucket text,ruta text)
returns table(mid uuid) language sql stable security definer set search_path='' as $$
 select m.id from public.manuscripts m where
 (bucket='manuscritos-anonimizados' and split_part(ruta,'/',1)=m.id::text)
 or ('https://qrdvsojttyuxnozyovbp.supabase.co/storage/v1/object/public/'||bucket||'/'||ruta)
 in(m.archivo_manuscrito_url,m.archivo_carta_url,m.archivo_conflictos_url,m.archivo_material_suplementario_url,m.archivo_anonimizado_url)
 union select v.manuscript_id from public.manuscript_versions v where v.archivo_url=
 ('https://qrdvsojttyuxnozyovbp.supabase.co/storage/v1/object/public/'||bucket||'/'||ruta)
 union select a.manuscript_id from public.reviews r join public.review_assignments a on a.id=r.assignment_id
 where r.archivo_anotado_url=('https://qrdvsojttyuxnozyovbp.supabase.co/storage/v1/object/public/'||bucket||'/'||ruta)
 union select d.manuscript_id from public.editorial_antecedents d where bucket='antecedentes-editoriales' and d.ruta=$2
 union select e.manuscript_id from public.rcia_entregas_correccion e where bucket='correcciones-autores' and $2 in(e.ruta_manuscrito,e.ruta_respuesta);
$$;

create or replace function public.rcia_entregar_correccion(mid uuid, solicitud uuid, ronda uuid, manuscrito text, respuesta text)
returns uuid language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare m public.manuscripts; e public.rcia_entregas_correccion; actual uuid; vid uuid; n integer; url text;
begin
 select * into strict m from public.manuscripts where id=mid for update;
 if not public.rcia_acceso_correccion(mid,true) then raise exception 'No tienes acceso a este manuscrito.'; end if;
 select * into e from public.rcia_entregas_correccion where id=solicitud;
 if found then
  if e.manuscript_id=mid and e.ronda_id=ronda and e.ruta_manuscrito=manuscrito and e.ruta_respuesta=respuesta then return e.id; end if;
  raise exception 'La solicitud ya fue utilizada.';
 end if;
 select id into actual from public.status_log where manuscript_id=mid and estado_nuevo='en_correccion'
 and estado_anterior is distinct from estado_nuevo order by fecha desc,id desc limit 1;
 if m.estado<>'en_correccion' or actual is null or actual is distinct from ronda then raise exception 'La ronda de correcciones no está abierta.'; end if;
 if exists(select 1 from public.rcia_entregas_correccion where ronda_id=actual) then raise exception 'Esta ronda ya tiene una entrega registrada.'; end if;
 if solicitud is null or manuscrito is null or respuesta is null
 or manuscrito not in(mid||'/'||solicitud||'/manuscrito.doc',mid||'/'||solicitud||'/manuscrito.docx')
 or respuesta not in(mid||'/'||solicitud||'/respuesta.doc',mid||'/'||solicitud||'/respuesta.docx',mid||'/'||solicitud||'/respuesta.pdf')
 or not exists(select 1 from storage.objects where bucket_id='correcciones-autores' and name=manuscrito)
 or not exists(select 1 from storage.objects where bucket_id='correcciones-autores' and name=respuesta)
 then raise exception 'Se requieren los dos archivos de la misma entrega.'; end if;
 select coalesce(max(numero_version),0)+1 into n from public.manuscript_versions where manuscript_id=mid;
 url:='https://qrdvsojttyuxnozyovbp.supabase.co/storage/v1/object/public/correcciones-autores/'||manuscrito;
 insert into public.manuscript_versions(manuscript_id,numero_version,archivo_url,subido_por,notas)
 values(mid,n,url,auth.uid(),'Corrección entregada con respuesta a revisores.') returning id into vid;
 insert into public.rcia_entregas_correccion(id,manuscript_id,ronda_id,version_id,ruta_manuscrito,ruta_respuesta,autor_id)
 values(solicitud,mid,ronda,vid,manuscrito,respuesta,auth.uid());
 update public.manuscripts set archivo_manuscrito_url=url,archivo_anonimizado_url=null where id=mid;
 insert into public.status_log(manuscript_id,estado_anterior,estado_nuevo,notas,changed_by)
 values(mid,'en_correccion','en_correccion','Versión '||n||' y respuesta a revisores recibidas. Pendiente de revisión editorial.',auth.uid());
 return solicitud;
end $$;
revoke all on function public.rcia_entregar_correccion(uuid,uuid,uuid,text,text) from public,anon;
grant execute on function public.rcia_entregar_correccion(uuid,uuid,uuid,text,text) to authenticated;
notify pgrst,'reload schema';
commit;
