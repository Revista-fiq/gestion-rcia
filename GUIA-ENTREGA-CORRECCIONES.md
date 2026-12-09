# Activar exclusivamente la entrega de correcciones
Independiente de la futura configuración de plazos UADY. No modifica registros de expedientes existentes ni envía correos al instalar.

1. En el proyecto Supabase de RCIA (qrdvsojttyuxnozyovbp), abrir SQL Editor y ejecutar completo `schema_entrega_correcciones.sql`. Requiere las fases 7 y 8 y el historial de versiones ya instalado.
2. Comprobar que se creó la tabla `rcia_entregas_correccion`, el bucket privado `correcciones-autores` y la función `rcia_entregar_correccion`. Confirmar permisos antes de desplegar.
3. Fusionar la rama de entrega de correcciones y verificar que el portal muestra el nuevo formulario. No fusionar todavía el PR de plazos.
4. Con un expediente de prueba en estado En corrección, ingresar como autor y seleccionar los dos documentos. Confirmar que ambos son obligatorios y que se registra una sola entrega. Comprobar como editor en jefe y editor de área asignado que ambos documentos se abren. Comprobar que un revisor no puede abrirlos.
5. El estado del manuscrito sigue en En corrección hasta la decisión editorial. Si procede otra revisión, preparar una nueva copia anonimizada. Una nueva transición a En corrección habilita otra ronda.

La entrega conserva el manuscrito anterior, registra una versión nueva y vincula la hoja de respuesta al mismo envío. No remite correos ni archivos a revisores. Los archivos de cargas incompletas quedan privados, sin registro de entrega.
