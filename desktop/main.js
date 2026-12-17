const { app, BrowserWindow, shell, Menu, dialog, screen, session, ipcMain, nativeTheme } = require('electron');
const path = require('path');
const fs = require('fs');
const https = require('https');
const crypto = require('crypto');
const net = require('net');
const { spawn } = require('child_process');

/* 手动下载统一走官网下载区：Windows 安装包与单文件网页版已切 Gitee 国内线路直发，
   macOS 两个包仍走 GitHub（页面自动择优公益加速线路）。
   GitHub 发布页仍从「项目主页」进入，用于查历史版本。 */
const RELEASES_URL = 'https://jidiandian.top/#download';
const APP_VERSION = '6.3.0';
let win = null;

/* ---------- 壳与网页分离 ----------
   壳只负责窗口；应用本体是一份 HTML，放在用户可写目录里。
   内容更新时只要替换这份 HTML，不必重新打包 dmg/exe。
   Electron 中 file:// 的 origin 与具体路径无关，所以从 asar 内迁到用户目录后，
   IndexedDB / localStorage 里的票根数据仍然连续。 */
/* 内容热更新清单走 Gitee：raw.giteeusercontent.com 是版本无关地址（跟 main 分支走），
   改仓库里的 release/latest.json 并推送，两端（GitHub/Gitee）同步后即全量生效。
   小文件（清单几百字节）走 raw 直连；12 MB 的应用本体过不了 Gitee raw 的
   「large file require login」限制，由清单里的 url 指向 Gitee Release 资产分发。 */
const PAGE_MANIFEST = 'https://raw.giteeusercontent.com/ajiepotato/TraceDot/raw/main/release/latest.json';
/* 内测页面清单：拿到内测权限的用户走这条；拉不到时自动回退正式清单 */
const PAGE_MANIFEST_BETA = 'https://raw.giteeusercontent.com/ajiepotato/TraceDot/raw/main/release/latest-beta.json';
const PAGE_MAX_BYTES = 128 * 1024 * 1024;
const PAGE_MIN_BYTES = 1024 * 1024;

function pageDir() {
  return path.join(app.getPath('userData'), 'page');
}
function pagePath() {
  return path.join(pageDir(), 'index.html');
}
function pageVerPath() {
  return path.join(pageDir(), 'version.txt');
}
function seedPath(name) {
  return path.join(__dirname, 'app', name);
}

function readFileTrim(p) {
  try {
    return String(fs.readFileSync(p, 'utf8')).trim();
  } catch (e) {
    return '';
  }
}

/* 内容摘要：分块流式读，不为算指纹把 12 MB 页面整个读进内存。
   读不到（文件不存在 / 无权限）返回空串，调用方据此决定是否跳过比对。 */
function fileSha256(p) {
  try {
    const fd = fs.openSync(p, 'r');
    try {
      const h = crypto.createHash('sha256');
      const buf = Buffer.allocUnsafe(1024 * 1024);
      let n = 0;
      while ((n = fs.readSync(fd, buf, 0, buf.length, null)) > 0) {
        h.update(buf.subarray(0, n));
      }
      return h.digest('hex');
    } finally {
      fs.closeSync(fd);
    }
  } catch (e) {
    return '';
  }
}

function readPageVersion() {
  return readFileTrim(pageVerPath());
}

function writePageVersion(v) {
  try {
    fs.writeFileSync(pageVerPath(), String(v));
  } catch (e) {
    console.warn('write page version failed:', e && e.message);
  }
}

/* ---------- 内测通道 ----------
   网页里登录并拿到内测权限后会调用 window.jddDesktop.setChannel('beta')，
   壳只落一个标记文件；页面清单据此在内测 / 正式之间切换。
   权限撤销时网页写回 'stable'，即回到正式页面。 */
const BETA_CHANNEL_VALUES = ['beta', 'stable'];

function betaChannelPath() {
  return path.join(app.getPath('userData'), 'beta-channel.txt');
}

function isBetaChannel() {
  return readFileTrim(betaChannelPath()) === 'beta';
}

function writeBetaChannel(ch) {
  const v = String(ch || '').trim();
  if (BETA_CHANNEL_VALUES.indexOf(v) < 0) {
    console.warn('ignore invalid beta channel:', ch);
    return;
  }
  try {
    fs.writeFileSync(betaChannelPath(), v);
  } catch (e) {
    console.warn('write beta channel failed:', e && e.message);
  }
}

/* 按通道取页面清单：内测通道先拉 BETA 清单，拉不到（404 / 网络故障）
   就回退正式清单 —— 回退不算失败，不能因此挡住内容更新。 */
function fetchPageManifest() {
  const beta = isBetaChannel();
  return fetchText(beta ? PAGE_MANIFEST_BETA : PAGE_MANIFEST)
    .then((body) => ({ body: body, beta: beta }))
    .catch((err) => {
      if (!beta) throw err;
      console.warn('beta manifest unavailable, fallback to stable:', err && err.message);
      return fetchText(PAGE_MANIFEST).then((body) => ({ body: body, beta: false }));
    });
}

/* 把版本号拆成「数字段 + 后缀」：5.4.0-Preview → { nums:'5.4.0', tag:'preview' } */
function splitVer(v) {
  const s = String(v || '').trim();
  const m = /^([0-9.]*)(.*)$/.exec(s);
  const nums = (m && m[1] ? m[1] : '').replace(/\.+$/, '');
  const tag = (m && m[2] ? m[2] : '').trim().replace(/^[-_.\s]+/, '').toLowerCase();
  return { nums: nums, tag: tag };
}

/* 逐段比较版本号，返回 1 / 0 / -1。
   数字段相同时，带后缀的版本（如 5.4.0-Preview）视为比同号正式版更新 ——
   内测内容就是「同号的 Preview」，不带这条规则永远检测不到内测更新。 */
function cmpVer(a, b) {
  const va = splitVer(a);
  const vb = splitVer(b);
  const pa = (va.nums || '0').split('.').map((n) => parseInt(n, 10) || 0);
  const pb = (vb.nums || '0').split('.').map((n) => parseInt(n, 10) || 0);
  const len = Math.max(pa.length, pb.length);
  for (let i = 0; i < len; i++) {
    const x = pa[i] || 0;
    const y = pb[i] || 0;
    if (x !== y) return x > y ? 1 : -1;
  }
  if (va.tag && !vb.tag) return 1;
  if (!va.tag && vb.tag) return -1;
  if (va.tag !== vb.tag) return va.tag > vb.tag ? 1 : -1;
  return 0;
}

/* 旧内容页迁移（V5.4.1 起）：10/29 那批 V5.4.0 页面没有 window.jddDesktop 通道桥，
   版本号又比壳自带种子高，导致内测通道永远打不开。首次启动检测一次，缺桥就用种子重铺。 */
function pageBridgeMarkPath() {
  return path.join(pageDir(), 'desktop-bridge.txt');
}

function pageHasDesktopBridge() {
  if (fs.existsSync(pageBridgeMarkPath())) return true;
  let text = '';
  try {
    text = fs.readFileSync(pagePath(), 'utf8');
  } catch (e) {
    return false;
  }
  if (text.indexOf('jddDesktop') < 0) return false;
  try {
    fs.writeFileSync(pageBridgeMarkPath(), 'ok');
  } catch (e) {
    /* 标记写失败不影响本轮判断 */
  }
  return true;
}

/* 用随包种子重铺本地页面：先写临时文件、校验摘要、再原子改名。
   任何一步失败都保留原有页面 —— 用户可能只是磁盘满或文件被占用，
   不能因为重铺失败就把现有页面删掉、落到「没有可用页面」。
   返回本地页面是否可用（可用则继续加载它）。 */
function reseedPage(seedHtml, seedVer, reason) {
  const dest = pagePath();
  const tmp = dest + '.seed';
  try {
    fs.copyFileSync(seedHtml, tmp);
    const seedDigest = fileSha256(seedHtml);
    if (!seedDigest) throw new Error('种子不可读');
    if (fileSha256(tmp) !== seedDigest) throw new Error('种子写入不完整');
    fs.renameSync(tmp, dest);
  } catch (e) {
    try {
      fs.unlinkSync(tmp);
    } catch (e2) {
      /* 临时文件可能根本没写出来 */
    }
    console.warn('page reseed failed (' + reason + '):', e && e.message);
    try {
      return fs.statSync(dest).size >= PAGE_MIN_BYTES;
    } catch (e3) {
      return false;
    }
  }
  writePageVersion(seedVer || app.getVersion());
  return true;
}

/* 首次启动、或随包种子与本地页面不是同一份内容时，把种子铺到用户目录。
   主判据是内容摘要，不是版本号：同号异内容（5.5.1 带本地激活码 / 已移除本地激活码）
   在版本号上完全一样，只比版本号会让旧页面永远换不掉。
   版本号只作为辅助：本地明显更新（热更新下来的页面）时才不回退。 */
function ensurePage() {
  fs.mkdirSync(pageDir(), { recursive: true });

  const seedHtml = seedPath('index.html');
  const seedVer = readFileTrim(seedPath('version.txt'));
  const localVer = readPageVersion();

  let localSize = 0;
  try {
    localSize = fs.statSync(pagePath()).size;
  } catch (e) {
    localSize = 0;
  }

  // 本地缺失/损坏：铺种子
  if (localSize < PAGE_MIN_BYTES) {
    return reseedPage(seedHtml, seedVer, '本地页面缺失');
  }

  /* 旧页没有桌面通道桥：版本号可能比种子高，但功能比种子旧，
     内测通道也打不开，这里强制用种子重铺一次（迁移标记只触发一次）。 */
  if (!pageHasDesktopBridge()) {
    return reseedPage(seedHtml, seedVer, '旧页面缺少桌面通道桥');
  }

  const seedDigest = fileSha256(seedHtml);
  if (!seedDigest) {
    /* 种子读不到就没法判断，保留本地页面，避免误删 */
    console.warn('seed digest unavailable, keep local page');
    return true;
  }

  const localDigest = fileSha256(pagePath());
  if (!localDigest) {
    return reseedPage(seedHtml, seedVer, '本地页面不可读');
  }

  // 内容一致：无需动本地页面
  if (localDigest === seedDigest) return true;

  /* 内容不同：本地版本号严格高于种子 → 这是热更新下来的更新内容，不能回退。
     同号或更低一律按旧页面处理（5.5.1 同号异内容就是这一支）。 */
  if (localVer && seedVer && cmpVer(localVer, seedVer) > 0) return true;

  return reseedPage(seedHtml, seedVer, '内容摘要与种子不一致');
}

/* ---------- 内置标贝语音服务 ----------
   随包带 sherpa-onnx 离线女声；启动时找一个空闲端口拉起 exe，
   再把地址通过 ?bakerBase= 注入页面，网页端「语音广播」即可直接离线播报。
   找不到内置服务时页面自动回退在线中继，不影响主流程。 */
let ttsProc = null;
let ttsPort = 0;

function findFreePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.unref();
    srv.on('error', reject);
    srv.listen(0, '127.0.0.1', () => {
      const port = srv.address().port;
      srv.close(() => resolve(port));
    });
  });
}

function ttsServicePath() {
  const exe = process.platform === 'win32' ? 'tts_baker_service.exe' : 'tts_baker_service';
  const packed = path.join(process.resourcesPath || '', 'service', exe);
  if (fs.existsSync(packed)) return { cmd: packed, cwd: path.dirname(packed) };
  const local = path.join(__dirname, 'resources', 'service', exe);
  if (fs.existsSync(local)) return { cmd: local, cwd: path.dirname(local) };
  return null;
}

async function startTtsService() {
  try {
    const svc = ttsServicePath();
    if (!svc) {
      console.warn('未找到内置语音服务，页面将使用在线中继');
      return;
    }
    ttsPort = await findFreePort();
    ttsProc = spawn(svc.cmd, ['--port', String(ttsPort)], {
      cwd: svc.cwd,
      windowsHide: true,
      stdio: ['ignore', 'pipe', 'pipe']
    });
    ttsProc.stdout.on('data', (d) => console.log('[tts] ' + String(d).trim()));
    ttsProc.stderr.on('data', (d) => console.log('[tts] ' + String(d).trim()));
    ttsProc.on('error', (e) => console.warn('语音服务启动失败:', e && e.message));
    ttsProc.on('exit', (code) => {
      console.log('语音服务退出 code=' + code);
      ttsProc = null;
    });
  } catch (e) {
    console.warn('语音服务初始化失败:', e && e.message);
  }
}

function loadApp() {
  let localReady = false;
  try {
    localReady = ensurePage();
  } catch (e) {
    console.warn('page seed failed, fallback to built-in:', e && e.message);
  }
  /* 本地页面不可用（重铺失败且原本就缺失）时直接加载包内种子，
     宁可少一次热更新能力，也不能让窗口停在加载失败页 */
  const file = localReady ? pagePath() : seedPath('index.html');
  const opts = ttsPort ? { query: { bakerBase: 'http://127.0.0.1:' + ttsPort } } : undefined;
  win.loadFile(file, opts);
}

/* 把重定向的 Location 补全成绝对地址。
   HTTP 允许 Location 是相对路径（'/x/y' 或 '../p'），而 https.get 只接受绝对 URL，
   直接传会抛 Invalid URL —— 用 URL 构造器以原请求地址为基准补全。 */
function resolveLocation(base, loc) {
  try {
    return new URL(String(loc), base).toString();
  } catch (e) {
    return String(loc);
  }
}

function fetchText(url, timeout) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, { headers: { 'User-Agent': 'TraceDot-Desktop' } }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume();
        /* Location 可能是相对路径（如只给「/release/latest.json」），
           直接拿去做 https.get 会抛 Invalid URL —— 用 URL 构造器按原地址补全 */
        resolve(fetchText(resolveLocation(url, res.headers.location), timeout));
        return;
      }
      if (res.statusCode !== 200) {
        res.resume();
        reject(new Error('HTTP ' + res.statusCode));
        return;
      }
      let body = '';
      res.setEncoding('utf8');
      res.on('data', (c) => {
        body += c;
        if (body.length > 65536) req.destroy(new Error('清单异常'));
      });
      res.on('end', () => resolve(body));
      res.on('error', reject);
    });
    req.on('error', reject);
    req.setTimeout(timeout || 15000, () => req.destroy(new Error('请求超时')));
  });
}

/* ---------- 下载进度窗（V5.1.5） ----------
   壳与网页分离后，内容更新只下载一个约 12 MB 的 HTML，原来从「点确定」到「重启生效」
   中间完全没有任何反馈，网络慢时用户会以为程序卡死。这里给一个无边框小窗：
   进度条 + 百分比 + 已下载 / 总大小，同时把进度同步到任务栏（Windows）/ Dock（macOS）。
   窗口用 data: URL 装一张静态 DOM，后续只改 #f 的 width 与 #s 的文本，不加载任何外部资源。 */
let progWin = null;
let progState = { pct: 0, text: '准备中', title: '正在下载…' };

const PROG_HTML = [
  '<!doctype html><html><head><meta charset="utf-8"><style>',
  'html,body{margin:0;height:100%;overflow:hidden}',
  'body{font-family:-apple-system,"Segoe UI","Microsoft YaHei",system-ui,sans-serif;',
  '  background:#fff;box-sizing:border-box;padding:20px 22px;color:#1f2937;',
  '  -webkit-app-region:drag;cursor:default;user-select:none}',
  '.t{font-size:13px;font-weight:600;letter-spacing:.01em}',
  '.s{margin-top:6px;font-size:11px;color:#8b95a1;font-variant-numeric:tabular-nums}',
  '.bar{margin-top:13px;height:6px;border-radius:3px;background:#eef1ef;overflow:hidden}',
  '.f{height:100%;width:0;border-radius:3px;background:linear-gradient(90deg,#2F9E62,#57C68C);',
  '  transition:width .18s ease-out}',
  '</style></head><body>',
  '<div class="t" id="t"></div><div class="s" id="s"></div>',
  '<div class="bar"><div class="f" id="f"></div></div>',
  '</body></html>'
].join('');

function fmtBytes(n) {
  n = Number(n) || 0;
  if (n >= 1048576) return (n / 1048576).toFixed(1) + ' MB';
  if (n >= 1024) return (n / 1024).toFixed(0) + ' KB';
  return n + ' B';
}

/* 把当前状态刷进进度窗。页面还没加载完时 executeJavaScript 会 reject，
   直接吞掉即可 —— did-finish-load 里会补一次全量刷新。 */
function progFlush() {
  if (!progWin || progWin.isDestroyed()) return;
  const js =
    '(function(){var t=document.getElementById("t"),s=document.getElementById("s"),f=document.getElementById("f");' +
    'if(t)t.textContent=' + JSON.stringify(progState.title) + ';' +
    'if(s)s.textContent=' + JSON.stringify(progState.text) + ';' +
    'if(f)f.style.width="' + Math.max(0, Math.min(100, progState.pct)).toFixed(1) + '%";' +
    'return 1})()';
  progWin.webContents.executeJavaScript(js).catch(() => {});
}

function progOpen(title) {
  progState = { pct: 0, text: '正在连接…', title: title || '正在下载…' };
  if (progWin && !progWin.isDestroyed()) {
    progFlush();
    return;
  }
  progWin = new BrowserWindow({
    width: 400,
    height: 132,
    parent: win && !win.isDestroyed() ? win : undefined,
    modal: false,
    frame: false,
    resizable: false,
    minimizable: false,
    maximizable: false,
    fullscreenable: false,
    skipTaskbar: true,
    alwaysOnTop: true,
    show: false,
    backgroundColor: '#ffffff',
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      spellcheck: false
    }
  });
  progWin.on('closed', () => {
    progWin = null;
  });
  progWin.webContents.on('did-finish-load', progFlush);
  progWin.once('ready-to-show', () => {
    if (progWin && !progWin.isDestroyed()) progWin.show();
  });
  progWin.loadURL('data:text/html;charset=utf-8,' + encodeURIComponent(PROG_HTML)).catch(() => {});
}

/* pct 未知（服务器不给 Content-Length）时传 -1，任务栏显示不确定态 */
function progSet(pct, text) {
  progState.pct = Number.isFinite(pct) && pct >= 0 ? pct : 0;
  if (text != null) progState.text = String(text);
  progFlush();
  if (win && !win.isDestroyed()) {
    try {
      win.setProgressBar(Number.isFinite(pct) && pct >= 0 ? Math.min(1, pct / 100) : 2);
    } catch (e) {
      /* 个别平台不支持任务栏进度，忽略 */
    }
  }
}

function progClose() {
  if (progWin && !progWin.isDestroyed()) progWin.destroy();
  progWin = null;
  if (win && !win.isDestroyed()) {
    try {
      win.setProgressBar(-1);
    } catch (e) {
      /* ignore */
    }
  }
}

function downloadTo(url, dest, timeout, redirects, onProgress) {
  if ((redirects || 0) > 5) return Promise.reject(new Error('重定向过多'));
  return new Promise((resolve, reject) => {
    const part = dest + '.part';
    const file = fs.createWriteStream(part);
    let size = 0;
    let settled = false;
    const fail = (err) => {
      if (settled) return;
      settled = true;
      file.close(() => fs.unlink(part, () => {}));
      reject(err);
    };

    const req = https.get(url, { headers: { 'User-Agent': 'TraceDot-Desktop' } }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        res.resume();
        settled = true;
        const next = resolveLocation(url, res.headers.location);
        /* 必须等旧流彻底关闭、半成品删干净，再跟随重定向去开新流。
           原来这里是 file.close(() => unlink) 之后就立刻递归 —— 旧流的 unlink 回调
           会把新流刚建好的同名 .part 删掉，最终 rename 报 ENOENT。
           （重定向要把 onProgress 一起带过去，否则跟随跳转后进度就断了。） */
        file.destroy();
        file.once('close', () => {
          fs.unlink(part, () => {
            downloadTo(next, dest, timeout, (redirects || 0) + 1, onProgress).then(resolve, reject);
          });
        });
        return;
      }
      if (res.statusCode !== 200) {
        res.resume();
        fail(new Error('HTTP ' + res.statusCode));
        return;
      }
      /* 总大小：优先 Content-Length；服务器不返回时传 0，进度窗会退化成
         「已下载 xx MB」的不确定态，仍然有反馈 */
      const total = parseInt(res.headers['content-length'], 10) || 0;
      res.on('data', (chunk) => {
        size += chunk.length;
        if (onProgress) {
          try {
            onProgress(size, total);
          } catch (e) {
            /* 进度回调出错不能影响下载本身 */
          }
        }
        if (size > PAGE_MAX_BYTES) {
          req.destroy();
          fail(new Error('内容文件超出大小上限'));
        }
      });
      res.on('error', fail);
      res.pipe(file);
      file.on('finish', () => {
        if (settled) return;
        settled = true;
        file.close(() => {
          if (size < PAGE_MIN_BYTES) {
            fs.unlink(part, () => {});
            reject(new Error('内容文件不完整'));
            return;
          }
          try {
            fs.renameSync(part, dest);
            resolve(dest);
          } catch (e) {
            fs.unlink(part, () => {});
            reject(e);
          }
        });
      });
      file.on('error', fail);
    });
    req.on('error', fail);
    req.setTimeout(timeout || 180000, () => req.destroy(new Error('下载超时')));
  });
}

let contentChecking = false;

/* 统一取更新清单：正式 / 内测通道的判定只在这里做。
   自动内容更新与用户点「检查更新」共用同一个来源，避免两套判定漂移。 */
function fetchManifest() {
  return fetchPageManifest().then((src) => {
    let manifest;
    try {
      manifest = JSON.parse(src.body);
    } catch (e) {
      throw new Error('更新清单格式错误');
    }
    const remote = String(manifest.version || '').trim();
    if (!remote) throw new Error('更新清单缺少版本号');
    return { manifest: manifest, beta: src.beta, remote: remote };
  });
}

/* 下载并落地新内容：自动更新与手动检查共用，只换 HTML，不动壳 */
function applyContentUpdate(info) {
  const manifest = info.manifest;
  const beta = info.beta;
  const remote = info.remote;
  /* 清单没给 url 时按「版本 tag + 文件名」拼 Gitee Release 资产地址 */
  const url = manifest.url || 'https://gitee.com/ajiepotato/TraceDot/releases/download/v' + remote + '/' + manifest.file;
  /* 内容文件稳定在 12 MB 上下；万一服务器没给 Content-Length，就用它当分母估进度，
     总比让进度条干等着强（估到 95% 封顶，真正的 100% 只在写入完成时给） */
  const EST_BYTES = 12 * 1024 * 1024;
  progOpen((beta ? '正在下载内测版内容' : '正在下载应用内容') + ' V' + remote);
  return downloadTo(url, pagePath() + '.next', 180000, 0, (got, total) => {
    const denom = total > 0 ? total : EST_BYTES;
    const pct = total > 0 ? (got / total) * 100 : Math.min(95, (got / denom) * 100);
    progSet(pct, fmtBytes(got) + (total > 0 ? ' / ' + fmtBytes(total) : '') + ' · ' + pct.toFixed(0) + '%');
  }).then(() => {
    progSet(100, '下载完成，正在写入…');
    progClose();
    try {
      fs.copyFileSync(pagePath(), pagePath() + '.prev');
    } catch (e) {
      /* 保留上一版失败不阻塞更新 */
    }
    fs.renameSync(pagePath() + '.next', pagePath());
    writePageVersion(remote);

    return dialog
      .showMessageBox(win, {
        type: 'info',
        title: beta ? '内测版应用已更新' : '应用已更新',
        message: `新版本 V${remote} 已就绪，重启后生效。${beta ? '（内测版）' : ''}`,
        detail: '本次只更新应用内容，客户端无需重新下载，重启即可。',
        buttons: ['立即重启', '稍后'],
        defaultId: 0
      })
      .then((r) => {
        if (r.response === 0) {
          app.relaunch();
          app.exit(0);
        }
      });
  });
}

/* 启动 / 回前台 / 定时的自动内容更新：有新版就直接下载，不打断用户 */
function checkContent(interactive) {
  if (contentChecking) return;
  contentChecking = true;

  fetchManifest()
    .then((info) => {
      const beta = info.beta;
      const remote = info.remote;
      if (cmpVer(remote, readPageVersion()) <= 0) {
        if (interactive) {
          dialog.showMessageBox(win, {
            type: 'info',
            title: beta ? '迹点点 TraceDot（内测版）' : '迹点点 TraceDot',
            message: beta ? '内测版：应用内容已是最新版本。' : '应用内容已是最新版本。'
          });
        }
        return null;
      }
      return applyContentUpdate(info);
    })
    .catch((err) => {
      progClose();
      console.warn('content update failed:', err && err.message);
      if (interactive) {
        dialog.showMessageBox(win, {
          type: 'warning',
          title: '检查内容更新失败',
          message: String((err && err.message) || err)
        });
      }
    })
    .finally(() => {
      contentChecking = false;
    });
}

/* 「检查更新」：以应用本体版本为准（本地内容版本 vs 线上内容版本）。
   壳（Electron / 原生能力）的版本不参与这里的比较，只在菜单里作为「客户端」展示。
   本地 > 线上（回滚过或线上清单滞后）也算「已是最新」，不做降级。 */
function checkAppUpdate() {
  if (!app.isPackaged) {
    dialog.showMessageBox(win, {
      type: 'info',
      title: '迹点点 TraceDot',
      message: '当前为开发模式，更新检查仅在打包后的应用中生效。'
    });
    return;
  }
  if (contentChecking) return;
  contentChecking = true;

  fetchManifest()
    .then((info) => {
      const local = readPageVersion();
      if (cmpVer(info.remote, local) > 0) {
        return dialog
          .showMessageBox(win, {
            type: 'info',
            title: info.beta ? '发现新版应用（内测版）' : '发现新版应用',
            message: `发现新版本 V${info.remote}，是否立即更新？`,
            detail: `当前版本 V${local}。更新只替换应用内容（约 12 MB），无需重新安装客户端。`,
            buttons: ['立即更新', '稍后', '打开下载页'],
            defaultId: 0,
            cancelId: 1
          })
          .then((r) => {
            if (r.response === 0) return applyContentUpdate(info);
            if (r.response === 2) shell.openExternal(RELEASES_URL);
            return null;
          });
      }
      /* 方案：本体已最新时不再提壳。壳只作为二级信息写进详情，避免用户为了
         一个「客户端落后」被迫重装，也避免两套版本号并排造成困惑。 */
      return dialog.showMessageBox(win, {
        type: 'info',
        title: info.beta ? '迹点点 TraceDot（内测版）' : '迹点点 TraceDot',
        message: `当前已是最新版本 V${local}`,
        detail: `客户端 ${app.getVersion()}（应用外壳，仅包含运行框架与原生能力，不影响应用版本）`
      });
    })
    .catch((err) => {
      progClose();
      console.warn('app update check failed:', err && err.message);
      dialog
        .showMessageBox(win, {
          type: 'warning',
          title: '检查更新失败',
          message: '无法连接更新服务器，是否打开下载页手动查看？',
          buttons: ['打开下载页', '稍后']
        })
        .then((r) => {
          if (r.response === 0) shell.openExternal(RELEASES_URL);
        });
    })
    .finally(() => {
      contentChecking = false;
    });
}

/* ---------- 渲染性能：让老显卡也走硬件光栅化 ----------
   ignore-gpu-blocklist：Chromium 会按驱动版本把一批 Intel 核显列入黑名单，
   命中后整窗退回软件合成，滚动与毛玻璃会卡到无法使用；这里强制忽略黑名单。
   enable-gpu-rasterization：2D 光栅化走 GPU，弱核显上收益明显。 */
app.commandLine.appendSwitch('ignore-gpu-blocklist');
app.commandLine.appendSwitch('enable-gpu-rasterization');

/* ---------- 云端接口跨域（V5.4.0 加云端功能）----------
   应用本体是 file:// 页面，它的 Origin 是字面量 "null"，不在云端服务端的 CORS
   白名单里（安卓 WebView 的 Origin 是 https://localhost，所以安卓端不用管）。
   这里在主进程给云端域名的响应补上 CORS 头，只放行迹点点自己的接口域名。
   备份包下载要读 x-jdd-version / x-jdd-sha256 / x-jdd-records 等自定义响应头，
   必须同时补 Access-Control-Expose-Headers，否则 JS 侧读不到。 */
const CLOUD_API_HOSTS = ['https://api.jidiandian.top'];
const CLOUD_EXPOSE_HEADERS = 'authorization, content-type, x-jdd-version, x-jdd-sha256, x-jdd-records, x-jdd-created-at';

function setupCloudCors() {
  try {
    session.defaultSession.webRequest.onHeadersReceived((details, callback) => {
      const headers = details.responseHeaders || {};
      if (CLOUD_API_HOSTS.some((h) => String(details.url || '').startsWith(h))) {
        headers['access-control-allow-origin'] = ['*'];
        headers['access-control-allow-methods'] = ['GET,POST,PUT,DELETE,OPTIONS'];
        headers['access-control-allow-headers'] = ['*'];
        headers['access-control-expose-headers'] = [CLOUD_EXPOSE_HEADERS];
      }
      callback({ responseHeaders: headers });
    });
  } catch (e) {
    console.warn('cloud cors setup failed:', e && e.message);
  }
}

function createWindow() {
  win = new BrowserWindow({
    width: 1440,
    height: 900,
    minWidth: 960,
    minHeight: 640,
    /* 标题跟随网页内容版本，而不是壳版本 */
    title: '迹点点TraceDot V' + (readPageVersion() || APP_VERSION),
    icon: path.join(__dirname, 'app', 'icon.png'),
    backgroundColor: '#fbfbfd',
    autoHideMenuBar: true,
    /* 先隐藏、首帧就绪再显示：避免白底闪一下再重绘整窗（老机器上这一步很明显） */
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      spellcheck: false,
      /* 12 MB 单文件里有大段内联脚本，缓存编译结果，二次启动更快 */
      v8CacheOptions: 'code'
    }
  });

  win.once('ready-to-show', () => {
    if (win && !win.isDestroyed()) win.show();
  });

  /* 网页会用自己的 <title> 覆盖窗口标题；桌面端固定显示品牌名 */
  win.on('page-title-updated', (e) => { e.preventDefault(); });
  loadApp();
  win.webContents.on('did-finish-load', () => {
    if (win && !win.isDestroyed()) {
      const pageTitle = String(win.webContents.getTitle() || '');
      const vm = pageTitle.match(/V\d+(?:\.\d+){1,3}/);
      win.setTitle(vm ? ('迹点点TraceDot ' + vm[0]) : ('迹点点TraceDot V' + (readPageVersion() || APP_VERSION)));
    }
  });

  /* 把屏幕刷新率交给渲染进程：应用内的帧率/动画时长判定以它为基准，
     否则 30Hz 外接屏会被自己的 33ms 帧长误判。 */
  try {
    const hz = Number(screen.getPrimaryDisplay().displayFrequency) || 60;
    win.webContents.on('did-finish-load', () => {
      win.webContents.executeJavaScript('window.__JDD_HZ__=' + hz).catch(() => {});
    });
  } catch (e) {
    console.warn('display frequency probe failed:', e && e.message);
  }

  // 外部链接用系统浏览器打开，不在应用内导航
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith('http')) shell.openExternal(url);
    return { action: 'deny' };
  });
}

// ---------- 壳更新渠道（electron-updater + GitHub Releases） ----------
const { autoUpdater } = require('electron-updater');

let updaterReady = false;
let pendingDownload = false;
let pendingCheck = false;

function setupUpdater() {
  // 打包环境才启用；开发模式（electron .）跳过，避免报错
  if (!app.isPackaged) return;

  /* macOS 包未签名（build.mac.identity = null），Squirrel.Mac 换不掉 app bundle：
     自动下载只会「下完装不上」，用户重启还是旧版本、下次启动又弹同一个版本。
     所以 mac 上不走自动下载，发现新版本时直接引导去官网下载页手动安装。 */
  const manualUpdate = process.platform === 'darwin';

  autoUpdater.autoDownload = false; // 先询问用户再下载
  autoUpdater.autoInstallOnAppQuit = true;

  autoUpdater.on('error', (err) => {
    progClose();
    // 未签名 Mac 包无法自动增量更新：降级为打开下载页手动下载
    const msg = String(err && err.message ? err.message : err);
    if (updaterReady && pendingDownload) {
      pendingDownload = false;
      dialog
        .showMessageBox(win, {
          type: 'warning',
          title: '迹点点 TraceDot',
          message: '自动更新不可用，是否打开下载页面手动下载新版本？',
          buttons: ['打开下载页', '稍后'],
          defaultId: 0
        })
        .then((r) => {
          if (r.response === 0) shell.openExternal(RELEASES_URL);
        });
    }
    console.warn('updater error:', msg);
  });

  /* 壳更新（安装包，几十 MB）也复用同一个进度窗与任务栏进度 ——
     原来只在下载完成后才弹一次，中间几分钟同样是空白 */
  autoUpdater.on('download-progress', (p) => {
    const pct = Number(p && p.percent) || 0;
    progSet(
      pct,
      fmtBytes(p && p.transferred) + ' / ' + fmtBytes(p && p.total) + ' · ' + pct.toFixed(0) + '%'
    );
  });

  autoUpdater.on('update-available', (info) => {
    pendingDownload = !manualUpdate;
    if (manualUpdate) {
      dialog
        .showMessageBox(win, {
          type: 'info',
          title: '发现新版本',
          message: `发现客户端新版本 V${info.version}，macOS 需手动安装。`,
          detail:
            '点「打开下载页」获取安装包，下载后把「迹点点」拖进「应用程序」覆盖旧版即可，本机数据不会丢失。',
          buttons: ['打开下载页', '稍后提醒'],
          defaultId: 0,
          cancelId: 1
        })
        .then((r) => {
          if (r.response === 0) shell.openExternal(RELEASES_URL);
        });
      return;
    }
    dialog
      .showMessageBox(win, {
        type: 'info',
        title: '发现客户端新版本',
        message: `发现客户端新版本 V${info.version}，是否立即下载？`,
        detail: '客户端是应用外壳（运行框架与原生能力），升级不影响应用内容与本地数据。下载完成后将在退出或重启时自动安装。',
        buttons: ['立即下载', '稍后提醒', '打开下载页']
      })
      .then((r) => {
        if (r.response === 0) {
          pendingDownload = false;
          progOpen('正在下载客户端 V' + info.version + '…');
          autoUpdater.downloadUpdate();
        } else if (r.response === 2) {
          pendingDownload = false;
          shell.openExternal(RELEASES_URL);
        }
      });
  });

  autoUpdater.on('update-not-available', () => {
    if (pendingCheck) {
      pendingCheck = false;
      dialog.showMessageBox(win, {
        type: 'info',
        title: '迹点点 TraceDot',
        message: '客户端已是最新版本。'
      });
    }
  });

  autoUpdater.on('update-downloaded', (info) => {
    progClose();
    dialog
      .showMessageBox(win, {
        type: 'info',
        title: '更新已就绪',
        message: `客户端 V${info.version} 已下载，立即重启安装还是稍后自动安装？`,
        buttons: ['立即重启安装', '稍后'],
        defaultId: 0
      })
      .then((r) => {
        if (r.response === 0) {
          autoUpdater.quitAndInstall(false, true);
        }
        // 选择“稍后”时，应用下次退出会自动完成安装
      });
  });

  updaterReady = true;
}

function checkShellUpdate(interactive) {
  if (!app.isPackaged) {
    if (interactive) {
      dialog.showMessageBox(win, {
        type: 'info',
        title: '迹点点 TraceDot',
        message: '当前为开发模式，更新检查仅在打包后的应用中生效。'
      });
    }
    return;
  }
  if (interactive) pendingCheck = true;
  autoUpdater.checkForUpdates().catch((err) => {
    console.warn('check failed:', err && err.message);
    pendingCheck = false;
    if (interactive) {
      dialog
        .showMessageBox(win, {
          type: 'warning',
          title: '检查更新失败',
          message: '无法连接更新服务器，是否打开下载页手动查看？',
          buttons: ['打开下载页', '稍后']
        })
        .then((r) => {
          if (r.response === 0) shell.openExternal(RELEASES_URL);
        });
    }
  });
}

function showAbout() {
  dialog.showMessageBox(win, {
    type: 'info',
    title: '关于 迹点点',
    message: '迹点点 TraceDot V' + (readPageVersion() || '—'),
    detail: '客户端 ' + app.getVersion() + '（应用外壳，仅包含运行框架与原生能力，不影响应用版本）'
  });
}

function buildMenu() {
  const isMac = process.platform === 'darwin';
  const template = [
    ...(isMac
      ? [{ role: 'appMenu', submenu: [{ label: '关于 迹点点', click: showAbout }, { type: 'separator' }, ...appMenuExtra()] }]
      : []),
    { role: 'fileMenu' },
    { role: 'editMenu' },
    { role: 'viewMenu' },
    {
      label: '帮助',
      submenu: [
        ...(!isMac ? appMenuExtra() : []),
        { type: 'separator' },
        { label: '项目主页', click: () => shell.openExternal('https://github.com/ajietudou007/TraceDot') },
        { label: '官方网站', click: () => shell.openExternal('https://jidiandian.top/website/') },
        { role: 'toggleDevTools' }
      ]
    }
  ];
  Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

function appMenuExtra() {
  return [
    /* 版本号只展示应用本体版本；壳版本明确标成「客户端」放在同一行的次要位置 */
    { label: '版本 V' + (readPageVersion() || '—') + ' · 客户端 ' + app.getVersion(), enabled: false },
    { type: 'separator' },
    { label: '检查应用更新…', click: () => checkAppUpdate() },
    { label: '检查客户端更新…', click: () => checkShellUpdate(true) },
    { label: '官网下载页（手动下载）', click: () => shell.openExternal(RELEASES_URL) }
  ];
}

/* ---------- 激活门禁 ----------
   与安卓端共用同一套云端激活接口（03_云端服务/src/activation.js）：
   - 本机没有凭证：只开激活窗口，不下载网页内容、不拉语音服务、不建主窗口；关窗即退出，无法跳过。
   - 有凭证：静默复检，只有云端明确返回吊销 / 停用 / 过期这一类 code 才踢回激活；
     网络不可达、超时、5xx 一律视为暂时无法判定，保持可用。 */
const ACTIVATION_API = 'https://api.jidiandian.top';
const ACTIVATION_LOCK_CODES = new Set([
  'INVALID_TOKEN', 'INVALID_CODE', 'CODE_NOT_FOUND', 'CODE_EXPIRED',
  'CODE_DISABLED', 'CODE_REVOKED', 'CODE_EXHAUSTED', 'CODE_NOT_STARTED', 'DEVICE_REVOKED'
]);
const ACTIVATION_ACTIVATE_TIMEOUT_MS = 15000;
const ACTIVATION_VERIFY_TIMEOUT_MS = 8000;

let activationWin = null;
let activationClosingForSuccess = false;
let gatePassed = false;
let gateTransition = false;
let gateGeneration = 0;

function activationFilePath() { return path.join(app.getPath('userData'), 'activation.json'); }

function readActivation() {
  try {
    const obj = JSON.parse(fs.readFileSync(activationFilePath(), 'utf8'));
    return {
      deviceId: typeof obj.deviceId === 'string' ? obj.deviceId : '',
      token: typeof obj.token === 'string' ? obj.token : '',
      activatedAt: Number(obj.activatedAt) || 0,
      lastCheckAt: Number(obj.lastCheckAt) || 0
    };
  } catch (e) {
    return { deviceId: '', token: '', activatedAt: 0, lastCheckAt: 0 };
  }
}

/* 合并写入：换 token 时保留 deviceId，清 token 时也不丢设备标识 */
function writeActivation(patch) {
  const next = Object.assign(readActivation(), patch);
  if (!next.deviceId) next.deviceId = require('crypto').randomUUID();
  try {
    fs.mkdirSync(path.dirname(activationFilePath()), { recursive: true });
    fs.writeFileSync(activationFilePath(), JSON.stringify(next), 'utf8');
  } catch (e) {
    console.warn('activation write failed:', e && e.message);
  }
  return next;
}

/* 返回 null 表示网络层失败（不可判定），否则返回 { status, data } */
async function postActivation(pathname, payload, timeoutMs) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), timeoutMs);
  try {
    const res = await fetch(ACTIVATION_API + pathname, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(payload),
      signal: ctrl.signal
    });
    const data = await res.json().catch(() => null);
    return { status: res.status, data };
  } catch (e) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

function activationPageHtml() {
  return `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>激活迹点点</title>
<style>
:root{--bg:#fbfbfd;--card:#ffffff;--line:rgba(19,47,88,.10);--text:#132f58;--sub:#64748b;--brand:#2e7ff2;--err:#d93f36}
@media (prefers-color-scheme:dark){:root{--bg:#101418;--card:#171c22;--line:rgba(255,255,255,.10);--text:#eef2f7;--sub:#93a1b3;--brand:#5b9bff}}
*{box-sizing:border-box}
body{margin:0;height:100vh;display:flex;align-items:center;justify-content:center;background:var(--bg);
font-family:"Microsoft YaHei","PingFang SC",system-ui,sans-serif;color:var(--text);-webkit-user-select:none}
.card{width:100%;max-width:360px;padding:28px 24px;background:var(--card);border:1px solid var(--line);border-radius:20px;text-align:center}
.logo{width:48px;height:48px;margin:0 auto 14px;border-radius:14px;background:var(--brand);color:#fff;
font-size:22px;font-weight:700;display:flex;align-items:center;justify-content:center}
h1{margin:0 0 6px;font-size:19px;font-weight:600}
.sub{margin:0 0 18px;font-size:12.5px;color:var(--sub);line-height:1.6}
input{width:100%;height:46px;padding:0 14px;border-radius:12px;border:1px solid var(--line);background:transparent;
color:var(--text);font-size:14.5px;letter-spacing:.06em;text-align:center;outline:none;font-family:inherit}
input:focus{border-color:var(--brand)}
button{width:100%;height:46px;margin-top:12px;border:0;border-radius:12px;background:var(--brand);color:#fff;
font-size:14.5px;font-weight:600;cursor:pointer;font-family:inherit}
button:disabled{opacity:.55;cursor:default}
.err{min-height:18px;margin:10px 0 0;font-size:12px;color:var(--err);line-height:1.5}
.hint{margin:14px 0 0;font-size:11.5px;color:var(--sub)}
</style></head>
<body><div class="card">
<div class="logo">迹</div>
<h1>激活迹点点</h1>
<p class="sub">请输入激活码以使用桌面端</p>
<input id="code" maxlength="64" autocomplete="off" spellcheck="false" placeholder="JDD-XXXX-XXXX-XXXX">
<button id="btn">激活</button>
<p class="err" id="err"></p>
<p class="hint">激活码在官网或购买凭证中查看，一个码可在多端使用</p>
</div>
<script>
var input=document.getElementById('code'),btn=document.getElementById('btn'),errEl=document.getElementById('err');
function setErr(t){errEl.textContent=t||''}
function setBusy(b){btn.disabled=b;btn.textContent=b?'激活中…':'激活'}
input.addEventListener('input',function(){
  var pos=input.selectionStart;input.value=input.value.toUpperCase();input.setSelectionRange(pos,pos);
});
input.addEventListener('keydown',function(e){if(e.key==='Enter')go()});
btn.addEventListener('click',go);
function go(){
  var code=input.value.trim().toUpperCase();
  if(!code){setErr('请先输入激活码。');return}
  if(!window.jddActivation||typeof window.jddActivation.activate!=='function'){setErr('激活通道未就绪，请重新启动应用。');return}
  setErr('');setBusy(true);
  window.jddActivation.activate(code).then(function(out){
    if(out&&out.ok)return;
    setBusy(false);setErr((out&&out.message)||'激活码不正确，请核对后重试。');
  }).catch(function(){setBusy(false);setErr('激活失败，请重试。')});
}
input.focus();
</script></body></html>`;
}

function openActivationWindow() {
  if (activationWin && !activationWin.isDestroyed()) { activationWin.focus(); return activationWin; }
  activationWin = new BrowserWindow({
    width: 460,
    height: 560,
    resizable: false,
    maximizable: false,
    fullscreenable: false,
    title: '激活迹点点',
    backgroundColor: nativeTheme.shouldUseDarkColors ? '#101418' : '#fbfbfd',
    autoHideMenuBar: true,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });
  activationWin.once('ready-to-show', () => {
    if (activationWin && !activationWin.isDestroyed()) activationWin.show();
  });
  activationWin.on('closed', () => {
    activationWin = null;
    /* 没激活就关窗 = 主动退出，不让应用留在无门禁状态 */
    if (!activationClosingForSuccess && !gatePassed) app.quit();
  });
  /* 写到 userData 再用 loadFile：data: URL 的源不透明，preload 不保证生效 */
  const file = path.join(app.getPath('userData'), 'activation.html');
  try {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, activationPageHtml(), 'utf8');
    activationWin.loadFile(file);
  } catch (e) {
    console.warn('activation page failed:', e && e.message);
  }
  return activationWin;
}

function closeActivationWindow() {
  if (!activationWin || activationWin.isDestroyed()) return;
  activationClosingForSuccess = true;
  activationWin.close();
  activationClosingForSuccess = false;
  activationWin = null;
}

/* 云端判定失效：清凭证、先开激活窗再关主窗（顺序反了会触发零窗口退出） */
function enforceReactivation(reason) {
  gateGeneration += 1;
  gatePassed = false;
  console.warn('activation revoked:', reason || 'unknown');
  writeActivation({ token: '' });
  openActivationWindow();
  if (win && !win.isDestroyed()) {
    const old = win;
    win = null;
    old.destroy();
  }
}

async function verifyActivation(token) {
  const before = gateGeneration;
  const out = await postActivation('/api/activate/verify', { token }, ACTIVATION_VERIFY_TIMEOUT_MS);
  if (!out) { console.log('activation verify unreachable, keep unlocked'); return; }
  if (before !== gateGeneration) return;
  if (out.status >= 200 && out.status < 300) {
    writeActivation({ lastCheckAt: Date.now() });
    return;
  }
  if (out.status >= 500) { console.log('activation verify server error ' + out.status + ', keep unlocked'); return; }
  const code = out.data && out.data.code ? String(out.data.code) : '';
  if (out.status !== 403 || !ACTIVATION_LOCK_CODES.has(code)) {
    console.log('activation verify ' + out.status + ' code=' + (code || '-') + ', keep unlocked');
    return;
  }
  enforceReactivation(code);
}

async function handleActivateRequest(_event, rawCode) {
  const code = String(rawCode || '').trim().toUpperCase();
  if (!code) return { ok: false, message: '请先输入激活码。' };
  const activation = readActivation();
  const out = await postActivation('/api/activate', {
    code: code,
    deviceId: activation.deviceId || writeActivation({}).deviceId,
    platform: 'desktop',
    appVersion: app.getVersion(),
    channel: isBetaChannel() ? 'beta' : 'release'
  }, ACTIVATION_ACTIVATE_TIMEOUT_MS);
  if (!out) return { ok: false, message: '网络不可用，请联网后重试。' };
  const data = out.data;
  const token = data && typeof data.token === 'string' ? data.token.trim() : '';
  if (out.status >= 200 && out.status < 300 && data && data.ok === true && token) {
    writeActivation({ token: token, activatedAt: Date.now(), lastCheckAt: Date.now() });
    console.log('activation ok, tier=' + (data.tier || '-'));
    closeActivationWindow();
    startApp().catch(() => {});
    return { ok: true };
  }
  const message = data && typeof data.message === 'string' ? data.message.trim() : '';
  console.log('activation failed status=' + out.status + ' code=' + ((data && data.code) || '-'));
  return { ok: false, message: message || '激活码不正确，请核对后重试。' };
}

/* 门禁放行后的正常启动流程（原 whenReady 主体） */
async function startApp() {
  const gen = gateGeneration;
  gateTransition = true;
  try {
    try {
      setupCloudCors();
    } catch (e) {
      console.warn('cloud cors failed:', e && e.message);
    }
    try {
      ensurePage();
    } catch (e) {
      console.warn('ensure page failed:', e && e.message);
    }
    buildMenu();
    await startTtsService();
    /* 启动期间后台复检已判定失效：不再建主窗口，留在激活界面 */
    if (gen !== gateGeneration) return;
    gatePassed = true;
    createWindow();
    setupUpdater();
    if (app.isPackaged) {
      /* 启动只做内容更新（用户感知的「版本」就是本体版本）。
         壳更新不再自动弹窗：它只随大版本统一发布，用户可在「帮助」菜单手动检查。 */
      setTimeout(() => checkContent(false), 9000);
    }
  } finally {
    gateTransition = false;
  }
}

app.whenReady().then(async () => {
  /* 网页侧设置通道：落标记文件；刚切到内测时立刻拉一次内测内容清单，
     用户申请获批后不用再手动点「检查内容更新」。 */
  ipcMain.on('jdd:set-beta-channel', (e, ch) => {
    const wasBeta = isBetaChannel();
    writeBetaChannel(ch);
    if (!wasBeta && isBetaChannel()) setTimeout(() => checkContent(false), 500);
  });
  /* 激活窗口唯一的通信入口 */
  ipcMain.handle('jdd:activate', handleActivateRequest);
  app.on('activate', () => {
    if (activationWin && !activationWin.isDestroyed()) { activationWin.focus(); return; }
    if (gatePassed && BrowserWindow.getAllWindows().length === 0) createWindow();
  });

  const activation = readActivation();
  if (!activation.token) {
    console.log('no activation token, show gate');
    openActivationWindow();
    return;
  }
  /* 复检与启动并行，静默进行，不额外拖延主窗口显示 */
  verifyActivation(activation.token).catch(() => {});
  await startApp();
});

app.on('window-all-closed', () => {
  /* 激活成功到主窗口出现之间会短暂没有窗口，此时不能退出 */
  if (gateTransition) return;
  if (process.platform !== 'darwin') app.quit();
});

app.on('will-quit', () => {
  if (ttsProc) {
    try {
      ttsProc.kill();
    } catch (e) {
      /* 服务已退出 */
    }
    ttsProc = null;
  }
});
