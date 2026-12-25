# 迹点点 TraceDot · 功能详表（V6.3.1）

> 适用版本：**V6.3.1**（2026-12-21）· 网页端 / 桌面端 / 安卓端 / iOS 端四端同步
> 应用本体：单文件 HTML，约 24.1 MB，零构建、断网可用、本地优先、云端可选
> 截图：全部截自**网页端 V6.3.1**，已导入内置示例文件（9 票种 45 条示例记录），见 [screenshots/](screenshots/)

---

## 一、十大功能模块

| # | 模块 | 核心能力 | 数据与导出 |
|---|------|----------|------------|
| 01 | **行程地图** | 自绘 SVG 中国底图；铁路实线弧、航班航路与飞机标记、到访城市点亮；榜单统计（距离 / 时长 / 费用 / 城市数）；图层开关与悬停明细；添加行程即时预览真实票面 | 读取珍藏册全部记录；3,267 站站名库 + 全球机场库 + 333 城市坐标库 |
| 02 | **我的旅游计划** | 对话式 AI 行程规划；按天行程卡与时间轴、天气、行李清单；多轮追问与修改；保存为计划、分享、重新规划 | 计划存本机（网页 IndexedDB / 安卓 Room / iOS JSON）；AI 接口可自填 Key |
| 03 | **火车票工坊** | 12306 风格票根；六款底图（蓝 / 蓝纸 / 蓝磁 / 红 / 红纸 / 红磁）；正反面制作；**23 个独立文字模块**可分别调字号 / 字重 / 字距 / 位置 / 字体方案；14 个优惠标识；行程 PDF 导入；纸质票拍照 OCR；草稿与上次输入自动记忆 | 二维码指向本票信息；导出 PNG（Canvas 直出）；入册珍藏册 |
| 04 | **列车水牌制作** 🆕 | **车厢水牌 6 套模板** + **电子水牌 4 套车头点阵屏模板**；站名拼音自动生成；22 种等级配色与自定义等级；中英双语滚动 | 导出 MP4 / GIF 动画与 PNG / JPG / BMP 静帧，存入「我的图库」 |
| 05 | **登机牌工坊** | 全球机场 / 航司数据库联想；条带码为**真 PDF417**（BCBP 内容，与二维码同源可回扫）；扫描件 AI 识别回填 | 导出 PNG（html2canvas 2x）；入册珍藏册 |
| 06 | **交通票工坊** | 公交、地铁、出租车发票、长途客运、船票五种票面差异化版式；**入册字段随票种自动切换**；一维条码 / 二维码 | 导出 PNG；入册珍藏册 |
| 07 | **影演票工坊** | 电影票（五套票面）、景区门票、演唱会票；配色自定义；电影海报 / 景区图自动匹配与自定义取景；全国 4A / 5A 景区联想 | 导出 PNG；入册珍藏册 |
| 08 | **珍藏册** | 行程编年史时间轴（按出行时间串联，支持横向回溯）；票种 / 年份 / 城市筛选；全部票数、本年度、累计花费、足迹地点汇总；卡片直编；**导入示例文件**（9 票种 45 条） | 导入 / 导出 JSON / CSV / ICS；批量导出票根图片；导入前自动快照、一键回滚且可撤销；V6.3.1 支持「删除云端及本地示例」 |
| 09 | **铁路查询** | 内嵌开源 RailGo（railgo.dev）：车次时刻与正晚点、车站查询、动车组查询、列车图鉴；首次使用需明确同意联网授权 | 查询结果仅供参考，以 12306 官方为准；不落库 |
| 10 | **年度报告** | 年度大数字、12 格月度热力、之最榜单（最远 / 最贵 / 最多等）、准点率统计 | 基于珍藏册记录实时计算 |

### 全局入口

| 入口 | 能力 |
|------|------|
| **语音广播**（右上角） | 铁路广播操作台：看板车次、提示音、播报控制；播放引擎按「端侧离线 → 在线中继 → 系统语音」三级回退 |
| **我的界面 / 账号与数据管理**（右上角头像） | 头像与昵称、等级与称号（创始用户 / 测试达人）、统计区；云端账号登录、零知识加密备份与版本恢复；导入导出与回滚；清理云端及本地示例；版本更新与内测申请；AI 设置；站内消息；关于与致谢 |

---

## 二、四端客户端对照（V6.3.1）

| 项目 | 网页端 | 桌面端 | 安卓端 | iOS 端 |
|---|---|---|---|---|
| 版本 | V6.3.1 | V6.3.1 | V6.3.1（versionCode 628） | V6.3.1 |
| 产物 | `release/TraceDot-V6.3.1.html`（24.1 MB） | Windows NSIS / portable、macOS dmg / zip | `app/jidiandian-6.3.1.apk`（31 MB） | `app/jidiandian-6.3.1.ipa`（18 MB） |
| 系统要求 | 现代浏览器（Chromium / Safari / Firefox） | Windows 10+ x64 / macOS Intel & Apple Silicon | Android 7.0+（minSdk 24） | iOS 16+，iPhone 竖屏 |
| 界面实现 | 原生 HTML / CSS / JS，单文件多模块 iframe | Electron 33 窗口内嵌同一份单文件 HTML | Kotlin + Jetpack Compose（BOM 2025.09.01 / Material 3） | SwiftUI |
| 票面渲染 | Canvas / html2canvas / DOM 模板 | 同网页端 | 内置 WebView 票面渲染器 | 内置 WKWebView 票面渲染器 |
| 本地存储 | IndexedDB + localStorage + 内存三层 | 同网页端 | Room 2.8.1 + DataStore Preferences 1.1.7 | Application Support JSON + UserDefaults |
| 端侧语音 | 浏览器 `speechSynthesis` / 在线中继 | 内置标贝离线语音服务（sherpa-onnx `matcha-icefall-zh-baker`） | sherpa-onnx 离线 TTS（`vits-icefall-zh-aishell3`，约 30 MB 按需下载） | 系统语音 |
| 更新方式 | 直接替换 HTML / 在线访问 | electron-updater + 内容热更新（`release/latest.json`） | 全量 APK 覆盖安装（`app/latest.json`） | IPA 覆盖安装 |
| 云端能力 | 激活校验 / 账号 / 零知识备份 / 站内消息 / 内测申请 | 同左 | 同左 | 同左 |
| 构建方式 | 零构建 | electron-builder（CI：Windows / macOS runners） | Gradle + KSP（`assembleRelease`） | XcodeGen + xcodebuild（CI：macos-latest） |

---

## 三、技术实现要点

### 1. 网页端（单文件应用本体）

- 原生 HTML / CSS / JavaScript，无框架、无构建、无运行时依赖
- 单文件多模块：外壳 + 十个功能模块 + 语音广播；模块载荷 Base64 / gzip 内嵌为 `<script type="text/plain">`，运行时解码注入隐藏 iframe，经 `postMessage` 总线通信
- `JDD_PLUGINS` 注册表统一生成模块表与 `jddBootXxx` 包装；跨模块共享资源抽取去重；大库按需解压 / 下载
- 存储三层：内存缓存 + IndexedDB 主存 + localStorage 镜像（带写入时间戳仲裁，镜像超 1.1 MB 只存轻索引）
- 导出：html2canvas 1.4.1（离屏克隆 + 2x 高清）与 Canvas 原生绘制；水牌 Canvas 逐帧渲染 MP4 / GIF；统一 1.5% 居中裁白边
- 地图：自绘 SVG 中国底图，无第三方地图库；地点解析四级兜底（站名库 → 机场库 → 城市坐标库 → 模糊匹配）
- OCR：本地 PaddleOCR PP-OCRv5/v6（ONNX Runtime Web）+ Tesseract.js 回退；联网引擎 Agnes / OCR.space / 百度可选

### 2. 桌面端（Electron 33）

- Electron 33 + electron-builder 26 + electron-updater 6；`nodeIntegration: false` / `sandbox: true` / `contextIsolation: true`
- 内容热更新：启动时拉取 `release/latest.json` 并热替换单文件 HTML；无边框进度窗 + 任务栏 / Dock 进度
- 内置标贝离线语音服务：`tts_baker.py` 经 PyInstaller 打包（sherpa-onnx + `matcha-icefall-zh-baker`，约 130 MB）

### 3. 安卓端（Kotlin + Jetpack Compose）

- minSdk 24，开启 core library desugaring；包名 `com.jidiandian.app`
- Compose BOM `2025.09.01` / Material 3 / core-ktx `1.17.0` / activity-compose `1.11.0` / lifecycle `2.9.3` / webkit `1.14.0` / core-splashscreen `1.0.1`
- Room `2.8.1`（KSP）+ DataStore Preferences `1.1.7`；sherpa-onnx `v2.0.2` + commons-compress `1.20`（语音模型解压）
- V6.2.3 行程地图整版重做：地图为绝对主角、热力柱状图、最近行程时间轴；V6.3.1「我的」界面精简并重做统计区

### 4. iOS 端（SwiftUI）

- iOS 16+，iPhone 专用、仅竖屏；XcodeGen 生成工程（`project.yml`），无第三方运行时依赖
- SwiftUI 界面 + WKWebView 票面渲染器 + 自绘 SVG 中国地图与钉点
- 票根 / 计划 JSON 存 `Application Support/Jidiandian/`，偏好存 `UserDefaults`；开启 `UIFileSharingEnabled`

### 5. 云端服务（Cloudflare Workers + D1 + R2）

- 账号：客户端 `PBKDF2(密码, "jdd:auth:v1:<email>")` 派生 `authKey`，明文密码不出设备；服务端只存 `HMAC(authKey, AUTH_PEPPER)`；会话 30 天
- 零知识备份：DEK 随机生成、密码派生 KEK 包裹后上传；备份包本地 gzip + AES-GCM 加密；按块 HMAC 指纹内容寻址去重（D1 存加密清单与墓碑，R2 存密文块）；每账号保留最近 3 个版本、单包上限 8 MB
- 激活码：云端换发凭证，管理后台可停用 / 吊销 / 延期 / 改备注；网页 / 桌面 / 安卓 / iOS 统一口径
- 站内消息与内测申请：D1 存储 + Cron 每分钟扫描（超时申请自动通过并发信）

---

## 四、隐私与联网说明（V6.3.1）

**本地优先**：票面、行程、计划、偏好默认只存本机；无统计、埋点、广告或行为追踪 SDK，无后台静默上传。

| 场景 | 触发方式 | 联网目标 | 发送内容 |
|---|---|---|---|
| 激活码校验 | 首次进入应用 | `api.jidiandian.top` | 激活码 + 设备标识；凭证本机缓存，断网时按本机缓存放行 |
| 云端账号与备份 | 用户主动登录 / 开启备份 | `api.jidiandian.top` + R2 | 邮箱、`authKey` 派生值、已加密备份密文；密码与 DEK 明文不出设备 |
| 站内消息 / 内测申请 | 登录后拉取 / 主动提交 | `api.jidiandian.top` | 会话令牌；申请时提交邮箱与设备信息 |
| 铁路查询 | 首次点「同意并进入」 | RailGo 及其开放接口（`railgo.dev` 等） | 查询词（车次 / 车站） |
| 电影海报匹配 | 点击「自动匹配」 | OMDb API、Agnes AI | 影片名（中文片名先经 Agnes 转英文） |
| AI 行程规划 | 点击「开始规划」/ 追问 | Agnes AI（OpenAI 兼容接口） | 需求文本与对话上下文 |
| 联网 OCR | 手动选择联网引擎并确认 | Agnes / OCR.space / 百度 | 票面照片；本地引擎完全离线 |
| 语音广播 | 点击播报 | 端侧离线优先；回退在线中继 / 系统语音 | 广播文本；端侧模型按需下载 |
| 检查更新 | 启动 / 手动检查 | `jidiandian.top`、GitHub Releases | 版本号与平台标识 |
| 资源下载 | 首次使用对应功能 | GitHub Releases / ModelScope 等 | 无用户数据 |

**用户控制**：JSON / CSV / ICS 导入导出、导入前自动快照、一键回滚（可撤销）、删除云端及本地示例并写入删除标记、退出云端账号、删除云端备份版本、清除本机数据。

---

## 五、界面截图索引（网页端 V6.3.1 实拍）

| 文件 | 内容 |
|---|---|
| [hero-16x9.png](screenshots/hero-16x9.png) | 头图（1920×1080） |
| [overview-16x9.png](screenshots/overview-16x9.png) | 十大模块实拍总览（1920×1080） |
| [01-行程地图.png](screenshots/01-行程地图.png) | 行程地图（45 条示例行程已导入） |
| [02-我的旅游计划.png](screenshots/02-我的旅游计划.png) | 我的旅游计划 |
| [03-火车票工坊.png](screenshots/03-火车票工坊.png) | 火车票工坊（南昌 → 北京西 K1020） |
| [04-列车水牌制作.png](screenshots/04-列车水牌制作.png) | 列车水牌制作（北京西 → 上海虹桥） |
| [05-登机牌工坊.png](screenshots/05-登机牌工坊.png) | 登机牌工坊 |
| [06-交通票工坊.png](screenshots/06-交通票工坊.png) | 交通票工坊（上海公交 12 路） |
| [07-影演票工坊.png](screenshots/07-影演票工坊.png) | 影演票工坊（电影票《长安三万里》） |
| [08-珍藏册.png](screenshots/08-珍藏册.png) | 珍藏册时间轴（45 条示例票面） |
| [09-铁路查询.png](screenshots/09-铁路查询.png) | 铁路查询（RailGo · G1 次时刻） |
| [10-年度报告.png](screenshots/10-年度报告.png) | 年度报告 |
| [11-我的界面.png](screenshots/11-我的界面.png) | 我的界面（账号与数据管理） |
| [12-语音广播.png](screenshots/12-语音广播.png) | 语音广播（铁路广播操作台） |

---

## 六、开源与致谢

完整名单（许可证、版本、维护者、许可义务速览）见 [CREDITS.md](../CREDITS.md)。
本项目基于 [MIT + NO CLAUDE License（MITNC-1.0）](../LICENSE) 发布（源码可见，非 OSI 开源）。
