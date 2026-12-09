-- Instalar tras schema_plazos_vigentes.sql, antes de activar la política.
begin;
do $$ declare regla text; begin
 select pg_get_expr(conbin,conrelid) into regla from pg_constraint
 where conrelid='public.rcia_mail_queue'::regclass and conname='rcia_mail_queue_event_type_check';
 if regla is null then raise exception 'No se encontró la restricción de eventos de correo'; end if;
 if position('editorial_deadline' in regla)=0 then
 alter table public.rcia_mail_queue drop constraint rcia_mail_queue_event_type_check;
 execute format('alter table public.rcia_mail_queue add constraint rcia_mail_queue_event_type_check check ((%s) or event_type=%L)',regla,'editorial_deadline');
 end if;
 if to_regprocedure('public.rcia_email_context_antes_plazos_vigentes(uuid)') is null then
 alter function public.rcia_email_context(uuid) rename to rcia_email_context_antes_plazos_vigentes;
 end if;
end $$;
-- Devuelve destinatario únicamente si el plazo sigue abierto y corresponde a su rol.
create or replace function public.rcia_destino_plazo(vid uuid) returns table(pid uuid,rol text)
language sql stable security definer set search_path='' as $$
 select p.id,p.role::text from public.rcia_vencimientos v
 join public.manuscripts m on m.id=v.manuscript_id
 left join public.review_assignments a on a.id=v.assignment_id and a.manuscript_id=m.id
 join public.profiles p on p.id=case when v.assignment_id is null then m.autor_correspondencia_id else a.reviewer_id end
 join public.rcia_reglas_plazos r on r.etapa=v.etapa
 where v.id=vid and v.cerrado_en is null and v.vence is not null and p.activo
 and not exists(select 1 from public.manuscript_exclusions x where x.manuscript_id=m.id and x.user_id=p.id)
 and m.estado not in ('publicado','rechazado','desistido')
 and ((v.assignment_id is null and p.role='autor' and r.publico
 and (v.etapa not in ('correccion_menor','correccion_mayor','requerimiento_final') or m.estado='en_correccion')
 and (v.etapa not in ('revision_documental','primera_decision_estimacion','segunda_ronda_meta') or m.estado<>'aceptado'))
 or (p.role='revisor' and m.estado<>'aceptado' and ((v.etapa='invitacion' and a.estado='pendiente') or (v.etapa in ('dictamen','dictamen_adicional') and a.estado='aceptada'))))
$$;
-- El envío efectivo de la primera invitación inicia su plazo; un reenvío no lo reinicia.
create or replace function public.rcia_plazo_invitacion_enviada() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.event_type='review_assignment' and new.status::text='accepted' and old.status::text is distinct from new.status::text
 and exists(select 1 from public.review_assignments a where a.id=new.assignment_id and a.manuscript_id=new.manuscript_id and a.estado='pendiente') then
 perform public.rcia_abrir_plazo(new.manuscript_id,'invitacion',new.assignment_id::text,new.assignment_id,(now() at time zone 'America/Merida')::date,null);
 end if; return new;
end $$;
drop trigger if exists rcia_plazo_invitacion_enviada on public.rcia_mail_queue;
create trigger rcia_plazo_invitacion_enviada after update of status on public.rcia_mail_queue for each row execute function public.rcia_plazo_invitacion_enviada();
revoke all on function public.rcia_plazo_invitacion_enviada() from public,anon,authenticated;
create or replace function public.rcia_programar_avisos_plazos() returns integer
language plpgsql security definer set search_path='' as $$
declare v record; hoy date:=(now() at time zone 'America/Merida')::date; recordatorio date; n integer:=0; tipo text; clave text;
begin
 if not pg_try_advisory_xact_lock(41920261209) then return 0; end if;
 if not exists(select 1 from public.rcia_politica_plazos where activada_en is not null) or not exists(select 1 from public.rcia_mail_settings where enabled) then return 0; end if;
 for v in select x.*,d.pid,d.rol from public.rcia_vencimientos x cross join lateral public.rcia_destino_plazo(x.id) d
 where x.etapa<>'revision_documental' and x.inicio<=hoy loop
 -- Día 3 de invitación y día 14 de dictamen; corrección 7 días naturales antes.
 recordatorio:=case when v.etapa='invitacion' then public.rcia_fecha_plazo(v.inicio,3,'habil')
 when v.etapa='dictamen' then public.rcia_fecha_plazo(v.inicio,14,'habil')
 when v.etapa in ('correccion_menor','correccion_mayor') then v.vence-7 else null end;
 -- La clave no cambia con reintentos. La prórroga genera una comunicación distinta.
 tipo:=case when hoy>=v.vence and v.etapa in ('dictamen','correccion_menor','correccion_mayor','invitacion','requerimiento_final') then 'vencimiento'
 when recordatorio is not null and hoy>=recordatorio and hoy<v.vence and not exists(select 1 from public.rcia_mail_queue q where q.event_key='plazo:'||v.id||':recordatorio:'||v.vence) then 'recordatorio'
 when hoy<v.vence then 'fecha' else null end;
 if tipo is null then continue; end if;
 clave:='plazo:'||v.id||':'||tipo||':'||v.vence;
 if not exists(select 1 from public.rcia_mail_queue q where q.event_key=clave and q.recipient_id=v.pid) then
 perform public.rcia_enqueue_mail(clave,'editorial_deadline',v.manuscript_id,v.assignment_id,v.pid,v.rol,v.id::text||':'||tipo||':'||v.vence); n:=n+1;
 end if;
 end loop; return n;
end $$;
create or replace function public.rcia_email_context(qid uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare q public.rcia_mail_queue; contexto jsonb; v record;
begin
 select * into q from public.rcia_mail_queue where id=qid;
 if not found then return null; end if;
 if q.event_type<>'editorial_deadline' then
 contexto:=public.rcia_email_context_antes_plazos_vigentes(qid);
 if contexto is null then return null; end if;
 if q.event_type='author_receipt' and q.recipient_role='autor' then
 select x.vence into v from public.rcia_vencimientos x where x.manuscript_id=q.manuscript_id and x.etapa='revision_documental';
 if found and v.vence is not null then contexto:=contexto||jsonb_build_object('fecha_revision_documental',v.vence); end if;
 end if; return contexto;
 end if;
 if q.status::text<>'processing' or not exists(select 1 from public.rcia_mail_settings where enabled) then return null; end if;
 return (select jsonb_build_object('email',p.email,'folio',m.folio,'titulo',m.titulo,'event_type','editorial_deadline',
 'etapa',r.etiqueta,'fecha_limite',x.vence,'tipo_aviso',split_part(q.event_state,':',2),'etapa_id',x.etapa)
 from public.rcia_vencimientos x join public.rcia_reglas_plazos r on r.etapa=x.etapa
 join public.manuscripts m on m.id=x.manuscript_id cross join lateral public.rcia_destino_plazo(x.id) d
 join public.profiles p on p.id=d.pid
 where x.id::text=split_part(q.event_state,':',1) and x.vence::text=split_part(q.event_state,':',3)
 and m.id=q.manuscript_id and x.assignment_id is not distinct from q.assignment_id and d.pid=q.recipient_id and d.rol=q.recipient_role);
end $$;
revoke all on function public.rcia_destino_plazo(uuid),public.rcia_programar_avisos_plazos(),public.rcia_email_context_antes_plazos_vigentes(uuid),public.rcia_email_context(uuid) from public,anon,authenticated;
grant execute on function public.rcia_programar_avisos_plazos(),public.rcia_email_context(uuid) to service_role;
notify pgrst,'reload schema'; commit;
