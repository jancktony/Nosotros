const {initializeApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {spawnSync,execFileSync}=require('node:child_process');
(async()=>{
 for(const key of ['FIRESTORE_EMULATOR_HOST','FIREBASE_AUTH_EMULATOR_HOST'])if(!/^(127\.0\.0\.1|localhost):\d+$/.test(process.env[key]||''))throw Error('Solo se permiten emuladores locales');
 const app=initializeApp({projectId:'nosotros-1e43a'}),auth=getAuth(app),db=getFirestore(app),now=Date.now();
 const a=await auth.createUser({email:'jancktoni@gmail.com',password:'native-local-test-only',emailVerified:true}),b=await auth.createUser({email:'kelinherrera130323@gmail.com',password:'native-local-test-only',emailVerified:true});
 const pair=db.collection('pairs').doc('native-smoke');
 await pair.set({members:[a.uid,b.uid],admin:a.uid,code:'987321',createdAt:now,since:now-86400000,featureFlags:{walkie:'off',voiceNotes:'all',map3d:'all',profilePhoto:'all',sharedTrips:'all'}});
 await pair.collection('members').doc(a.uid).set({name:'Dueño de prueba',appVersion:'1.18.0',lat:10.98,lng:-74.8,updatedAt:now,locationAt:now,acc:8,battery:70});
 await pair.collection('members').doc(b.uid).set({name:'Pareja de prueba',appVersion:'1.18.0',lat:10.981,lng:-74.801,updatedAt:now,locationAt:now,acc:9,battery:65});
 await pair.collection('places').doc('fixture').set({owner:a.uid,name:'Dirección de prueba, Barranquilla',address:'Dirección de prueba',city:'Barranquilla',lat:10.98,lng:-74.8,radius:100});
 await pair.collection('events').doc('fixture').set({uid:b.uid,type:'arrive',placeName:'Dirección de prueba',at:now});
 const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j8i8AAAAASUVORK5CYII=','base64');
 await pair.collection('photos').doc('fixture').set({uid:b.uid,at:now,caption:'Recuerdo de prueba',thumb:png,lat:0,lng:0});
 await pair.collection('photos').doc('fixture').collection('full').doc('img').set({img:png});
 const devices=JSON.parse(execFileSync('xcrun',['simctl','list','devices','available','-j'],{encoding:'utf8'}));const iphones=Object.values(devices.devices).flat().filter(d=>d.isAvailable&&d.name.startsWith('iPhone'));const phone=iphones.find(d=>d.name==='iPhone 16')||iphones[0];if(!phone)throw Error('No hay simulador iPhone disponible');
 // El runner puede ser Intel o Apple Silicon; alinear el simulador evita que
 // Xcode reutilice módulos Firebase de una arquitectura distinta.
 const simulatorArch=process.arch==='arm64'?'arm64':'x86_64';
 const args=['-project','ios/Nosotros.xcodeproj','-scheme','NativeSmoke','-destination',`platform=iOS Simulator,id=${phone.udid}`,'-derivedDataPath','ios/build-simulator','-clonedSourcePackagesDirPath','ios/build/SourcePackages','-resultBundlePath','ios/build/native-smoke.xcresult',`ARCHS=${simulatorArch}`,'ONLY_ACTIVE_ARCH=YES','CODE_SIGNING_ALLOWED=NO','CODE_SIGNING_REQUIRED=NO','test'];
 const test=spawnSync('xcodebuild',args,{stdio:'inherit',env:process.env});if(test.status!==0)throw Error('Falló la prueba de interfaz nativa');
 const member=await pair.collection('members').doc(a.uid).get();if(member.get('name')!=='Nombre iOS de prueba')throw Error('El perfil no llegó a Firestore');if(member.get('appVersion')!=='1.18.0')throw Error('iOS alteró el campo de prueba de APK Android');
 console.log('UI nativa: acceso privado, colecciones Android, fotos, rol y escritura de perfil verificados en emuladores locales.');
})().then(()=>process.exit(0)).catch(e=>{console.error(e.message);process.exit(1)});
