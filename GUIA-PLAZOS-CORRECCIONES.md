# Ajuste de plazos y entrega de correcciones (rama de preparación)
 
## Instalación coordinada
No fusionar todavía con main. No se modifica producción ni se envían correos al ejecutar los scripts.
1. Ejecutar `schema_entrega_correcciones.sql` tras comprobar las fases 7/8 y los permisos de la instalación actual.
2. Ejecutar `schema_plazos_editoriales.sql`. Las tablas quedan vacías deliberadamente.
3. Registrar los días hábiles oficiales UADY (cada fecha, incluyendo inhábiles, con fuente) y las reglas aprobadas con fecha de vigencia. El cálculo empieza al día siguiente de la fecha de recepción o entrada a la etapa, a confirmar con el acuerdo. Si falta un día del calendario no se calcula una fecha estimada. No cargar números ficticios.
4. Confirmar si existe un plazo distinto para revisión menor/mayor y completar etapas y anclas de fecha según acuerdo. La infraestructura actual contempla recepción, revisión y corrección general.
5. Confirmar el evento de notificación al autor al entrar en revisión en los triggers de producción (la fase 9 no está versionada). Activar `schema_plazos_avisos.sql` tras verificar que la función vigente de correo conserva todos los eventos. Desplegar la función cia-mail-worker.
6. Verificar con cuentas de prueba antes de fusionar en main: recepción, revisión, corrección, ambos archivos, doble clic y reintentos, permisos, notificación, fechas y festivos.

## Entrega de corrección
Al pasar a En corrección, el autor ve dos campos: manuscrito Word y hoja de respuesta a revisores Word/PDF. Se registran juntos en una transacción, se conserva el historial y se limpia el anonimizado anterior. El editor recibe los documentos en su panel; el estado se conserva hasta una decisión editorial. Una nueva entrada en En corrección habilita otra ronda. El sistema no reenvía archivos originales ni respuestas identificables a revisores. Las rutas no registradas son privadas; si una carga falla, no se actualiza el expediente y se pueden depurar objetos huérfanos desde administración.
 
## Prueba local
`npm install` y `node tests/correcciones.mjs`. Prueba con PostgreSQL embebido (PGlite), no con datos reales.
