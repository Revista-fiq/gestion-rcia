-- Infraestructura de calendario. No incluye valores ni calendario supuestos.
-- Activar solo después de incorporar la tabla de plazos aprobada y calendario oficial UADY.
begin;
create table if not exists public.rcia_calendario_uady (
 fecha date primary key, habil boolean not null, fuente text not null check(length(btrim(fuente))>0)
);
create table if not exists public.rcia_plazos_editoriales (
 etapa text not null check(etapa in ('recepcion','en_revision','en_correccion')),
 vigente_desde date not null,
 dias_habiles integer not null check(dias_habiles between 1 and 365),
 primary key(etapa,vigente_desde)
);
alter table public.rcia_calendario_uady enable row level security;
alter table public.rcia_plazos_editoriales enable row level security;
revoke all on public.rcia_calendario_uady,public.rcia_plazos_editoriales from public,anon,authenticated;
-- Se cuenta a partir del día siguiente. Una fecha ausente significa calendario
-- incompleto, no día hábil: en ese caso se devuelve NULL.
create or replace function public.rcia_sumar_habiles(inicio date,n integer)
returns date language plpgsql stable security definer set search_path='' as $$
declare d date:=inicio; restante integer:=n; labora boolean;
begin
 if inicio is null or n is null or n<1 or n>365 then return null; end if;
 while restante>0 loop
  d:=d+1;
  select habil into labora from public.rcia_calendario_uady where fecha=d;
  if not found then return null; end if;
  if labora then restante:=restante-1; end if;
 end loop;
 return d;
end $$;
revoke all on function public.rcia_sumar_habiles(date,integer) from public,anon,authenticated;
create or replace function public.rcia_calcular_plazo(mid uuid, etapa_solicitada text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare m public.manuscripts; inicio date; n integer; vence date;
begin
 select * into m from public.manuscripts where id=mid;
 if not found then return null; end if;
 if etapa_solicitada='recepcion' then inicio:=(m.fecha_recepcion at time zone 'America/Merida')::date;
 elsif etapa_solicitada in ('en_revision','en_correccion') then
  select (fecha at time zone 'America/Merida')::date into inicio from public.status_log
  where manuscript_id=mid and estado_nuevo::text=etapa_solicitada and estado_anterior is distinct from estado_nuevo
  order by fecha desc,id desc limit 1;
 else return null; end if;
 select dias_habiles into n from public.rcia_plazos_editoriales
 where etapa=etapa_solicitada and vigente_desde<=inicio order by vigente_desde desc limit 1;
 vence:=public.rcia_sumar_habiles(inicio,n);
 if vence is null then return null; end if;
 return jsonb_build_object('etapa',etapa_solicitada,'inicio',inicio,'dias_habiles',n,'vence',vence);
end $$;
revoke all on function public.rcia_calcular_plazo(uuid,text) from public,anon,authenticated;
create or replace function public.rcia_plazo_actual(mid uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare estado text;
begin
 if not public.rcia_acceso_correccion(mid,false) then raise exception 'No tienes acceso a este manuscrito.'; end if;
 select m.estado::text into estado from public.manuscripts m where id=mid;
 return public.rcia_calcular_plazo(mid,case when estado in ('recibido','acuse_enviado') then 'recepcion' else estado end);
end $$;
revoke all on function public.rcia_plazo_actual(uuid) from public,anon;
grant execute on function public.rcia_plazo_actual(uuid) to authenticated;
notify pgrst,'reload schema';
commit;
