/* Server credential is CI-only. Only the ordinary Firebase iOS client plist is packaged. */
const {GoogleAuth}=require('google-auth-library');
const fs=require('node:fs');
(async()=>{
 const credentials=JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT||'{}');
 if(!credentials.client_email)throw Error('Falta configuración Firebase de CI');
 const project='nosotros-1e43a',bundle='com.jancktony.nosotros.ios';
 if(credentials.project_id!==project)throw Error('Proyecto inesperado');
 const auth=new GoogleAuth({credentials,scopes:['https://www.googleapis.com/auth/cloud-platform']});
 const token=await auth.getAccessToken();
 async function api(path,body){const r=await fetch('https://firebase.googleapis.com/v1beta1/'+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});if(!r.ok)throw Error('Configuración iOS Firebase: HTTP '+r.status);return r.json()}
 const list=await api(`projects/${project}/iosApps`);let app=(list.apps||[]).find(a=>a.bundleId===bundle);
 if(!app){const op=await api(`projects/${project}/iosApps`,{bundleId:bundle,displayName:'Nosotros iPhone nativo'});let result=op;for(let i=0;!result.done&&i<60;i++){await new Promise(r=>setTimeout(r,1000));result=await api(op.name)}if(result.error||!result.done)throw Error('No se pudo registrar el cliente iOS');app=result.response}
 const config=await api(app.name+'/config');const bytes=Buffer.from(config.configFileContents,'base64');if(!bytes.length)throw Error('Configuración vacía');fs.writeFileSync('ios/GoogleService-Info.plist',bytes,{mode:0o600});console.log('Configuración del cliente iOS preparada. Sin credenciales de servidor en la app.');
})().catch(e=>{console.error(e.message);process.exit(1)});
