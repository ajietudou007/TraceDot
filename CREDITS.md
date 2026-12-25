# CREDITS · 开源项目、数据源、云服务与开发工具（V6.3.1）

本项目在开发过程中使用、内嵌或参考的第三方项目与资源。所有内嵌组件的许可声明同时保留在应用源码内。
本名单随 **V6.3.1** 更新，覆盖网页端 / 桌面端 / 安卓端 / iOS 端 / 云端服务。

---

## 一、开源项目（内嵌 / 演化 / 参考）

| 项目 | 许可证 | 用途 |
|------|--------|------|
| [12306 火车票票根编辑器](https://github.com/ajietudou007/12306-train-ticket-editor) | MITNC-1.0 | **本项目前身**。迹点点的火车票工坊模块即由其 V6.2.x 内核演化而来（Canvas 绘制管线、六款底图、模块级细节精修、PDF 导入、OCR 等） |
| [pdf.js](https://github.com/mozilla/pdf.js) 3.11.174 | Apache-2.0 | 内嵌于火车票工坊，解析 12306 官方「行程信息提示」PDF（Copyright 2023 Mozilla Foundation） |
| [LZ-String](https://github.com/pieroxy/lz-string) | MIT | 火车票工坊行程数据压缩进 URL，支持携带数据的分享链接与旧格式回退 |
| [html2canvas](https://html2canvas.hertzen.com) 1.4.1 | MIT | 登机牌 / 交通票 / 影演票工坊的票面导出管线（离屏克隆 + 固定 2x 高清）。V4.0.0 起作为跨模块共享资源去重内嵌（Copyright (c) 2022 Niklas von Hertzen） |
| [qrcode-generator](http://www.d-project.com/) | MIT | 登机牌及票面二维码生成（Copyright (c) 2009 Kazuhiko Arase / d-project.com） |
| [bwip-js](https://github.com/metafloor/bwip-js) | MIT | 交通票 / 影演票 / 登机牌的真条码渲染（Code128 / Code39） |
| [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) PP-OCRv5 / PP-OCRv6 | Apache-2.0 | 火车票工坊本地 OCR 高精度 / 超精度引擎：浏览器端 ONNX Runtime Web 推理，模型自 paddle-model-ecology.bj.bcebos.com 按需懒加载并缓存于 IndexedDB |
| [Tesseract.js](https://github.com/naptha/tesseract.js) 5.0.4 | Apache-2.0 | 火车票工坊本地 OCR 轻量引擎（回退档） |
| [ONNX Runtime Web](https://onnxruntime.ai/) | MIT | 本地 OCR 引擎的浏览器端推理运行时（随 PaddleOCR SDK 引入） |
| [RailGo](https://github.com/RailGoApps/RailGo) | MIT | **铁路查询**（V5.2.x 起）内嵌的 UniApp 版中国铁路信息查询工具（[railgo.dev](https://railgo.dev)）：车次时刻 / 正晚点、车站、动车组档案与列车图鉴；原始数据归 12306 及原服务方所有，查询结果仅供参考，请以 12306 官方信息为准 |
| [Lucide](https://lucide.dev/) | ISC | 安卓端原生界面线性图标集（`com.jidiandian.app.ui.icons.Lucide`，车票 / 列车 / 日历 / 设置等自绘路径） |
| Material Symbols（flight 等） | Apache-2.0 | 行程地图航班图标与登机牌预览同款 Material flight 轮廓 |
| [bradtraversy/movieinfo](https://github.com/bradtraversy/movieinfo) | MIT | 电影海报 OMDb 检索实现参考（`?t=片名` 取 Poster，未命中退化 `?s=` 取 Search 首条） |
| ReactBits 风格动效 | 参考 | 外壳侧栏「磁吸聚光 · 扫光 · 流光边框 · 波纹涟漪」动效注入（jdd-fx，V3.0.2 侧栏重构） |
| Wave Grid / 06 SPATIAL CARD 设计稿 | 设计参考 | 珍藏册波浪网格 / 3D 视角展示模式的参考图（V3.3.0 ~ V3.3.2，经像素分析拟合视角方向） |

## 二、AI 与云服务（均需用户明确确认后才联网）

| 服务 | 用途 |
|------|------|
| [Agnes AI](https://api.agnes-ai.cn)（OpenAI 兼容接口） | **Agnes 3.0 Flash / 2.5 Flash**：视觉大模型 OCR（火车票 / 登机牌工坊默认 AI 识别引擎）、中文片名 → 英文片名转换、**AI 旅游计划**大模型接口（可自填 Key） |
| [OMDb API](https://www.omdbapi.com/) | 影演票工坊电影海报自动匹配（仅电影票保留自动匹配；图床 m.media-amazon.com 带 CORS 放行） |
| [OCR.space](https://ocr.space/) | 火车票工坊联网 OCR 备选引擎（免费云识别，Key 仅存本机） |
| [百度智能云 OCR](https://cloud.baidu.com/product/ocr) | 火车票工坊联网 OCR 备选引擎（文字识别标准版，免费 500 次/日，API Key / Secret Key 仅存本机，凭证缓存 30 天） |
| [Cloudflare Workers / D1 / R2](https://workers.cloudflare.com/) | **迹点点云端**（`api.jidiandian.top`）：账号与会话、云端激活码校验、站内消息与内测申请、零知识加密备份（D1 存清单 / 元数据，R2 存密文块） |
| [ModelScope](https://modelscope.cn/) / GitHub Releases | 端侧离线语音模型下载源（桌面端标贝 `matcha-icefall-zh-baker` 约 130 MB；安卓端 `vits-icefall-zh-aishell3` 约 30 MB） |
| [维基百科 zh.wikipedia MediaWiki API](https://zh.wikipedia.org/) | 全国 4A / 5A 旅游景区数据源（`国家5A级旅游景区` / `国家4A级旅游景区` 条目解析，去重后 5463 条 gzip+base64 内联） |
| 12306 官网（www.12306.cn） | 行程 PDF 官方下载入口；车站 / 车次数据参考 |
| 豆瓣 / 携程（you.ctrip.com）/ 大麦（search.damai.cn）/ 必应图片（cn.bing.com） | 影演票工坊海报 / 景区图检索参考链路（提示与降级来源） |

## 三、内置数据集

| 数据 | 规模 | 说明 |
|------|------|------|
| 全球机场数据库（aptdata） | 462KB，IATA 码 + 坐标 | 登机牌工坊联想与行程地图航班弧线；数据日期 2026-09-27；内置优先、与全球库合并去重 |
| 全球航司数据库（airdata） | 459KB，IATA 二字码 | 登机牌工坊航司信息；数据日期 2026-09-28 |
| 全国行政区划与城市坐标库（DISTRICT_DATA） | 333 城市（自带「市」后缀键） | 行程地图城市级定位、影演票城市 / 区县联动 |
| 全国火车站名与坐标库 | 3,267 站 | 火车票智能联想（内置站库精确拼音匹配 + 编辑距离 ≤2 模糊兜底）、行程地图铁路弧线、列车水牌拼音自动生成 |
| 全国地铁线路站点数据（metro-data） | 多城市线路 | 地铁票面与行程地图（IndexedDB `jdd-metro` 坐标缓存） |
| 国家 5A / 4A 旅游景区数据（SCENIC_DATA） | 5463 条（5A 374 + 4A 5089） | 影演票景区模糊联想搜索（gzip+base64 内联 87KB） |
| 影城 / 景区 / 演出场馆 POI 坐标库（VENUE_POS） | V4.0.2 新增 | 票种地点优先使用实际 POI 坐标，避免商圈名称误匹配 |
| 六款 12306 票面底图 | 约 0.5MB（压缩自 4.3MB） | 蓝票 / 蓝纸票 / 蓝磁票 / 红票 / 红纸票 / 红磁票，Base64 内嵌离线可用 |
| 列车水牌模板（V6.3.0 新增） | 车厢水牌 6 套 + 电子水牌 4 套 | 22 种等级配色与自定义等级，中英双语滚动；Canvas 逐帧渲染导出 MP4 / GIF |
| 端侧离线语音模型 | 安卓约 30 MB / 桌面约 130 MB | 安卓 `vits-icefall-zh-aishell3`（按需下载解压）；桌面内置标贝 `matcha-icefall-zh-baker` |

## 四、开发平台与工具

| 工具 | 用途 |
|------|------|
| **Playwright（Chromium headless）** | 功能回归自动化测试与网页端截图（V6.3.1 全部截图均由网页端 + 内置示例文件实拍） |
| **Python 3（标准库）** | 版本快照打包脚本（repack：占位符替换 + gzip + base64 内联与计数断言）、维基百科景区数据抓取清洗、版本间差异比对 |
| **Node.js 22.12+** | 桌面端打包（Electron / electron-builder）、云端服务本地开发与测试（`node --test`） |
| **git + GitHub / GitHub Actions** | 版本管理与开源发布；`release.yml`（windows-latest / macos-latest）构建桌面端产物，`ios-build.yml`（macos-latest）构建 IPA |
| **GitHub Pages** | 官网、应用本体与 APK / IPA 发布（`jidiandian.top`，CNAME） |
| **Cloudflare Wrangler 4** | 云端服务部署（Workers / D1 / R2 / Cron） |
| **Android Studio / Gradle / Kotlin / KSP** | 安卓端原生 Compose 工程构建（minSdk 24） |
| **Xcode / XcodeGen** | iOS 端工程生成与 IPA 归档（iOS 16+） |
| **PyInstaller** | 桌面端内置标贝离线语音服务打包（Windows / macOS） |
| **Clash Verge（系统代理）** | 开发期网络代理（外网资源抓取；网络可达性以 Playwright 实测为准） |
| 目标浏览器 | Chrome / Edge（Chromium）、Safari、Firefox 最新版；夸克 / UC 等移动内核（触控与下载兼容） |

## 五、设计语言

- **铁路信号台**（前身项目 V4.9.2 引入）：火车票工坊整体设计语言，全套自绘图标，明暗双主题
- **V6 纸面质感**（V6.0.0）：克制描边与双色强调；深色模式专项（V6.2.4）压暗珍藏册与地图高亮块
- **冷调时刻表 / Aurora 极光光场**（V2.7.0）：全站统一光场背景，仅 transform 动画、独立合成层
- **青瓷绿主题**（V3.0.4）：全局唯一主题色
- **五步分区标题**（V2.4.5）：绿皮车 × 现代时刻表（等宽编号 + 点线 + 英文小标）
- **统一 UI（album-unified-ui）**：珍藏册与各工坊控制台 / 预览模块的共享样式层（V4.0.0 起跨模块去重）

---

## 六、V6.3.1 完整致谢（按客户端 / 云端分列）

> 本节为 **V6.3.1** 实际使用到的第三方开源项目、开源数据库、字体与运行环境的完整名单。

### 6.1 网页端（单文件应用本体）

| 项目 | 版本 | 许可证 | 用途 |
|------|------|--------|------|
| [pdf.js](https://github.com/mozilla/pdf.js) | 3.11.174 | Apache-2.0 | 火车票工坊 PDF 解析与渲染 |
| [Tesseract.js](https://github.com/naptha/tesseract.js) | 5.0.4 | Apache-2.0 | 本地 OCR 轻量引擎（回退档） |
| [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) | PP-OCRv5 / PP-OCRv6 | Apache-2.0 | 本地 OCR 高精度 / 超精度引擎 |
| [ONNX Runtime Web](https://onnxruntime.ai/) | — | MIT | PaddleOCR 浏览器端推理运行时 |
| [html2canvas](https://html2canvas.hertzen.com) | 1.4.1 | MIT | 登机牌 / 交通票 / 影演票票面导出 |
| [bwip-js](https://github.com/metafloor/bwip-js) | — | MIT | 一维条码（Code128 / Code39） |
| [qrcode-generator](http://www.d-project.com/) | — | MIT | 二维码生成 |
| [LZ-String](https://github.com/pieroxy/lz-string) | — | MIT | 行程数据 URL 压缩 |
| [RailGo](https://github.com/RailGoApps/RailGo) | — | MIT | 铁路查询内嵌页面与开放接口 |

### 6.2 安卓端（V6.x 原生重构）

| 项目 | 版本 | 许可证 | 用途 |
|------|------|--------|------|
| [Kotlin](https://kotlinlang.org/) | 2.x | Apache-2.0 | 开发语言 |
| [Jetpack Compose](https://developer.android.com/jetpack/compose)（BOM） | 2025.09.01 | Apache-2.0 | 原生声明式界面 |
| [Material 3](https://m3.material.io/) | 随 Compose BOM | Apache-2.0 | 组件与主题 |
| [AndroidX Core KTX](https://developer.android.com/jetpack/androidx) | 1.17.0 | Apache-2.0 | 基础组件 |
| [AndroidX Activity Compose](https://developer.android.com/jetpack/androidx) | 1.11.0 | Apache-2.0 | Compose 宿主 Activity |
| [AndroidX Lifecycle](https://developer.android.com/jetpack/androidx) | 2.9.3 | Apache-2.0 | 生命周期与状态 |
| [AndroidX WebKit](https://developer.android.com/jetpack/androidx) | 1.14.0 | Apache-2.0 | WebView 票面渲染器 |
| [Core SplashScreen](https://developer.android.com/jetpack/androidx) | 1.0.1 | Apache-2.0 | 启动页 |
| [Room](https://developer.android.com/jetpack/androidx/releases/room) | 2.8.1 | Apache-2.0 | 本地数据库（KSP 注解处理） |
| [DataStore Preferences](https://developer.android.com/jetpack/androidx/releases/datastore) | 1.1.7 | Apache-2.0 | 本机偏好存储 |
| [KSP](https://github.com/google/ksp) | 随 Kotlin | Apache-2.0 | Room 编译期代码生成 |
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) | v2.0.2 | Apache-2.0 | 端侧离线语音合成（`vits-icefall-zh-aishell3` 模型） |
| [Apache Commons Compress](https://commons.apache.org/proper/commons-compress/) | 1.20 | Apache-2.0 | 语音模型 `.tar.bz2` 解压 |
| [kotlinx.coroutines](https://github.com/Kotlin/kotlinx.coroutines) | 随 Kotlin | Apache-2.0 | 异步与并发 |
| [Lucide](https://lucide.dev/) | — | ISC | 界面线性图标（自绘路径移植） |

### 6.3 iOS 端（SwiftUI）

| 项目 | 许可证 | 用途 |
|------|--------|------|
| SwiftUI / UIKit / WebKit（WKWebView）/ Foundation / PhotosUI | Apple SDK（随 iOS 分发） | 原生界面、票面渲染、数据存储与选图 |
| [XcodeGen](https://github.com/yonaskolb/XcodeGen) | MIT | 由 `project.yml` 生成 Xcode 工程（构建工具，不随包分发） |

### 6.4 桌面端（Electron）

| 项目 | 版本 | 许可证 | 用途 |
|------|------|--------|------|
| [Electron](https://www.electronjs.org/) | 33.x | MIT | 原生窗口容器（Chromium + Node.js） |
| [electron-builder](https://www.electron.build/) | 26.15.x | MIT | Windows NSIS / portable、macOS dmg / zip 打包 |
| [electron-updater](https://github.com/electron-userland/electron-builder) | 6.6.x | MIT | 自动更新 |
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)（Python） | — | Apache-2.0 | 内置标贝离线语音服务推理 |
| [PyInstaller](https://pyinstaller.org/) | — | GPL-2.0（含 bootloader 例外） | 将语音服务打包为独立可执行文件 |
| 标贝离线语音模型 `matcha-icefall-zh-baker` | — | sherpa-onnx 开源示例模型（语音数据来自标贝开放平台） | 桌面端中文离线播报 |

### 6.5 云端服务

| 项目 | 许可证 / 条款 | 用途 |
|------|---------------|------|
| [Cloudflare Workers](https://workers.cloudflare.com/) | Cloudflare 服务条款 | API 运行时（`api.jidiandian.top`） |
| [Cloudflare D1](https://developers.cloudflare.com/d1/) | Cloudflare 服务条款 | 账号、会话、激活码、备份元数据、站内消息、限流 |
| [Cloudflare R2](https://developers.cloudflare.com/r2/) | Cloudflare 服务条款 | 零知识加密备份密文块（内容寻址去重） |
| [Wrangler](https://developers.cloudflare.com/workers/wrangler/) | MIT | 本地开发与部署 CLI |
| WebCrypto API（PBKDF2 / AES-GCM / HMAC） | W3C 标准（随浏览器 / 系统提供） | 客户端密钥派生与备份加密 |

### 6.6 开源数据库与字体

| 数据 / 字体 | 许可证 | 用途 | 维护者 / 贡献者 |
|------|--------|------|-----------------|
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | ODbL 1.0 | 车站坐标主源（STATION_XY，2,870 / 3,267 站，约 87.8%） | © OpenStreetMap contributors |
| [China-Railway-Station-Database](https://github.com/undef-i/China-Railway-Station-Database) | CC0-1.0 | 车站坐标补缺（394 / 3,267 站，约 12.1%） | undef-i |
| [OurAirports](https://ourairports.com/data/) | Unlicense | 机场坐标数据源（JDD_APT_XY，airports.csv） | David Megginson |
| 维基百科 4A / 5A 景区数据 | CC BY-SA | 全国 4A / 5A 旅游景区数据源（5463 条内联） | 维基百科贡献者 |
| [MiSans（小米兰亭）](https://hyperos.mi.com/font/) | 《MiSans 字体知识产权许可协议》 | 全站显示字体；本项目内嵌其子集（GB2312 + ASCII，400 / 600） | 小米主导，联合蒙纳（Monotype）、汉仪（Hanyi）制作 |
| PingFang SC（Apple）、Microsoft YaHei（Microsoft）、sans-serif | 系统字体 | MiSans 未覆盖时的回退，随操作系统分发，无需署名 | — |

### 6.7 许可义务速览（V6.3.1）

| 组件 | 许可 | 本项目义务 |
|------|------|------------|
| pdf.js / Tesseract.js / PaddleOCR / ONNX Runtime Web / bwip-js / html2canvas / qrcode-generator / LZ-String / RailGo / Electron / electron-builder / electron-updater / Jetpack Compose / Material 3 / AndroidX / Room / DataStore / KSP / sherpa-onnx / commons-compress / kotlinx.coroutines / XcodeGen / Wrangler | Apache-2.0 / MIT | 保留版权与许可声明 |
| Lucide | ISC | 保留版权与许可声明 |
| PyInstaller | GPL-2.0（含 bootloader 例外） | 仅作构建工具；产物为独立可执行文件，不构成衍生作品 |
| OpenStreetMap | ODbL 1.0 | 署名 © OpenStreetMap contributors；分发含本表的修改版需以 ODbL 共享该数据库部分 |
| China-Railway-Station-Database | CC0-1.0 | 零义务 |
| OurAirports | Unlicense | 零义务 |
| 维基百科景区数据 | CC BY-SA | 署名来源 |
| MiSans | MiSans 字体知识产权许可协议 | 注明使用了 MiSans 字体 |
| Cloudflare Workers / D1 / R2 | 服务条款 | 按 Cloudflare 条款使用 |

---

## 七、安卓端运行环境（V6.x 原生重构）

> 安卓底包（`com.jidiandian.app`）自 V6.x 起为 **Kotlin + Jetpack Compose 原生客户端**，界面、存储与语音均为原生实现；票面由内置 WebView 渲染器出图。
> 历史说明：V5.3.0 – V5.x 曾以 Capacitor 8 作为 WebView 原生壳；V6 起已原生重写，**Capacitor 不再随包分发**。

### 7.1 直接依赖

见 6.2 表（Compose BOM 2025.09.01、Room 2.8.1、DataStore 1.1.7、sherpa-onnx v2.0.2、commons-compress 1.20 等）。

### 7.2 本项目自研原生能力（无第三方依赖）

| 能力 | 说明 |
|------|------|
| 票面渲染器 | 内置 WebView 加载本地票面模板，与网页端同一套票面样式 |
| 地图 | 自绘 SVG / Canvas 中国底图与钉点、热力柱状图、最近行程时间轴 |
| 端侧语音 | `LocalTtsEngine`：sherpa-onnx + `vits-icefall-zh-aishell3`，首次使用按需下载并由 commons-compress 解压；低内存设备自动回退在线中继 / 系统语音 |

---

## 八、iOS 端运行环境（V6.3.1）

| 组件 | 许可证 | 用途 |
|------|--------|------|
| SwiftUI / UIKit / WebKit / Foundation / PhotosUI | Apple SDK（随 iOS 分发） | 原生界面、票面 WKWebView 渲染、JSON 存储与选图 |
| XcodeGen | MIT | 构建期生成 Xcode 工程（不随包分发） |

无第三方运行时依赖。

---

## 九、桌面端运行环境（V6.3.1）

| 组件 | 许可证 | 用途 |
|------|--------|------|
| Electron 33 | MIT | 原生窗口与内容热更新 |
| electron-builder 26 / electron-updater 6 | MIT | 安装包制作与自动更新 |
| sherpa-onnx + PyInstaller | Apache-2.0 / GPL-2.0（含例外） | 内置标贝离线语音服务（`tts_baker_service`） |
| 标贝 `matcha-icefall-zh-baker` 模型 | sherpa-onnx 开源示例模型 | 离线中文语音播报 |
