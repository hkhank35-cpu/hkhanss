// Tribüncep Android APK derleyici: node scripts/build.mjs
import { execSync } from 'node:child_process';
import fs from 'node:fs'; import path from 'node:path'; import os from 'node:os';
const ROOT = path.resolve(import.meta.dirname, '..'), AND = path.join(ROOT, 'android'), RES = path.join(AND, 'app/src/main/res'), pkg = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8'));
const run = (c, o = {}) => { console.log('› ' + c); execSync(c, { stdio: 'inherit', cwd: ROOT, ...o }); }, edit = (f, fn) => fs.writeFileSync(f, fn(fs.readFileSync(f, 'utf8')));
const [a, b, c] = pkg.version.split('.').map(Number), KOD = a * 10000 + b * 100 + c;
if (!fs.readFileSync(path.join(ROOT, 'www/js/app.js'), 'utf8').includes(`SURUM = '${pkg.version}', KOD = ${KOD}`)) throw new Error('app.js sürümü package.json ile aynı değil');

if (!fs.existsSync(AND)) run('npx cap add android');
run('npx cap sync android');
fs.cpSync(path.join(ROOT, 'native/java'), path.join(AND, 'app/src/main/java/com/tribuncep/app'), { recursive: true });
for (const f of fs.readdirSync(RES, { recursive: true }).map(String)) if (/splash\.png$|ic_launcher_background\.xml$|ic_launcher_foreground\.xml$/.test(f)) fs.rmSync(path.join(RES, f), { force: true });
fs.cpSync(path.join(ROOT, 'native/res'), RES, { recursive: true });

edit(path.join(AND, 'app/src/main/AndroidManifest.xml'), m => {
  const iz = ['VIBRATE', 'POST_NOTIFICATIONS', 'FOREGROUND_SERVICE', 'FOREGROUND_SERVICE_DATA_SYNC', 'RECEIVE_BOOT_COMPLETED', 'WAKE_LOCK', 'USE_EXACT_ALARM', 'REQUEST_IGNORE_BATTERY_OPTIMIZATIONS'].filter(x => !m.includes(`permission.${x}"`)).map(x => `    <uses-permission android:name="android.permission.${x}" />\n`);
  if (!m.includes('permission.SCHEDULE_EXACT_ALARM')) iz.push('    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32" />\n');
  m = m.replace('</manifest>', iz.join('') + '</manifest>');
  if (!m.includes('.TakipServis')) m = m.replace('</application>', `    <service android:name=".TakipServis" android:exported="false" android:foregroundServiceType="dataSync" />
        <receiver android:name=".Alici" android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            </intent-filter>
        </receiver>
    </application>`);
  if (!m.includes('screenOrientation')) m = m.replace('android:name=".MainActivity"', 'android:name=".MainActivity"\n            android:screenOrientation="portrait"');
  return m;
});
edit(path.join(RES, 'values/styles.xml'), x => x.replace(/@drawable\/splash/g, '@color/zemin'));

const ks = path.join(os.homedir(), '.android', 'debug.keystore');
edit(path.join(AND, 'app/build.gradle'), g => {
  g = g.replace(/versionCode \d+/, `versionCode ${KOD}`).replace(/versionName "[^"]*"/, `versionName "${pkg.version}"`);
  if (!g.includes('signingConfigs')) g = g.replace(/(\n\s*)buildTypes \{/, `$1signingConfigs {$1    release {$1        storeFile file(${JSON.stringify(ks.split(path.sep).join('/'))})$1        storePassword "android"$1        keyAlias "androiddebugkey"$1        keyPassword "android"$1    }$1}$1buildTypes {`).replace(/(release \{\s*\n\s*)minifyEnabled false/, '$1signingConfig signingConfigs.release\n            minifyEnabled false');
  return g;
});
const env = { ...process.env, ANDROID_HOME: process.env.ANDROID_HOME || path.join(os.homedir(), 'AppData/Local/Android/Sdk') };
fs.writeFileSync(path.join(AND, 'local.properties'), `sdk.dir=${env.ANDROID_HOME.split(path.sep).join('/')}\n`);
run(`"${path.join(AND, process.platform === 'win32' ? 'gradlew.bat' : 'gradlew')}" assembleRelease --no-daemon -q`, { cwd: AND, env });
const out = path.join(ROOT, '..', `Tribuncep-${pkg.version}.apk`); fs.copyFileSync(path.join(AND, 'app/build/outputs/apk/release/app-release.apk'), out);
console.log(`\n✓ APK: ${out} (${(fs.statSync(out).size / 1048576).toFixed(1)} MB)`);
