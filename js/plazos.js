// Plazos aprobados: solo expedientes incorporados tras la activación.
const P_HITOS=[
 ['pertinencia','Expediente completo y asignación confirmada'],['primera_decision_estimacion','Expediente inicial completo'],['anonimizacion','Decisión de mandar a arbitraje'],['invitacion','Invitación enviada al revisor'],['dictamen','Aceptación y archivo disponible/notificado'],['integracion_primera','Dictámenes necesarios recibidos'],['comunicacion','Decisión ratificada'],['correccion_menor','Correcciones menores comunicadas con observaciones completas'],['correccion_mayor','Correcciones mayores comunicadas con observaciones completas'],['requerimiento_final','Requerimiento final comunicado'],['dictamen_adicional','Aceptación y archivos para segunda ronda disponibles'],['integracion_adicional','Dictamen adicional recibido'],['produccion_meta','Aceptación y archivos finales completos'],['galeras','Galeras comunicadas al autor'],['publicacion','Galeras aprobadas']
];
function fechaCivilPlazo(d){return d?new Date(d+'T12:00:00Z').toLocaleDateString('es-MX',{timeZone:'UTC',dateStyle:'long'}):'Calendario por actualizar';}
async function renderPlazos(m,asignados=[],aid=null){
 const {data,error}=await db.rpc('rcia_leer_plazos',{mid:m.id});
 if(error||!data?.aplica)return '';
 const hoy=new Intl.DateTimeFormat('sv-SE',{timeZone:'America/Merida',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
 const plazos=(data.plazos||[]).filter(v=>!aid||v.assignment_id===aid);
 const lista=plazos.map(v=>'<li><strong>'+escaparHTML(v.etiqueta)+'</strong> · '+escaparHTML(fechaCivilPlazo(v.vence))+' · '+(v.cerrado_en?'Concluido':v.vence&&v.vence<hoy?'Vencido':'Pendiente')+(data.editorial&&!v.cerrado_en?' <button class="secundario" onclick="cerrarPlazo(\''+v.id+'\')">Registrar conclusión</button>':'')+(data.editorial&&!v.cerrado_en&&['dictamen','correccion_menor','correccion_mayor'].includes(v.etapa)?' <button class="secundario" onclick="prorrogarPlazo(\''+v.id+'\',\''+v.etapa+'\')">Prórroga</button>':'')+'</li>').join('');
 const formulario=data.editorial?`<details><summary>Registrar un hito real del proceso</summary><p>Registra la fecha en que ocurrió el evento; no anticipes la comunicación al autor.</p><label>Hito</label><select id="hito-plazo-${m.id}">${P_HITOS.map(([id,l])=>'<option value="'+id+'">'+escaparHTML(l)+'</option>').join('')}</select><label>Fecha efectiva (Mérida)</label><input type="date" id="fecha-plazo-${m.id}" value="${hoy}"><label>Asignación (solo invitación o dictamen)</label><select id="asig-plazo-${m.id}"><option value="">No aplica</option>${asignados.map((a,i)=>'<option value="'+a.id+'">Revisor '+(i+1)+' · '+escaparHTML(a.estado)+'</option>').join('')}</select><button type="button" onclick="registrarPlazo('${m.id}',this)">Registrar hito y calcular plazo</button></details>`:'';
 return '<section style="margin:18px 0;padding:14px;border:1px solid #496b8a;border-radius:8px"><h3>Plazos editoriales</h3><p>Fechas calculadas según los acuerdos RCIA. El vencimiento no cambia automáticamente el estado.</p><ul>'+lista+'</ul>'+formulario+'</section>';
}
async function registrarPlazo(mid,b){
 if(!confirm('¿Confirmar que el hito ocurrió en la fecha indicada?'))return;
 b.disabled=true;try{
 const {error}=await db.rpc('rcia_registrar_hito_plazo',{mid,etapa_id:document.getElementById('hito-plazo-'+mid).value,inicio_fecha:document.getElementById('fecha-plazo-'+mid).value,aid:document.getElementById('asig-plazo-'+mid).value||null});
 if(error)throw error;await cargarVistaEditor();
 }catch(e){alert(e.message);}finally{b.disabled=false;}
}
async function cerrarPlazo(vid){if(!confirm('¿Confirmar que esta actividad terminó?'))return;const {error}=await db.rpc('rcia_cerrar_plazo',{vid});if(error)alert(error.message);else await cargarVistaEditor();}
async function prorrogarPlazo(vid,etapa){const n=Number(prompt(etapa==='dictamen'?'Días hábiles adicionales (1 a 7)':'Días naturales adicionales (1 a 14)'));if(!Number.isInteger(n)||n<1)return;const motivo=prompt('Motivo de la prórroga');if(!motivo)return;const {error}=await db.rpc('rcia_prorrogar_plazo',{vid,n,motivo});if(error)alert(error.message);else await cargarVistaEditor();}
