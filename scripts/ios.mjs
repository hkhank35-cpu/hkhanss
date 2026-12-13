// iOS projesini kurar (macOS gerekir): node scripts/ios.mjs
import { execSync } from 'node:child_process';
import fs from 'node:fs'; import path from 'node:path';
const ROOT = path.resolve(import.meta.dirname, '..'), APP = path.join(ROOT, 'ios/App/App'), pkg = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8'));
const run = c => { console.log('› ' + c); execSync(c, { stdio: 'inherit', cwd: ROOT }); };
if (!fs.existsSync(APP)) run('npx cap add ios');
run('npx cap sync ios');
fs.copyFileSync(path.join(ROOT, 'native/icon-ios.png'), path.join(APP, 'Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png'));
for (const s of ['', '-1', '-2']) fs.copyFileSync(path.join(ROOT, 'native/acilis-ios.png'), path.join(APP, `Assets.xcassets/Splash.imageset/splash-2732x2732${s}.png`));
const P = path.join(APP, 'Info.plist'), pb = (k, t, v) => { try { execSync(`/usr/libexec/PlistBuddy -c "Delete :${k}" "${P}"`, { stdio: 'ignore' }); } catch { /* yoktu */ } execSync(`/usr/libexec/PlistBuddy -c "Add :${k} ${t} ${v}" "${P}"`); };
pb('CFBundleDevelopmentRegion', 'string', 'tr'); pb('UIStatusBarStyle', 'string', 'UIStatusBarStyleLightContent'); pb('ITSAppUsesNonExemptEncryption', 'bool', 'false');
pb('UISupportedInterfaceOrientations', 'array', ''); execSync(`/usr/libexec/PlistBuddy -c "Add :UISupportedInterfaceOrientations:0 string UIInterfaceOrientationPortrait" "${P}"`);
const J = path.join(ROOT, 'ios/App/App.xcodeproj/project.pbxproj'), [a, b, c] = pkg.version.split('.').map(Number);
fs.writeFileSync(J, fs.readFileSync(J, 'utf8').replace(/MARKETING_VERSION = [^;]+;/g, `MARKETING_VERSION = ${pkg.version};`).replace(/CURRENT_PROJECT_VERSION = [^;]+;/g, `CURRENT_PROJECT_VERSION = ${a * 10000 + b * 100 + c};`));
