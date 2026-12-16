# 迹点点 iOS（V6.2.4 · iPhone）

安卓端「迹点点」的 iOS 移植工程。只适配 **iPhone 直板机**（`TARGETED_DEVICE_FAMILY = 1`，仅竖屏），
最低 **iOS 16.0**。票面不是重画的，而是复用 5.5 的 canvas 渲染器（ticket / bpass / transit / venue 四套 JS
+ bwip-js + MiSans），与安卓、网页端出图完全一致。

## 快速开始（Mac 上三步）

```bash
# 1. 生成 Xcode 工程（需要 xcodegen）
brew install xcodegen
xcodegen generate          # 或者直接跑 ./build.sh，它包含生成 + 编译

# 2. 打开工程
open Jidiandian.xcodeproj

# 3. 选一个 iPhone 模拟器，Command + R
```

真机运行还需要：选中 target → Signing & Capabilities → 勾选自己的 Team（bundle id 改成自己可用的，
例如 `top.你的名字.jidiandian`），然后 Command+R。

命令行编译（模拟器，免签名）：

```bash
./build.sh          # 没有可执行权限时用 bash build.sh
```

## 首次启动：激活门禁

App 启动先走云端激活（`POST https://api.jidiandian.top/api/activate`，`platform=ios`，`channel=release`），
与安卓同一套凭证体系：激活成功后本机只存 token，冷启动与回前台静默复检；断网、超时、5xx 一律保持已激活。

**没有激活码时**，门禁页底部有「本机体验模式」：不联网、不写云端凭证，其余功能与正式版一致，
票根与计划都只落在本机。拿到激活码后可在「我的 → 设置与关于 → 重新输入激活码」里切换为正式激活。
（这两个按钮的差别在 README 里写清楚了，不是隐藏开关。）

## 这一版已经适配的功能

| 模块 | 状态 | 说明 |
| --- | --- | --- |
| 地图 | ✅ | SVG 陆地/南海轮廓投影 + 钉点 + 统计 + 全屏，数据结构与安卓一致 |
| 珍藏册 | ✅ | 账本、本月封面流、按类别/年份筛选、月份分组、里程补算、清除 |
| 票面出图 | ✅ | WKWebView + 5.5 canvas 渲染器，10 种票面全覆盖；失败时如实显示「没有出图」 |
| 火车票工坊 | ✅ | 8 套模板、席别/铺位/优惠标识、车票详情字段，实时预览 + 存入珍藏册 |
| 登机牌工坊 | ✅ | 6 套样式、4 种头部布局、3 种 Logo 方案、主题色、二维码/条形码开关 |
| 交通票据工坊 | ✅ | 公交 / 地铁 / 出租 / 客运 / 船，各自模板与必填规则 |
| 影演票据工坊 | ✅ | 电影 / 景区 / 演唱会，各自模板与必填规则 |
| 票根详情 | ✅ | 真实票面 + 字段分组 + 编辑（回到对应工坊）+ 删除 |
| 计划 | ✅ | 计划列表 / 详情 / 天气与打包清单（本地数据） |
| 我的 | ✅ | 账本统计、等级、外观主题、昵称、版本信息 |
| 导入导出 | ✅ | `trip-ledger.records.v1` 快照导出/导入，与安卓备份可互灌 |
| 示例票根 | ✅ | 40 张（10 票种 × 4 张，模板不重复），重复导入自动跳过 |
| 一件导出票面 | ✅ | 逐张出 PNG 后交给系统分享（可存进照片 / 文件） |
| 更新检查 | ✅ | 读 `https://jidiandian.top/app/latest.json`，展示新版本与更新说明 |

## 还没适配（App 内点开会明确提示，不会假装可用）

- 站内消息、云端账号与云备份（`CloudAccount` / `CloudBackup`）
- AI 设置与 AI 行程规划（`AiClient` / `AiPlanScreen`）
- 我的成就、年度回顾（`Achievement` / `ReportScreen`）
- 铁路查询（`RailGo`）、语音广播（`LocalTtsEngine`，iOS 侧需要另行用 AVSpeechSynthesizer 接）
- 票面 OCR / PDF 导入（`TicketOcr` / `PdfText`）、登机牌照片识别
- 电影海报匹配（OMDb + AI 译名）
- 强制更新门槛（安卓是装 APK，iOS 只能提醒）

## 票面渲染是怎么跑起来的

- 渲染资源随包投递：`Jidiandian/Resources/ticket/www/`（`ticket-harness.html` + `harness.js` + 四套渲染器
  + `libs/bwip-js.js` + MiSans woff2 + 铁路底图与院线标），站库在 `Resources/ticket/data/stations.txt`。
- `project.yml` 把 `Resources` 声明为**文件夹引用**，保证 `www/`、`data/` 的相对路径不被压平。
- `TicketFaceRenderer` 注册自定义协议 `jdd-ticket://local/...` 提供服务（WKWebView 的 `fetch` 不支持自定义
  协议，所以站库文本在 `documentStart` 阶段直接注入，并给 `fetch` 打了垫片）。
- 出图走 `window.jddRenderToBridge(id, json, mode)`，原生侧用 `WKScriptMessageHandler` 收 dataURL，
  20 秒超时；`mode` 为 `preview / album / thumb`，`thumb` 会降采样到 480 宽并写回记录的 `thumb`。
- 缓存：`Caches/ticket-cache/<sha1>.png`（key = 渲染版本 + mode + 渲染字段 JSON），超过 300 张按时间清理。
  换渲染器资源时把 `TicketFaceRenderer.version` +1 即可整体失效。

## 数据在哪

- 票根：`Application Support/Jidiandian/trip-ledger.records.json`（外层 `schema = trip-ledger.records.v1`）
- 计划：同目录下的计划快照
- 偏好：`UserDefaults`（主题 `jdd-theme.v1`、昵称、字号，与安卓 key 对齐）
- 工程开了 `UIFileSharingEnabled`，可以直接用「文件」App 把备份 JSON 拷进/拷出 App 沙盒

## 目录

```
project.yml                 XcodeGen 工程描述（iPhone 专用、仅竖屏、iOS 16）
build.sh                    生成工程 + 编译模拟器
Jidiandian/
  App/                      App 入口、AppState、路由、激活门禁
  Theme/                    色板 / 字号 / 组件（与安卓 JddTokens 对齐）
  Data/                     票根、计划、城市库、统计、备份、示例、更新检查
  Map/                      SVG 解析、陆地画布、钉点
  Ticket/                   WKWebView 票面渲染器、票面视图、批量导图
  Workshop/                 工坊骨架 + 四个工坊
  Screens/                  地图 / 珍藏 / 计划 / 我的 / 票根详情 / 激活页
  Resources/                SVG 地图、坐标、站库、机场/景区库、ticket/ 渲染器
```

## 常见问题

- **`xcodegen: command not found`**：`brew install xcodegen`；或手写工程把 `Jidiandian/` 下所有 `.swift`
  与 `Resources`（文件夹引用）拖进去，Info.plist 里补 `UIFileSharingEnabled` 与竖屏方向。
- **票面一直显示「没有出图」**：先看模拟器/真机是否禁用了 WKWebView；再看控制台 `TicketRenderer` 相关日志；
  资源缺失（`Resources/ticket/www/ticket-harness.html` 不在包里）也会导致这个结果。
- **激活提示网络不可用**：模拟器需要能访问 `api.jidiandian.top`；内网/代理环境下直接用「本机体验模式」。
- **真机装不上**：bundle id 与他人冲突，或没有选择 Team（Personal Team 也可以，7 天有效期）。
