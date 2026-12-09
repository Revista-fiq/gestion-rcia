# Instalación controlada de tiempos editoriales RCIA

Nueva rama basada en main tras el PR #4. No ejecutar los scripts preliminares del PR #3.
1. Ejecutar schema_plazos_vigentes.sql. Crea reglas, calendario y funciones sin incorporar expedientes ni enviar correos.
2. Ejecutar schema_plazos_notificaciones.sql. Amplía la cola de correos sin perder el contexto existente. No activa envío por sí mismo.
3. Publicar el panel y actualizar el worker cia-mail-worker existente con el código de esta rama; conservar sus secretos y programación. Verificar la versión del worker y los avisos existentes. No duplicar el cron.
4. En entorno de prueba ejecutar ACTIVAR-PLAZOS-VIGENTES.sql y verificar recepción de expediente nuevo, invitación, aceptación, correcciones menores/mayores y prórroga; viejo expediente no debe incorporarse. La cola debe incluir solo eventos nuevos válidos, sin duplicados; no hacer pruebas con destinatarios reales.
5. En producción ejecutar ACTIVAR-PLAZOS-VIGENTES.sql al terminar la prueba y después de publicar panel/worker. Desde ese instante, solo nuevos registros entran en la política. No ejecutar en producción antes de verificar.

## Eventos y limitaciones
- Automáticos: revisión documental desde recepción, plazo de respuesta desde aceptación del correo de invitación por el proveedor, evaluación desde aceptación con archivo disponible, cierre al entregar/declinar/cerrar asignación, verificación y meta de segunda ronda desde entrega conjunta.
- Hitos registrados por editor cuando no existe fecha verificable en el portal: expediente completo, decisión arbitraje, comunicación completa de correcciones y demás hitos del flujo; seleccionar el tipo menor/mayor. Si la copia anonimizada no estaba disponible al aceptar, registrar dictamen desde notificación efectiva de disponibilidad.
- El panel muestra alertas de vencimiento, sin cambiar el estado científico. Para estimaciones ampliadas por vacaciones/incidencias, informar al autor y dejar constancia; la estimación base de 8–12 semanas es orientativa. El módulo no automatiza la reasignación de un mismo revisor en segunda ronda (limitación preexistente). Las notificaciones para autores y revisores se calculan desde fechas registradas; los editores ven el seguimiento en el panel.
- La programación utiliza el worker existente y respeta destinatario, estado y vencimiento vigente. La invitación enviada genera aviso de fecha; al día 3, recordatorio; día 14 de dictamen y 7 días naturales previos a corrección. Un retraso del worker puede desplazar el envío.
- No hay calendario después del 5 de agosto de 2027: no se adivina una fecha hábil fuera de cobertura. Actualizar la tabla con el siguiente calendario oficial. Festivos aislados entre semana cuentan.
- El script inicial no modifica filas históricas. El módulo guarda las extensiones justificadas sin borrar la fecha original. No genera avisos para expedientes anteriores. No genera por sí mismo una decisión ni archivo administrativo.
- Pruebas: node tests/plazos-acuerdos.mjs; node tests/plazos-vigentes.mjs; node tests/correcciones.mjs. La cola de prueba es una réplica mínima del contrato observado, no la instalación de producción.
