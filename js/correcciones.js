// Entrega conjunta, privada y vinculada a una ronda de corrección.
const correccionesEnCurso = new Set();
async function renderCorrecciones(m) {
 const editorial = ['editor','editor_area'].includes(rolPanelActual);
 const {data,error} = await db.from('rcia_entregas_correccion').select('*').eq('manuscript_id',m.id).order('fecha',{ascending:false});
 if(error) return m.estado==='en_correccion' ? '<p class="aviso aviso-info">La entrega de correcciones aún no está habilitada. Contacta a la coordinación editorial.</p>' : '';
 const filas=(data||[]).map(e=>{
  const base=SUPABASE_URL+'/storage/v1/object/public/correcciones-autores/';
  return '<li>'+escaparHTML(formatoFecha(e.fecha))+' · <a href="'+escaparHTML(base+e.ruta_manuscrito)+'">Manuscrito corregido</a> · <a href="'+escaparHTML(base+e.ruta_respuesta)+'">Respuesta a revisores</a></li>';
 }).join('');
 let formulario='';
 if(m.estado==='en_correccion'){
  const {data:rondas,error:err}=await db.from('status_log').select('id,estado_anterior,fecha').eq('manuscript_id',m.id).eq('estado_nuevo','en_correccion').order('fecha',{ascending:false}).order('id',{ascending:false});
  const ronda=(rondas||[]).find(r=>r.estado_anterior!=='en_correccion');
  const entregada=ronda&&(data||[]).some(e=>e.ronda_id===ronda.id);
  if(err||!ronda) formulario='<p>No se pudo comprobar la ronda. Contacta a coordinación editorial.</p>';
  else if(entregada) formulario='<p class="aviso aviso-ok">Corrección recibida. Pendiente de revisión editorial; no es necesario volver a enviarla.</p>';
  else if(editorial) formulario='<p class="aviso aviso-info">Pendiente de recibir el manuscrito corregido y la respuesta a revisores.</p>';
  else formulario=`<p>Consulta los resultados de evaluación en esta ficha. Adjunta los dos documentos para completar tu entrega.</p>
   <label for="corregido-${m.id}">1. Manuscrito corregido (Word)</label><input type="file" id="corregido-${m.id}" accept=".doc,.docx">
   <label for="respuesta-${m.id}">2. Hoja de respuesta a revisores (Word o PDF)</label><input type="file" id="respuesta-${m.id}" accept=".doc,.docx,.pdf">
   <p>Responde punto por punto a las observaciones e indica dónde efectuaste cada cambio o justifica por qué no lo realizaste. Máximo 25 MB por archivo.</p>
   <button type="button" onclick="entregarCorrecciones('${m.id}','${ronda.id}',this)">Enviar ambos documentos</button><p id="entrega-estado-${m.id}" role="status"></p>`;
 } else if(!editorial && m.estado==='dictamen_emitido') formulario='<p>Cuando el editor solicite correcciones, aparecerá aquí el formulario para entregar el manuscrito y la respuesta a revisores.</p>';
 return filas||formulario ? '<section style="margin:18px 0;padding:16px;border:2px solid #496b8a;border-radius:8px;"><h3>Entrega de correcciones</h3>'+formulario+(filas?'<h4>Historial de entregas</h4><ul>'+filas+'</ul>':'')+'</section>':'';
}
async function entregarCorrecciones(mid,ronda,boton){
 if(correccionesEnCurso.has(mid))return;
 const a=document.getElementById('corregido-'+mid),b=document.getElementById('respuesta-'+mid),estado=document.getElementById('entrega-estado-'+mid);
 const m=a.files[0],r=b.files[0];
 if(!m||!r||!/[.](doc|docx)$/i.test(m.name)||!/[.](doc|docx|pdf)$/i.test(r.name)||[m,r].some(f=>!f.size||f.size>25*1024*1024)){estado.textContent='Selecciona ambos archivos válidos (máximo 25 MB cada uno).';return;}
 if(!confirm('¿Enviar el manuscrito corregido y la hoja de respuesta? Ambos quedarán registrados en el expediente.'))return;
 correccionesEnCurso.add(mid);boton.disabled=a.disabled=b.disabled=true;
 let registrada=false;
 try{
  const {data,error}=await db.auth.getUser();
  if(error||data.user?.id!==usuarioPanelActual)throw new Error('La cuenta activa cambió. Recarga el panel.');
  const solicitud=crypto.randomUUID(),base=mid+'/'+solicitud+'/';
  const manuscrito=base+'manuscrito.'+m.name.split('.').pop().toLowerCase(),respuesta=base+'respuesta.'+r.name.split('.').pop().toLowerCase();
  for(const [ruta,archivo] of [[manuscrito,m],[respuesta,r]]){
   const carga=await db.storage.from('correcciones-autores').upload(ruta,archivo,{upsert:false});
   if(carga.error)throw carga.error;
  }
  const resultado=await db.rpc('rcia_entregar_correccion',{mid,solicitud,ronda,manuscrito,respuesta});
  if(resultado.error||resultado.data!==solicitud)throw resultado.error||new Error('No se confirmó la entrega.');
  registrada=true;
  estado.textContent='Entrega registrada correctamente.';
  await cargarVistaAutor(usuarioPanelActual);
 }catch(e){estado.textContent=registrada?'Entrega registrada; recarga para ver el acuse.':'No se pudo confirmar la entrega: '+e.message+'. Recarga para comprobar si quedó registrada antes de repetir.';}
 finally{correccionesEnCurso.delete(mid);if(!registrada)boton.disabled=a.disabled=b.disabled=false;}
}
async function renderPlazoEditorial(m){
 if(!['recibido','acuse_enviado','en_revision','en_correccion'].includes(m.estado))return '';
 const {data,error}=await db.rpc('rcia_plazo_actual',{mid:m.id});
 if(error||!data)return '';
 const fecha=new Date(data.vence+'T12:00:00').toLocaleDateString('es-MX',{dateStyle:'long'});
 const etiqueta=data.etapa==='en_correccion'?'Fecha límite de entrega de correcciones':'Fecha prevista para concluir esta etapa';
 return '<p class="aviso aviso-info"><strong>'+etiqueta+': '+escaparHTML(fecha)+'</strong> · '+escaparHTML(data.dias_habiles)+' días hábiles UADY.</p>';
}
