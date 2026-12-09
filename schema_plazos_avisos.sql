-- Requiere la configuración aprobada de plazos y la última versión de los avisos.
-- No encola mensajes al instalar. Desplegar el worker actualizado después.
begin;
do $$ begin
 if to_regprocedure('public.rcia_email_context_pre_plazos(uuid)') is null then
  alter function public.rcia_email_context(uuid) rename to rcia_email_context_pre_plazos;
 end if;
end $$;
create or replace function public.rcia_email_context(qid uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare contexto jsonb; q public.rcia_mail_queue; etapa text; plazo jsonb;
begin
 contexto:=public.rcia_email_context_pre_plazos(qid);
 if contexto is null then return null; end if;
 select * into q from public.rcia_mail_queue where id=qid;
 if q.recipient_role='autor' then
  if q.event_type='author_receipt' then etapa:='recepcion';
  elsif q.event_type='decision' and q.event_state in ('en_revision','en_correccion') then etapa:=q.event_state; end if;
 end if;
 if etapa is not null then
  plazo:=public.rcia_calcular_plazo(q.manuscript_id,etapa);
  if plazo is not null then contexto:=contexto||jsonb_build_object('plazo_editorial',plazo); end if;
 end if;
 return contexto;
end $$;
revoke all on function public.rcia_email_context_pre_plazos(uuid),public.rcia_email_context(uuid) from public,anon,authenticated;
grant execute on function public.rcia_email_context(uuid) to service_role;
commit;
