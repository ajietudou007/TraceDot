// 迹点点 V5.5.0 票面光栅化桥。
// 逐字沿用 album-detail-screen 中的 record → 渲染器入参映射，保证与 5.5 珍藏册一致。
// 渲染器、底图、字体、bwip 全部随 APK 投递，离线可用。
import { a as renderRail } from './assets/ticket-render-CECmzrqU.js';
import { f as transitTicketNo, u as renderTransit } from './assets/transit-render-CzW2DEqi.js';
import { c as venueTicketNo, o as renderVenue } from './assets/venue-render-Bdk26DRq.js';
import { c as renderBpass, i as bpassPrep, s as bpassEnsure } from './assets/bpass-render-Blh-izxq.js';
import { t as pinyinTitle } from './assets/pinyin-7EionT6_.js';

const TRANSIT_KIND = { 公交: 'bus', 地铁: 'metro', 出租车: 'taxi', 客运: 'coach', 船: 'ferry', 船票: 'ferry' };
const VENUE_KIND = { 电影: 'movie', 景区: 'scenic', 演唱会: 'concert' };

// 院线品牌标：取自 V5.5 网页端 V5M_ASSETS（s1~s5 的原图），
// 渲染器只有在拿到 brandImages 时才画 logo，否则回落成纯文字。
const BRAND_SRC = {
  omnijoi: './assets/brand/omnijoi.png',
  maoyan: './assets/brand/maoyan.png',
  maoyanWm: './assets/brand/maoyanWm.png',
  chinafilm: './assets/brand/chinafilm.png',
  wanda: './assets/brand/wanda.png',
  taopiaopiao: './assets/brand/taopiaopiao.png',
};
const brandImages = {};
const brandReady = Promise.all(Object.keys(BRAND_SRC).map((key) => new Promise((resolve) => {
  try {
    const img = new Image();
    let done = false;
    const finish = () => {
      if (done) return;
      done = true;
      if (img.complete && img.naturalWidth) brandImages[key] = img;
      resolve();
    };
    img.onload = finish;
    img.onerror = finish;
    img.src = BRAND_SRC[key];
    setTimeout(finish, 1500);
  } catch (_) {
    resolve();
  }
})));

const s = (v) => (v == null ? '' : String(v));

/* 官方特殊英文站名：香港西九龙不是拼音，12306/港铁写法为 HKWestKowloon。 */
const PY_OFFICIAL = { '香港西九龙': 'HKWestKowloon' };

/* 站库是票面拼音的权威来源（3343 条，含多音字站名），与网页端同源。
   WebViewAssetLoader 把 assets 挂在 https://appassets.androidplatform.net/assets/，
   这里从 www/ 上跳一级读取 data/stations.txt。 */
const stationPyMap = Object.create(null);
const stationReady = (async () => {
  try {
    if (typeof fetch !== 'function') return;
    const res = await fetch('../data/stations.txt', { cache: 'no-store' });
    if (!res || !res.ok) return;
    const text = await res.text();
    text.split(/\r?\n/).forEach((line) => {
      const p = String(line || '').split('|');
      if (p.length >= 2) {
        const name = p[0].trim();
        const py = p[1].trim();
        if (name && py) stationPyMap[name] = py;
      }
    });
  } catch (_) { /* 站库读取失败时退回拼音库 */ }
})();

function stationPinyin(name) {
  const raw = String(name == null ? '' : name).trim();
  if (!raw) return '';
  const bare = raw.replace(/站$/, '');
  if (PY_OFFICIAL[raw]) return PY_OFFICIAL[raw];
  if (PY_OFFICIAL[bare]) return PY_OFFICIAL[bare];
  const db = stationPyMap[raw] || stationPyMap[bare];
  if (db) return String(db).toUpperCase();
  try {
    const py = pinyinTitle(bare || raw);
    if (py) return String(py).toUpperCase();
  } catch (_) { /* 回退 */ }
  return raw.replace(/[^A-Za-z]/g, '').toUpperCase();
}

function splitSeat(v) {
  const t = s(v).trim();
  const m = t.match(/^(.+?)\s*(上铺|中铺|下铺)$/);
  return m ? { seat: m[1].trim(), berth: m[2] } : { seat: t, berth: '' };
}

/* 历史云端数据在恢复/同步后可能把「04车」重复拼进车厢座位（04车04车04F号），
   渲染前做一次幂等清洗，保证票面只出现一段「NN车」。 */
function cleanCoach(v) {
  const t = s(v).trim();
  const m = t.match(/\d{1,3}/);
  return m ? m[0] : t;
}
function cleanSeatNo(v, coach) {
  let t = s(v).trim();
  if (coach) {
    const esc = coach.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    t = t.replace(new RegExp('^(?:' + esc + '车)+'), '');
  }
  return t.replace(/^(?:\d{1,3}车)+/, '').replace(/号+$/, '').trim();
}

/* 电脑端「附加信息二」有固定分行规则（如：报销凭证 遗失不补 / 退票改签时必须交回车站）。
   历史与云端数据把预置文案拍平成了一段，这里按官方分行恢复成「 / 」两段，
   避免被自适应折行错误截断；用户自行输入的其它文字保持原样。 */
const NOTE2_PRESETS = [
  ['报销凭证 遗失不补 退票改签时必须交回车站', '报销凭证 遗失不补 / 退票改签时必须交回车站'],
  ['报销凭证 遗失不补 退票改签时须交回车站', '报销凭证 遗失不补 / 退票改签时须交回车站'],
  ['买票请到12306 发货请到12306', '买票请到12306 / 发货请到12306'],
  ['奋斗百年路 启航新征程 热烈庆祝中国共产党成立100周年', '奋斗百年路 启航新征程 / 热烈庆祝中国共产党成立100周年'],
];
function note2Text(v) {
  const t = s(v).trim();
  if (!t) return '';
  const norm = t.replace(/\s+/g, ' ');
  for (let i = 0; i < NOTE2_PRESETS.length; i++) {
    if (norm === NOTE2_PRESETS[i][0]) return NOTE2_PRESETS[i][1];
  }
  return t;
}

function classify(rec) {
  if (TRANSIT_KIND[rec.kind]) return 'transit';
  if (VENUE_KIND[rec.kind]) return 'venue';
  if (rec.kind === '航班') return 'plane';
  return 'ticket';
}

function transitModel(e) {
  const kind = TRANSIT_KIND[e.kind] || 'bus';
  return {
    kind,
    model: {
      city: s(e.city), line: s(e.train), from: s(e.from), to: s(e.to),
      date: s(e.date), time: s(e.dep), price: e.price, seat: s(e.seat),
      receipt: s(e.invoiceNo || e.receipt || e.ticketNo),
      ship: s(e.ship || e.train), ticketNo: transitTicketNo(kind, e.date, e.dep),
      note: '纪念票样 · 非官方凭证',
    },
    opts: { kind, style: s(e.faceStyle), faceColor: s(e.faceColor), pixelRatio: 2 },
  };
}

// 与 5.5 网页端逐套对齐：仅这些样式本身带二维码，其余样式（经典 / f1 / f4 /
// g3 / j1 / j3 / j4）在 5.5 里没有二维码，不能由渲染器补画。
const VENUE_QR_STYLES = {
  movie: ['f2', 'f3', 's1', 's2', 's3', 's4', 's5'],
  scenic: ['j2'],
  concert: ['g1', 'g2', 'g4'],
};

function venueModel(e, mode) {
  const kind = VENUE_KIND[e.kind] || 'movie';
  const faceStyle = s(e.faceStyle);
  return {
    model: {
      title: s(e.train || e.title), city: s(e.city), district: s(e.district),
      cinema: s(e.cinema || e.venue || e.from), venue: s(e.venue || e.from),
      entrance: s(e.entrance), hall: s(e.hall), zone: s(e.zone),
      date: s(e.date), time: s(e.dep), seat: s(e.seat), price: e.price,
      count: e.count == null || s(e.count) === '' ? '' : s(e.count),
      ticketNo: s(e.ticketNo) || venueTicketNo(kind, e.date, e.dep),
      ticketCode: s(e.ticketCode), ticketType: s(e.ticketType),
      channel: s(e.channel), orderNo: s(e.orderNo),
      format: s(e.format), language: s(e.language),
      serviceFee: e.serviceFee, venueFee: e.venueFee,
      saleTime: s(e.saleTime), staffNo: s(e.staffNo),
      note: s(e.note),
    },
    // 非工坊预览（珍藏册 / 导出）不画「海报待设置」占位，与 5.5 导出一致
    opts: {
      kind, style: faceStyle, pixelRatio: 2, hidePlaceholder: mode !== 'preview',
      showQR: (VENUE_QR_STYLES[kind] || []).indexOf(faceStyle) >= 0,
      brandImages,
    },
  };
}

function flightModel(e) {
  return {
    model: {
      fromCode: s(e.fromCode), fromCity: s(e.from), fromTerm: s(e.depPlatform),
      toCode: s(e.toCode), toCity: s(e.to), toTerm: s(e.arrPlatform),
      flight: s(e.train), date: s(e.date), time: s(e.dep), dep: s(e.depTime || e.dep), arr: s(e.arr),
      gate: s(e.gate), seat: s(e.seat), cabin: s(e.seatClass), seq: s(e.ci),
      etkt: s(e.ticketNo), nameCn: s(e.name), nameEn: s(e.nameEn), airline: s(e.airline),
      airlineCode: s(e.airlineCode),
      showQR: e.showQR !== false, showBar: e.showBar !== false,
      note: '', km: s(e.km), price: e.price, punct: s(e.punctuality),
      acType: s(e.actype), tail: s(e.tail),
    },
    opts: { style: s(e.faceStyle) || 'classic', pixelRatio: 2 },
  };
}

function railModel(e, style) {
  const coach = cleanCoach(e.carriage);
  const r = splitSeat(cleanSeatNo(e.seat, coach));
  // 二等座（无座）：票面席别只显示「二等座」，车厢座位区显示「{车厢}车  无座」
  const noSeat = s(e.seatClass) === '二等座（无座）';
  return {
    model: {
      ticketNo: s(e.ticketNo), checkin: s(e.gate), fromStation: s(e.from),
      fromPinyin: stationPinyin(e.from), toStation: s(e.to), toPinyin: stationPinyin(e.to),
      train: s(e.train), seatClass: noSeat ? '二等座' : s(e.seatClass), date: s(e.date), time: s(e.dep),
      coach: coach, seat: noSeat ? '无座' : r.seat, berth: r.berth, price: e.price,
      passengerName: s(e.name), passengerId: s(e.idNo), note2: note2Text(e.note),
      note1: s(e.note1), machineNo: s(e.machineNo),
      marks: s(e.marks).split(',').map((t) => t.trim()).filter(Boolean),
    },
    opts: { style: style || 'blue', pixelRatio: 2 },
  };
}

function draw(canvas, rec, mode, poster) {
  const bwip = window.bwipjs || null;
  const kind = classify(rec);
  if (kind === 'transit') {
    const r = transitModel(rec);
    r.opts.bwip = bwip;
    return renderTransit(canvas, r.model, r.opts);
  }
  if (kind === 'venue') {
    const r = venueModel(rec, mode);
    r.opts.bwip = bwip;
    if (poster) { r.opts.posterImage = poster; r.opts.posterCrop = { z: 1, x: 50, y: 50 }; }
    return renderVenue(canvas, r.model, r.opts);
  }
  if (kind === 'plane') {
    const r = flightModel(rec);
    r.opts.bwip = bwip;
    return renderBpass(canvas, r.model, r.opts);
  }
  // 珍藏册与工坊一样跟随所选模板（示例导入需要同票种内出现多款样式）
  const style = rec.faceStyle || 'blue';
  const r = railModel(rec, style);
  r.opts.bwip = bwip;
  // 铁路底图首次绘制才异步加载；加载完成后通知 render() 再重绘，避免固定延迟导致导出缺底图。
  r.opts.onBgLoad = notifyBgLoaded;
  return renderRail(canvas, r.model, r.opts);
}

/* 铁路底图加载完成通知：render() 在首绘前登记等待者。 */
let bgWaiters = [];
function notifyBgLoaded() {
  const waiters = bgWaiters;
  bgWaiters = [];
  for (const done of waiters) { try { done(); } catch (_) { /* ignore */ } }
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** 电影海报（data URL）预加载，失败不阻塞票面渲染。 */
function loadImage(src) {
  return new Promise((resolve) => {
    if (!src) { resolve(null); return; }
    try {
      const img = new Image();
      let done = false;
      const finish = () => { if (!done) { done = true; resolve(img.complete && img.naturalWidth ? img : null); } };
      img.onload = finish;
      img.onerror = finish;
      img.src = src;
      setTimeout(finish, 1500);
    } catch (_) { resolve(null); }
  });
}

async function render(rec, mode) {
  await brandReady;
  await stationReady;
  if (document.fonts && document.fonts.load) {
    try {
      await document.fonts.load('500 40px MiSans');
      await document.fonts.load('600 40px MiSans');
      await document.fonts.ready;
    } catch (_) { /* 字体缺失时按系统回退，与 5.5 一致 */ }
  }
  const canvas = document.createElement('canvas');
  const poster = await loadImage(rec.poster);
  const kind = classify(rec);

  // 铁路底图：首绘前登记等待者，等 onBgLoad 真正触发再重绘；兜底 800ms 防止底图缺失时卡死。
  let bgPromise = null;
  if (kind === 'ticket') {
    bgPromise = new Promise((resolve) => {
      let settled = false;
      const done = () => { if (!settled) { settled = true; resolve(); } };
      bgWaiters.push(done);
      setTimeout(done, 800);
    });
  }

  if (!draw(canvas, rec, mode, poster)) throw new Error('renderer returned false');

  // 底图 / 航司 logo / 二维码异步加载后重绘一次，等资源就绪再取图。
  if (kind === 'plane') {
    const r = flightModel(rec);
    await new Promise((resolve) => {
      let settled = false;
      const done = () => { if (!settled) { settled = true; resolve(); } };
      try { bpassEnsure(bpassPrep(r.model), done); } catch (_) { done(); }
      setTimeout(done, 1200);
    });
  } else if (bgPromise) {
    await bgPromise;
  } else {
    await sleep(320);
  }

  if (!draw(canvas, rec, mode, poster)) throw new Error('redraw returned false');
  return canvas.toDataURL('image/png');
}

window.jddRenderTicket = function (json, mode) {
  try {
    const rec = JSON.parse(json);
    return render(rec, mode || 'album');
  } catch (e) {
    return Promise.reject(e);
  }
};

// Android 侧经 addJavascriptInterface 注入 JddBridge，用请求 id 回传结果。
window.jddRenderToBridge = function (requestId, json, mode) {
  let rec;
  try {
    rec = JSON.parse(json);
  } catch (e) {
    window.JddBridge.onError(requestId, 'bad json: ' + e);
    return;
  }
  render(rec, mode || 'album').then(
    (dataUrl) => window.JddBridge.onResult(requestId, dataUrl),
    (err) => window.JddBridge.onError(requestId, String((err && err.message) || err)),
  );
};

window.jddHarnessReady = true;
