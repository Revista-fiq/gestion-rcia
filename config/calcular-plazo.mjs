// Fechas civiles de Mérida, sin depender de la zona horaria del navegador.
// El calendario académico se usa para simulación hasta ratificación editorial.
export function calcularPlazo(inicio, duracion, unidad, calendario) {
 const fecha = new Date(inicio+'T00:00:00Z');
 if (!/^\d{4}-\d{2}-\d{2}$/.test(inicio)||!Number.isFinite(fecha.getTime())||fecha.toISOString().slice(0,10)!==inicio||!Number.isInteger(duracion)||duracion<0||duracion>365) throw new Error('Fecha o duración inválida');
 const iso=()=>fecha.toISOString().slice(0,10);
 const avanzar=()=>fecha.setUTCDate(fecha.getUTCDate()+1);
 if (unidad==='mismo_dia'||unidad==='inmediato') return inicio;
 if (unidad==='natural'||unidad==='semana_calendario') {
  fecha.setUTCDate(fecha.getUTCDate()+duracion*(unidad==='semana_calendario'?7:1));return iso();
 }
 if (unidad!=='habil') throw new Error('Unidad desconocida');
 while(duracion>0){
  avanzar();const d=iso();
  if(d<calendario.coberturaDesde||d>calendario.coberturaHasta)return null;
  if(fecha.getUTCDay()===0||fecha.getUTCDay()===6||calendario.vacaciones.some(v=>v.desde<=d&&d<=v.hasta))continue;
  duracion--;
 }
 return iso();
}
