#!/usr/bin/env node
/**
 * 百度普通收录主动推送。
 *
 * 用法（token 在百度搜索资源平台 → 普通收录 → API 提交 里拿）：
 *   set BAIDU_TOKEN=xxxxxxxx
 *   node scripts/baidu-push.js
 *
 * 也可以只推单条：node scripts/baidu-push.js https://jidiandian.top/website/
 * 不传参数时推 sitemap.xml 里列出的全部 URL（去掉根域名的跳转页，百度对 meta refresh 不友好）。
 */

const SITE = 'jidiandian.top';
const DEFAULT_URLS = [
  'https://jidiandian.top/website/',
  'https://jidiandian.top/website/changelog.html',
];

async function main() {
  const token = (process.env.BAIDU_TOKEN || '').trim();
  if (!token) {
    console.error('缺少 BAIDU_TOKEN，请先设置环境变量（百度搜索资源平台 → 普通收录 → API 提交）。');
    process.exit(1);
  }

  const urls = process.argv.slice(2).filter((u) => /^https?:\/\//.test(u));
  const list = urls.length ? urls : DEFAULT_URLS;

  const res = await fetch(
    `http://data.zz.baidu.com/urls?site=${encodeURIComponent(SITE)}&token=${encodeURIComponent(token)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'text/plain' },
      body: list.join('\n'),
    },
  );
  const text = await res.text();
  console.log('HTTP ' + res.status);
  console.log(text);
  if (!res.ok) process.exit(1);
}

main().catch((e) => {
  console.error('推送失败：' + (e && e.message));
  process.exit(1);
});
