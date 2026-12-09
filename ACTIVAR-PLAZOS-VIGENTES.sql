-- Ejecutar SOLO después de la migración, despliegue del panel y worker, y prueba controlada.
-- La fecha de corte se registra una sola vez. No incorpora expedientes anteriores.
begin;
update public.rcia_politica_plazos set activada_en=clock_timestamp() where unica and activada_en is null;
select activada_en,(select count(*) from public.rcia_expedientes_plazos) as expedientes_incorporados from public.rcia_politica_plazos;
commit;
