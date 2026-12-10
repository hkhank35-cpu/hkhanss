// GÖKTÜRKSS Yönetim Paneli — yerel sunucu (token gerektirmez).
// Paneli http://localhost:4747 adresinde açar ve panelin kullandığı GitHub API
// uçlarını bu bilgisayardaki git klonu üzerinden karşılar: okuma = git show,
// yayınlama = git commit + git push (Windows'taki kayıtlı GitHub girişiyle).
// Çalıştır: node panel/sunucu.js   (ya da panel/panel-ac.cmd)
'use strict';
const http = require('http');
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const PORT = +process.env.PANEL_PORT || 4747;
const REPO_DIR = path.resolve(process.env.PANEL_REPO || path.join(__dirname, '..'));
const REPO = 'hkhank35-cpu/hkhanss';
const BRANCH = 'main';
const ALLOWED = new Set(['remote.json', 'update.json']);

const git = (...args) => execFileSync('git', args, { cwd: REPO_DIR, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 64 << 20 });
const gitBuf = (...args) => execFileSync('git', args, { cwd: REPO_DIR, stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 64 << 20 });

let lastPull = 0;
function pull(force) {
  if (!force && Date.now() - lastPull < 15000) return;
  try { git('pull', '--ff-only', '-q', 'origin', BRANCH); lastPull = Date.now(); }
  catch (e) { console.warn('git pull başarısız:', (e.stderr || e.message).toString().trim()); }
}

function send(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(obj));
}
const fail = (res, code, message) => send(res, code, { message });

async function publicApi(p) {
  const r = await fetch('https://api.github.com' + p, { headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'gokturkss-panel' } });
  return { status: r.status, body: await r.json().catch(() => ({})) };
}

async function api(req, res, p, q, body) {
  const base = `/repos/${REPO}`;
  if (p === base && req.method === 'GET') return send(res, 200, { full_name: REPO, local: true });

  const m = p.match(/^\/repos\/[^/]+\/[^/]+\/contents\/(.+)$/);
  if (m) {
    const file = decodeURIComponent(m[1]);
    if (!ALLOWED.has(file)) return fail(res, 403, 'Bu dosyaya erişim yok');
    if (req.method === 'GET') {
      const ref = q.get('ref') || BRANCH;
      if (!/^[\w.-]+$/.test(ref)) return fail(res, 400, 'Geçersiz ref');
      pull();
      const rev = ref === BRANCH ? 'HEAD' : ref;
      let sha, content;
      try { sha = git('rev-parse', `${rev}:${file}`).trim(); content = gitBuf('show', `${rev}:${file}`); }
      catch { return fail(res, 404, 'Not Found'); }
      return send(res, 200, { name: file, path: file, sha, content: content.toString('base64') });
    }
    if (req.method === 'PUT') {
      if (file !== 'remote.json') return fail(res, 403, 'Yalnızca remote.json yazılabilir');
      let b; try { b = JSON.parse(body); } catch { return fail(res, 400, 'Geçersiz istek'); }
      const text = Buffer.from(b.content || '', 'base64').toString('utf8');
      try { JSON.parse(text); } catch { return fail(res, 422, 'remote.json geçerli JSON değil'); }
      pull(true);
      let cur = null; try { cur = git('rev-parse', `HEAD:${file}`).trim(); } catch {}
      if (cur && b.sha !== cur) return fail(res, 409, 'sha uyuşmuyor: dosya başka yerden değiştirilmiş');
      if (git('status', '--porcelain', '--', file).trim()) return fail(res, 409, 'remote.json yerel klonda kaydedilmemiş değişiklik içeriyor');
      fs.writeFileSync(path.join(REPO_DIR, file), text);
      const msg = String(b.message || 'Panel: remote.json güncellendi').slice(0, 200);
      try {
        git('add', '--', file);
        git('commit', '-q', '-m', msg, '--', file);
      } catch (e) { return fail(res, 500, 'Commit yapılamadı: ' + (e.stderr || e.message).toString().trim()); }
      try { git('push', '-q', 'origin', BRANCH); }
      catch (e) {
        git('reset', '-q', '--hard', 'HEAD~1');
        return fail(res, 502, 'GitHub\'a gönderilemedi: ' + (e.stderr || e.message).toString().trim());
      }
      lastPull = Date.now();
      return send(res, 200, { content: { sha: git('rev-parse', `HEAD:${file}`).trim() }, commit: { sha: git('rev-parse', 'HEAD').trim() } });
    }
  }

  if (p === `${base}/commits` && req.method === 'GET') {
    pull();
    const n = Math.min(+q.get('per_page') || 15, 50), file = q.get('path');
    if (file && !ALLOWED.has(file)) return fail(res, 403, 'Bu dosyaya erişim yok');
    const out = git('log', `-${n}`, '--format=%H%x1f%an%x1f%aI%x1f%s%x1e', ...(file ? ['--', file] : []));
    return send(res, 200, out.split('\x1e').map(s => s.trim()).filter(Boolean).map(s => {
      const [sha, name, date, message] = s.split('\x1f');
      return { sha, commit: { message, author: { name, date } } };
    }));
  }

  if (/\/actions\/workflows\/[\w.-]+\/runs$/.test(p) && req.method === 'GET') {
    const r = await publicApi(p + '?' + q.toString());
    return send(res, r.status, r.body);
  }
  if (/\/dispatches$/.test(p)) return fail(res, 403, 'EPG derlemesini başlatmak için GitHub\'daki Actions sekmesini kullanın (yerel modda token yok)');
  return fail(res, 404, 'Not Found');
}

http.createServer((req, res) => {
  const u = new URL(req.url, 'http://localhost');
  if (u.pathname.startsWith('/gh/')) {
    let body = '';
    req.on('data', c => { body += c; if (body.length > 4 << 20) req.destroy(); });
    req.on('end', () => api(req, res, u.pathname.slice(3), u.searchParams, body).catch(e => fail(res, 500, e.message)));
    return;
  }
  if (u.pathname === '/' || u.pathname === '/index.html') {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' });
    return res.end(fs.readFileSync(path.join(__dirname, 'index.html')));
  }
  res.writeHead(404); res.end();
}).listen(PORT, '127.0.0.1', () => {
  console.log(`GÖKTÜRKSS Yönetim Paneli: http://localhost:${PORT}`);
  console.log(`Depo klasörü: ${REPO_DIR}`);
  console.log('Kapatmak için bu pencereyi kapatın.');
});
