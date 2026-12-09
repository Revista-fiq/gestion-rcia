# Correspondencia con el anexo de diciembre 2026
La matriz config/plazos-editoriales-2026.json recoge todos los plazos del anexo. El archivo no habilita automatizaciones. El calendario candidato es el académico oficial 2026-2027; el editor indicó la página institucional como fuente. Aplicar exclusivamente a las siguientes contribuciones, tomando como corte el momento de activación efectiva; conservar los expedientes existentes.

**No ejecutar los scripts preliminares schema_plazos_editoriales.sql y schema_plazos_avisos.sql del PR #3 hasta adecuarlos:** modelan genéricamente solo días hábiles, pero el anexo exige unidades mixtas y eventos precisos. La entrega conjunta ya se desplegó con PR #4.

Criterios de implementación: registrar hitos verificables (expediente completo, decisión de arbitraje, disponibilidad notificada, recepción de dictámenes requeridos, ratificación y comunicación de observaciones completas, tipo de corrección, archivos finales completos, galeras), almacenar vencimientos originales y prórrogas auditadas por ronda, y no recalcular expedientes previos automáticamente. Integrar recordatorios solo tras comprobar estado pendiente e idempotencia. Avisos de recepción, inicio de revisión y corrección deben diferenciar estimación global de plazo individual del revisor. Una alerta nunca cambia automáticamente el estado científico del expediente. Los plazos naturales conservan la unidad calendario aun cuando crucen vacaciones.

La implementación vigente y sus instrucciones están en GUIA-PLAZOS-VIGENTES.md.
