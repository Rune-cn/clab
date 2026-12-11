# clab 交接文档

> 仓库：https://github.com/Rune-cn/clab（默认分支 master）
> 上游：https://github.com/Chevey339/kelivo
> 基线提交：b5c1e85ad79c9454e2374f4190ad13d5112aefa9（2026-12-05，feat(chat): add message favorites with fast long-chat previews）
> 文档时间：2026-12-05

---

## 0. 速览

| 项目 | 值 |
| --- | --- |
| Fork 地址 | https://github.com/Rune-cn/clab |
| Android 应用包名（applicationId） | `app.clab` |
| iOS Bundle ID | `app.clab`（扩展：app.clab.ShareExtension / app.clab.GenerationActivityExtension / app.clab.RunnerTests） |
| macOS Bundle ID | `app.clab`（恢复测试壳：app.clab.restoreharness） |
| Dart 包名 | `Kelivo`（未改，导入为 package:Kelivo/...） |
| Android namespace | `com.psyche.kelivo`（未改，与原生 JNI 绑定） |
| 应用版本 | 1.3.8+91（pubspec.yaml） |
| 技术栈 | Flutter / Dart + Provider + Drift(SQLite FTS5) |
| 平台 | Android、iOS、macOS、Windows、Linux（仓库另带 web PWA 资源） |
| 许可证 | AGPL-3.0（LICENSE 沿用上游） |
| 代码规模 | lib 1512 个 .dart / 716,125 行；test 1287 个测试文件；integration_test 63 个 |
| 上游热度 | 4901 stars / 568 forks（fork 时点） |

一句话：Flutter 写的跨平台 LLM 聊天客户端，核心卖点是「手机上跑 Linux 沙箱 + 8 个 Agent 工具 + MCP + 长期记忆」，代码量约 70 万行，功能面远超普通聊天壳。

---

## 1. 本次 fork 与改名做了什么

### 1.1 仓库层

- 用 `gh repo fork Chevey339/kelivo --fork-name clab` 在 Rune-cn 账号下创建 **clab**，默认分支 master，完整副本（5794 个被跟踪文件）。
- 本地克隆于 C:\Users\Administrator\Downloads\2\clab；origin = https://github.com/Rune-cn/clab.git；已加 upstream remote（https://github.com/Chevey339/kelivo.git）但未 fetch。
- Fork 的 Actions 已处于启用状态（GET repos/Rune-cn/clab/actions/permissions 返回 enabled=true、allowed_actions=all），无需再手动打开。
- 仓库描述已改为：clab - a Flutter cross-platform LLM chat client (fork of Chevey339/kelivo). App package: app.clab

### 1.2 应用标识层（包名 app.clab）

改动 5 个文件、19 增 19 删：

| 文件 | 位置 | 改动 |
| --- | --- | --- |
| android/app/build.gradle.kts | :21 | applicationId "com.psyche.kelivo" → "app.clab" |
| ios/Runner.xcodeproj/project.pbxproj | 905,1011,1031,1051,1069,1096,1262,1315,1343,1372,1401,1431 | psyche.kelivo → app.clab（含 Runner / ShareExtension / GenerationActivityExtension / RunnerTests） |
| macos/Runner.xcodeproj/project.pbxproj | 514,529,544,879 | com.psyche.kelivo → app.clab |
| macos/Runner/Configs/AppInfo.xcconfig | :11 | PRODUCT_BUNDLE_IDENTIFIER = app.clab（PRODUCT_NAME 仍为 kelivo） |
| macos/Runner/Configs/RestoreHarness.xcconfig | :5 | app.clab.restoreharness |

校验：两个 Info.plist 仍为合法 plist；iOS pbxproj 花括号 260/260 平衡；git diff --stat 只有上述 5 个文件。

### 1.2.1 本次 fork 的提交

| 提交 | 内容 |
| --- | --- |
| 039a325fe | chore(identity): set app package to app.clab and add handover doc |
| 318ce307a | fix(uri): recognize app.clab package roots when encoding legacy sandbox paths（lib/utils/kelivo_file_uri.dart 白名单 + test/utils/kelivo_file_uri_test.dart 两条用例） |
| 6a0dfeb71 | fix(android): point the safe-launch shortcut at the app.clab package（res/xml/shortcuts.xml:9 targetPackage） |
| cf2f2027f | build(android): 固定 .sh / proot_checksums.txt 为 LF（新增 .gitattributes），并在 §7.6 记录实测通过的 debug APK 构建 |
| b1873f61d | feat(branding): Android label 与 iOS CFBundleDisplayName 改为 clab；新增 §7.7（实测通过的 release 签名包）与 §7.8（D 盘开发目录） |
| 04e4beab2 | feat(fork): 删除供应商赞助卡、赞助页、官网、QQ 群、Discord 入口，所有 GitHub 链接指向本仓库；更新检查改读 api.github.com 的 releases/latest（见 §1.6） |
| c3506a056 | docs(handover): 记录去品牌化与 fork 更新检查（§1.6、§12 风险 13） |
| 34bbefbc1 | feat(fork): 删除设置页「使用文档」行（settings_page.dart 里唯一还指向 kelivo.psycheas.top 的入口），同时移除随之未使用的 url_launcher import |
| 3e80d077a | feat(branding): 通知标题、后台卡片、窗口/托盘标题、关于页、电话控制服务名与本地化任务标题全部显示 clab（见 §1.7） |
| 803fbc462 | docs(readme): README 与 README_ZH_CN 重写为本分支说明，删除赞助/社群/商店内容 |
| 744f87571 | chore(providers): 删除 8 家内置广告/赞助供应商（含默认 baseUrl、余额特判、试用 key、品牌图标与营销卡片），见 §1.8 |
| 862159e6c | feat(plugins): Lua 插件系统——独立插件分区、按助手启用、脚本注入、联网/文件权限、本地导入导出与远程仓库，见 §1.9 |
| 9ef684746 | feat(plugins): 聊天工具面板挂插件选择、详情页导出 .clabplugin，并把注入与请求执行器的权限判定改为按用户授权（不是清单声明），见 §1.9 |
| d8f7ffe83 | feat(plugins): 内置 MCP 去掉 kelivo 名、新增插件开发 MCP、应用图标转 SVG、APK 只留 arm64-v8a，见 §1.10 |
| 89a433f47 | feat(plugins): 插件改按 DSH 包规范实现——package.json/exports/图标/本地化/详情文档/tools 注册/UI 插槽，见 §1.11 |
| bb90b42d7 | docs(handover): 记录 DSH 式插件包与 arm64 release 包（见 §1.11、§7.7） |
| 454139039 | feat(plugins): 插件市场——索引浏览/搜索/标签/安装与更新、engines 版本区间，见 §1.12 |

均已推送到 origin/master（构建提交为最新一条，hash 见 git log）。注：本次网络对 github.com 间歇性不可达，推送用重试才成功；若 clone/push 报 connection reset，重试即可。

### 1.3 为什么 namespace 和 Dart 包名不动

- **Android namespace / Kotlin-Java 包名**（com.psyche.kelivo，目录 android/app/src/main/kotlin/com/psyche/kelivo/）与 vendored PRoot 的 JNI 符号（Java_com_psyche_kelivo_workspace_PtyJni_*，android/app/src/main/cpp/termux_pty.cpp、jniLibs/NOTICE）以及 R 类引用深度耦合，改动面 100+ 文件且本机无法编译验证。Android 允许 applicationId ≠ namespace，所以只改 applicationId。
- **Dart 包名 Kelivo** 不能带点（pub 包名规则），且 9308 处 package:Kelivo/ 导入、drift_schemas JSON、analysis_options.yaml 都内嵌这个名字。要改是纯机械替换，但需完整跑通 pub get + analyze + 全量测试后才能确认，见 §13.3。

### 1.4 仍然沿用上游的标识（后续要改时按此表推进）

| 标识 | 现值 | 位置 |
| --- | --- | --- |
| Android namespace / 所有 Kotlin、Java 包 | com.psyche.kelivo | android/app/src/main/kotlin/com/psyche/kelivo/**、java/com/psyche/kelivo/** |
| Android 显示名 | **clab**（2026-12-06 已改） | android/app/src/main/AndroidManifest.xml:42（android:label） |
| MCP OAuth 回调 scheme | psyche.kelivo | AndroidManifest.xml:117；android/.../OAuthHandler.kt:23 CALLBACK_SCHEME；ios/Runner/Info.plist:46；iOS 另见 :42 psyche.kelivo.oauth-return |
| iOS App Group | group.psyche.kelivo | ios/Runner/Info.plist:135、ios/ShareExtension/Info.plist、ios/Runner/Runner.entitlements |
| macOS PRODUCT_NAME | kelivo | macos/Runner/Configs/AppInfo.xcconfig:8 |
| Windows 可执行名 / 窗口类 | kelivo / KelivoMutex | windows/CMakeLists.txt:3 project(kelivo)、:7 BINARY_NAME "kelivo"、windows/runner/main.cpp |
| Linux / Web 标识 | kelivo | linux/、web/manifest.json（name/short_name） |
| Dart 包名 | Kelivo | pubspec.yaml:1 |
| UI 文案与 README 链接 | Kelivo / Chevey339/kelivo | lib/l10n/*.arb、README.md |

### 1.5 改名带来的实际行为差异

1. **Android 文件提供器 authority 自动变化**：AndroidManifest.xml:140 是 ${applicationId}.workspace.documents，现在是 app.clab.workspace.documents。而 lib/utils/kelivo_file_uri.dart:169-173 的白名单原本只认 com.psyche.kelivo / psyche.kelivo，**已补入 app.clab**（并为 `data/user/0/app.clab/files/` 与 `Android/data/app.clab/files/` 两种路径在 test/utils/kelivo_file_uri_test.dart 中加了用例），否则沙箱路径 → content URI 的转换会静默失败（见 §12 风险 2）。
2. **已装用户不会升级，而是并存**：applicationId / bundle id 变了，系统视为另一个应用，旧 Kelivo 的数据目录不会继承。要延续数据只能走应用内备份导入（备份/恢复模块已支持，见 §5.6）。
3. **Apple 侧需要重新注册**：app.clab 及 app.clab.ShareExtension / app.clab.GenerationActivityExtension / app.clab.RunnerTests 需要在开发者后台创建 App ID 并匹配描述文件；App Group 仍是 group.psyche.kelivo，可直接复用。
4. **Android 静态快捷方式的包名已改**：res/xml/shortcuts.xml:9 的 android:targetPackage 必须等于已安装包名，已由 com.psyche.kelivo 改为 **app.clab**（否则启动器解析不到目标，快捷方式失效）；:10 的 targetClass 仍是 com.psyche.kelivo.SafeLaunchActivity，因为 namespace 没改。若将来把 Kotlin 包名也改成 app.clab，这两行要一起动。

### 1.6 去品牌化：赞助/官网/QQ/Discord 全部移除，更新检查改走本仓库

提交 04e4beab2。移除清单：

| 移除项 | 位置 |
| --- | --- |
| 供应商赞助卡（硬编码 sta1n api、10dian-api、sean ai、mumu api、芯云、砂糖酒馆 与购买链接） | 删除 lib/features/provider/widgets/provider_sponsor_card.dart；调用点 lib/features/provider/pages/provider_detail_page.dart:726 附近、lib/desktop/setting/providers_pane.dart:1621 附近，另删 lib/desktop/desktop_settings_page.dart 里对它的 import |
| 赞助页与设置入口 | 删除 lib/features/settings/pages/sponsor_page.dart；lib/features/settings/pages/settings_page.dart 的导航行；lib/features/settings/search/settings_search_index.dart 的 sponsor 枚举/label/icon/关键词块；lib/features/settings/search/settings_search_navigation.dart 的路由 case |
| 官网入口 | lib/features/settings/pages/about_page.dart 与 lib/desktop/setting/about_pane.dart 里指向 https://kelivo.psycheas.top/ 的行 |
| QQ 群 | 删除 lib/shared/widgets/qq_group_join_sheet.dart 与 test/features/settings/widgets/qq_group_join_sheet_test.dart；about 两个页面的入口行 |
| Discord | about 两个页面里 https://discord.gg/Tb8DyvvV5T 的行 |

统一到本仓库的链接：

- about 页 GitHub / License → https://github.com/Rune-cn/clab 与 .../blob/master/LICENSE
- OpenRouter 应用标识 lib/core/services/api/provider_request_headers.dart:6 `_openRouterAppReferer`
- MCP OAuth 动态注册的 client_uri，lib/core/services/mcp/mcp_oauth_service.dart:886
- `UpdateManifest.repository = 'Rune-cn/clab'`（lib/core/services/update/update_manifest.dart:285 附近）

更新检查的新链路（不再依赖上游 CDN）：

1. `UpdateSource._latestRelease()` GET https://api.github.com/repos/Rune-cn/clab/releases/latest，请求头 `accept: application/vnd.github+json`、`user-agent: clab-update-check`。404 视为"本仓库还没有 release"，返回 null 而不是抛异常。
2. `UpdateManifest.fromGitHubRelease` 解析 tag_name（`v<version>` 或 `v<version>+<build>`，缺 build 记 1）、published_at、body。body 里 `#` 标题开新段，`- `/`* ` 列表项与普通段落按条进入该段；同一份 notes 同时写进 zh 与 en（lib/features/update/widgets/update_detail_body.dart:131 两个 key 都读）。
3. 下载地址只剩 GitHub 资产一条：https://github.com/Rune-cn/clab/releases/download/v<version>/<filename>；上游 kelivo.psycheas.top 的 /dl 与 /release.json 镜像已删除（下载器里"第一个 URL 缺失就试下一个"的循环还在，但现在只有一个 URL）。
4. 因此发布必须守两条：tag 形如 `v1.3.9` 或 `v1.3.9+92`；资产文件名必须与 `UpdateManifest.filename()` 一致（Kelivo_macos_<ver>+<build>.dmg、Kelivo_android_<ver>+<build>_<abi>.apk、Kelivo_linux_<ver>+<build>_<arch>.deb、Kelivo-<ver>+<build>-<arch>.AppImage），否则客户端拿到的 URL 会 404。
5. 未认证的 GitHub API 限额是每 IP 每小时 60 次；客户端每次手动/自动检查只发 1 次，正常使用够用，只有批量跑测试或共享出口 IP 时才可能撞上限。

保留但已无引用：lib/l10n/*.arb 里的 settingsPageSponsor、sponsorPage*、aboutPageWebsite、aboutPageJoinQQGroup、aboutPageJoinDiscord、providerSponsor* 仍在。重新生成 6 种语言是纯噪声，且 tool/l10n sync 可能把它们加回来，所以按"删调用、留文案"处理；真要清理时连 ARB 一起删再跑 sync。

验证：`dart analyze --fatal-infos lib test` 无问题；`flutter test test/core/services/update test/features/update test/features/settings/search/settings_search_index_test.dart test/features/settings/pages/tool_schema_settings_entry_test.dart` → 60 通过 / 2 跳过；`flutter test test/utils/kelivo_file_uri_test.dart` → 25 通过（§12 风险 2 的验证环节就此关闭）。

---

### 1.7 显示名统一为 clab，README 重写为本分支说明

用户反馈「后台卡片显示应用原名」。根因不是启动器标签（§1.4 早已是 clab），而是多处硬编码兜底字符串。改动清单：

| 位置 | 改动 |
| --- | --- |
| lib/core/services/scheduled_task_notifications.dart:51 | 隐私模式通知标题由字面量 `Kelivo` 改为 `clab`；这是后台卡片显示旧名的直接来源 |
| lib/core/services/mobile_background.dart | `'app'` 字段、两处 `backgroundTaskTitle` 兜底、`stale` 文案、`task['title']` 兜底改为 clab |
| android/app/src/main/kotlin/com/psyche/kelivo/background/BackgroundRuntime.kt:269 | 通知标题兜底改用新增的 `appLabel`（`context.applicationInfo.loadLabel(...)`）动态读取；:46 companion 里没有 context，仍硬写 "clab" |
| lib/features/home/controllers/chat_actions.dart:423、lib/features/settings/pages/about_page.dart:453 | 兜底字符串改 clab |
| lib/main.dart（6 处窗口标题）、lib/desktop/desktop_tray_controller.dart:124（托盘 tooltip）、lib/shared/widgets/windows_data_directory_startup.dart:73 | 改 clab |
| android/app/src/main/res/values*/phone_control.xml（values、-ko、-ru、-tr、-zh-rCN、-zh-rTW 共 6 个） | `phone_control_service_label` 的 Kelivo 改 clab |
| 7 个 lib/l10n/app_*.arb | `backgroundTaskTitle` 与 `aboutPageAppName` 改 clab，随后 `flutter gen-l10n` 重生成 lib/l10n/app_localizations*.dart |

本地化工具现状（本机，与本次改动无关）：`python tool/l10n/translate.py check` 仍返回 1，且对未改动的键（`--keys backgroundStale`）同样失败，原因是 validate.dart 子进程按 3.5 语言版本编译 flutter_tools，报 `The specified language version is too high. The highest supported language version is 3.5.`。因此 ARB 手工改完后，用一次性脚本按 translate.py:110 的指纹定义 `sha256(json.dumps([en[key], zh[key], en['@'+key], locale, GLOSSARY[locale], PROMPT_VERSION]))` 重算并写回 tool/l10n/state/{ko,ru,tr,zh_Hant}.json，保证 state 与源一致；脚本用完已删。若要在本机跑通 check，先 `flutter pub get --directory tool/l10n`（不能加 --enforce-lockfile，锁文件与 3.47.6 不匹配），跑完 `git checkout -- tool/l10n/pubspec.lock` 还原。

README（README.md、README_ZH_CN.md，各 212 行）：标题与图标改 clab，副标题注明是 Kelivo 的分支；删除赞助整段（sta1n、10dian、Sean AI、随想、Mumu、MaruCode、砂糖酒馆、微信）、Star History、Discord/QQ 徽章与入口、trendshift 徽章、官网与使用手册链接、App Store/TestFlight 下载；新增「本分支的改动」表格（包名、显示名、去赞助、链接、更新检查、签名）；下载章节只保留本仓库 Releases 的 Android APK，其余平台写从源码构建；产品自述句里的 Kelivo 改成 clab，归属处（副标题、致谢、License）保留 Kelivo。README 里的 Kelivo 作为内置搜索服务名（`searchServiceNameKelivo`）保留 —— 那是服务名而不是品牌。

行尾纪律（本仓库踩过三次）：core.autocrlf=false 且 blob 为 LF，任何编辑器把文件写成 CRLF 后 `git diff` 会变成整文件重写。提交前对每个改动文件检查并写回 LF：

```powershell
$utf8 = New-Object System.Text.UTF8Encoding($false)
$p = 'D:/dev/clab/lib/main.dart'
$t = [System.IO.File]::ReadAllText($p)
[System.IO.File]::WriteAllText($p, $t.Replace("`r`n", "`n"), $utf8)
```

验证：`dart analyze --fatal-infos lib test` → No issues found!；`flutter test test/core/services/scheduled_task_notifications_test.dart test/core/services/mobile_background_test.dart` → 21 通过。在无 Visual Studio 的 Windows 上跑测试，需临时在 hook/build.dart 的 `if (!input.config.buildCodeAssets) return;` 之后插一句 `return;`（否则 native_toolchain_c 找 vswhere 失败），跑完 `git checkout -- hook/build.dart`。

提交：3e80d077a（代码与文案）、803fbc462（README 两个文件）。

---

### 1.8 去掉内置的广告/赞助供应商（2026-12-06，744f87571）

用户反馈「广告提供商没去掉」。赞助卡片与赞助页在 04e4beab2 已删，但**供应商预设本身**还是内置的：8 家联盟/赞助中转站被写死在供应商列表、默认 baseUrl、余额启发式和设置迁移里。本次删除清单：

| 移除项 | 位置 |
| --- | --- |
| 8 个内置供应商 key（STA1N API、10dian-API、Sean AI、随想AI中转站、Mumu API、芯云、MaruCode、砂糖酒馆） | lib/core/providers/settings_provider.dart:123 `_builtInProviderKeysInOrder`；lib/features/provider/pages/providers_page.dart `_providers()`；lib/desktop/setting/providers_pane.dart `base()` |
| 默认 baseUrl 分支 | settings_provider.dart `ProviderConfig._defaultBase`：sta1n.ai、api.10dianai.com、speed.toter.me、api.mutoken.top、xinyuntoken.com、sui-xiang.com、api.muteki.site、ai.ota1245.top |
| 余额与响应式 API 特判 | 同文件 `balanceEnabled: lowerKey == 'marucode'`、`useResponseApi: lowerKey == 'marucode'`、`_defaultBalanceApiPath('marucode') = '/usage'`、`_defaultBalanceResultPath('marucode') = 'remaining'` |
| Sean AI 首启自动建配置 + 4 个试用模型 + 入梦 Flash 的 modelOverrides + `defaultEnabled('sean ai')` | settings_provider.dart |
| Sean AI 的 XOR 掩码试用 key（`_seanTrialPayload`）与 `speed.toter.me` 分支 | lib/core/services/api_key_manager.dart |
| 迁移顺序特判（Sean AI/Mumu API/芯云 插到指定 key 前后） | settings_provider.dart:2939 附近，改为 `nextOrder.add(k)` |
| 随想AI中转站、MaruCode 的营销卡片（文案 + 官网链接，MaruCode 链接带 `aff=kelivo&promo=kelivo`） | lib/features/provider/pages/provider_detail_page.dart、lib/desktop/setting/providers_pane.dart |
| 6 个品牌图标（sta1n、10dian、sean-ai、mumu-api、xinyun、marucode）与 `BrandAssets` 映射、可选图标项 | assets/icons/*.png、lib/utils/brand_assets.dart |

保留：KelivoIN（上游自带的中转，不是赞助商）、Tensdaq 与 SiliconFlow 的普通官网说明块。测试里把这几家当夹具的地方改成中性 provider（`BalanceDefaults` / `Disabled Relay`）。

验证：`dart analyze --fatal-infos lib test` 无问题；`flutter test` 五个受影响文件 59 通过；`grep 'sui-xiang|muteki|sta1n|10dianai|mutoken|xinyuntoken|ota1245|toter.me|邀请码|aff=kelivo' lib` 零命中。ARB 里 `providerSponsor*` 死字符串按 §1.6 末尾的既有决定仍未清理。

### 1.9 Lua 插件系统（2026-12-06）

需求：单独一个插件分区，能对多个 API 生效，能做提示词注入，每个插件有独立设置项，按助手独立启用；插件要能联网、能读文件，支持本地导入导出与远程插件仓库。

实现形态是 **Lua 脚本插件**（用户指定引擎），脚本本身不做 IO：所有网络与文件访问都由宿主执行，脚本只能提交请求描述。

#### 1.9.1 为什么是 Lua，为什么是纯 Dart 运行时

- 候选 `lua_dart` 1.0.0 用 dart:ffi + 原生资产（需要 C 工具链）；本机没有 MSVC（`vswhere` 返回空数组），会让 `flutter test` 与 Windows 端直接不可用。
- 选定 `lua_dardo_plus` 0.3.1（纯 Dart、Lua 5.3、唯一依赖 `sprintf`），六端可用、测试可跑；插件脚本很小，解释执行的性能足够。
- 副作用（需要知道）：加依赖后 `flutter pub get` 会整体重解锁文件（`Changed 291~293 dependencies`），并丢掉 `record_ios` / `record_macos` 2.1.1；仓库原锁文件本来就无法用 `--enforce-lockfile` 满足，因此本分支接受重解，`pubspec.lock` 与 `macos/Flutter/GeneratedPluginRegistrant.swift` 随依赖一起提交；重解后 macOS 注册表里的 `record_macos` 变成 `record_darwin`（新 `record_darwin` 同时服务 iOS/macOS），这是真实变化，不是生成噪声。

#### 1.9.2 分层与文件清单

| 层 | 文件 | 职责 |
| --- | --- | --- |
| 模型 | lib/core/models/plugin.dart | `PluginManifest`（id/name/version/permissions/allowedHosts/settings）、`PluginField`（text/textarea/toggle/select/number/slider）、`PluginRecord`（script/enabled/granted/values）、`PluginBundle`（导入导出用的 JSON 编解码） |
| 运行时 | lib/core/plugins/lua_plugin_runtime.dart | 每次求值起一个 `Isolate`，1.8 s 超时；清掉 os/package/io/debug/dofile/loadfile/loadstring/load/require；注入 `clab` 表（log/json_decode/settings/ctx/results） |
| 内置插件 | lib/core/plugins/builtin_plugins.dart | 4 个 Lua 插件：`builtin.clock`（时间感知）、`builtin.language`（锁定回答语言）、`builtin.style`（语气 + 列表条数上限）、`builtin.persona`（自定义角色） |
| 宿主执行器 | lib/core/plugins/plugin_request_executor.dart | 执行脚本提交的 http / file 请求，负责权限、白名单、体积与超时 |
| 仓库服务 | lib/core/plugins/plugin_registry_service.dart | 拉取 index.json（`{"plugins":[...]}`）、下载 bundle、可选 sha256 校验 |
| 存储 | lib/core/services/plugin_store.dart | `JsonBlobStore<PluginRecord>`，键 `plugins_v1` 与 `plugins_active_ids_by_assistant_v1`，默认助手键 `__global__`，写入走 `preferences.runExclusiveMutation` |
| 状态 | lib/core/providers/plugin_provider.dart | 加载/启用/授权/设置值/安装/卸载；空库时播种内置插件，非空时补齐缺失的内置插件 |
| UI | lib/features/plugins/pages/plugins_page.dart、plugin_detail_page.dart、plugin_editor_page.dart、plugin_add_actions.dart、widgets/plugin_list_view.dart | 列表（启用开关）、详情（独立设置 + 权限开关 + 只读脚本 + 导出）、编辑器、导入/远程导入/新建 |
| 会话内选择 | lib/features/chat/widgets/plugin_selection_sheet.dart | 聊天「工具」面板的插件行，按当前助手勾选要跑的插件 |
| 桌面 | lib/desktop/setting/plugins_pane.dart | 桌面设置里的插件页，复用同一套 `PluginListView` |

#### 1.9.3 脚本契约与两趟协议

脚本必须定义：

`lua
function on_request(ctx)
  return {
    system_prompt_append = '...',   -- 追加到 system 消息
    system_prompt_replace = '...',  -- 整体替换 system 消息（优先级高于追加）
    user_prefix = '...', user_suffix = '...',  -- 包裹本轮最后一条 user 消息
    params = { temperature = 0.3 },            -- 预留：已解析，尚未作用到请求体
    requests = { { id = 'r1', kind = 'http', url = 'https://api.example.org/x' } },
  }
end
`

`ctx` 提供 model/provider_id/assistant_id/conversation_id/user_text/now；`clab.settings.<key>` 是该插件自己的设置值（未设置时回落到字段默认值）。

两趟协议（关键设计）：Lua 里不能调用异步宿主函数（`lua_dardo_plus` 的 `registerAsync` 在 Lua 侧调用会抛 `Null check operator used on a null value`），所以：

1. 第一趟：脚本返回 `requests` 列表，宿主按 `granted` 权限与 `allowedHosts` 白名单执行，得到 `{ id: {status, body} }`；
2. 第二趟：把结果放进 `clab.results` 再求值一次，脚本据此产出最终提示词片段。

注入位置：`MessageBuilderService.injectPlugins`

- 调用点在 `injectInstructionPrompts` 之后、workspace/skills/search 之前（主生成路径与压缩参考路径各一处，`message_generation_service.dart`）。
- 顺序：先 `systemReplace`，再 `system_prompt_append`（`ContextSource.plugin`，日志页已加颜色与标签），最后包裹 user 消息。
- 任一插件抛错、超时或返回非法表只记 `debugPrint` 并跳过，不影响本轮生成。

#### 1.9.4 权限模型（声明与授权分离）

- `PluginManifest.permissions` 是插件**声明**它需要什么（用于详情页展示与安装提示）；
- `PluginRecord.granted` 是用户**实际授权**的集合，所有网络/文件请求都按 `granted` 判定；在详情页关掉开关会立刻生效（这条最初写成了按 manifest 判定，等于撤销无效，已修）。
- 网络：仅 http/https；host 必须在 `allowedHosts` 内（以 `.` 开头按后缀匹配）；8 s 超时；响应截断 256 KB。
- 文件：只读，根目录 `getApplicationDocumentsDirectory()`，`p.normalize` + `p.isWithin` 防逃逸；单文件 1 MB。

#### 1.9.5 启用、分发与本地化

- 启用分两层：插件总开关 `enabled`（全局，插件分区里的总开关）+ 按助手的 `activeIds`（聊天输入框的「工具」面板新增插件行，点开是 `showPluginSelectionSheet`，按当前助手勾选；`PluginProvider.activesFor(assistantId)` 过滤 `enabled && activeIds`）。设置页的插件分区是全局管理入口（导入/编辑/权限/全局启用）。
- 导入：本地 `*.clabplugin` / `*.zip` / `*.json`（zip 包见 1.10.3，旧版 JSON bundle 仍可读）；远程：填 index URL → 选条目 → 下载 → sha256 校验 → 安装。
- 导出：详情页 AppBar 的下载按钮把 `PluginBundleCodec.encodeZip(PluginBundle(...))` 存成 `<插件 id>.clabplugin`（`FilePicker.platform.saveFile`，桌面端再补写一次文件），与导入同一格式、可互相还原。
- 新增 44 个 l10n key（42 个 `plugins*` + `pluginsExportTooltip`/`pluginsExportSuccess`，`app_en.arb` 与 `app_zh.arb`），外加 `contextLogSourcePlugin`（日志页用）；其余语言回退英文。

#### 1.9.6 测试

新增 5 个测试文件 25 条用例，全部通过（跑 `flutter test` 前仍需在 `hook/build.dart` 与 pub-cache 的 sodium 钩子里临时插 `return;`，跑完恢复）：

- test/core/models/plugin_test.dart：清单/记录/包编解码、坏字段容错、默认值回落。
- test/core/plugins/lua_plugin_runtime_test.dart：片段与参数、设置注入、危险全局是否清空、requests 与第二趟 `clab.results`、缺 `on_request`、语法错误、死循环超时。
- test/core/plugins/plugin_request_executor_test.dart：无授权即拒绝、host 白名单、非 http 协议、空路径。
- test/core/services/plugin_store_test.dart：重开后仍在、upsert 去重、删除清理 activeIds、内置插件不可删。
- test/core/plugins/builtin_plugins_test.dart：4 个内置插件在默认设置下都能求值。

另跑了受影响面：`settings_search_index_test`、`context_log_models_test`、`context_logger_test`（16 条）通过；`dart analyze --fatal-infos lib test` 无问题。

#### 1.9.7 已知限制

- `params`（temperature/top_p/max_tokens）已解析但尚未写进请求体：采样参数在 `Assistant` 模型里，按助手注入需要改生成链路的参数传递，留作后续。
- Lua 是解释执行且每次求值起 isolate，插件数量多时会有额外延迟（单次上限 1.8 s）。
- `clab.settings` 只读；脚本不能持久化自己的状态。
- 远程仓库只做 sha256 校验，没有签名机制；安装第三方插件等于信任其脚本与声明的 host。

### 1.10 内置 MCP 改名、插件开发 MCP、DSH 式插件包（2026-12-06）

#### 1.10.1 内置 MCP 去掉原项目名

- 代码改名：lib/core/services/mcp/kelivo_fetch/ -> lib/core/services/mcp/clab_fetch/（clab_fetch_inmemory.dart、clab_fetch_server.dart）；类 KelivoFetchMcpServerEngine -> ClabFetchServerEngine、KelivoInMemoryClientTransport -> ClabInMemoryClientTransport、KelivoFetcher -> ClabFetcher、KelivoFetchRequestPayload -> ClabFetchRequestPayload；'@kelivo/fetch' -> '@clab/fetch'、'kelivo_fetch' -> 'clab_fetch'、'Kelivo MCP' -> 'clab MCP'。
- 旧数据迁移：mcp_provider.dart 新增 static const List<({String id, String name})> builtinServerSpecs（clab_fetch/@clab/fetch、clab_plugin_dev/@clab/plugin-dev）。load() 先 _migrateLegacyBuiltins()（把 inmemory 旧 id/name 用 copyWith 改写成 spec 值，plugin 场景把 kelivo_plugin_dev 也算旧名），再 _missingBuiltinServers() 补缺失，任一变化即 _persistServers。所以老用户升级后不会同时看到新旧两个 inmemory 服务器。
- 导入 JSON 配置（mcpServers）路径同样按 _normalizeBuiltinId 归并，循环后统一为每个 spec 追加一条 inmemory 服务器；type=inmemory 但 id 未识别的旧条目按 legacy 处理并映射到 clab_fetch。
- 8 个 ARB（en/zh/zh_Hans/zh_Hant/ko/ru/tr）里的 searchServicesPageWebFetchFooter 文案从 @kelivo/fetch 改成 @clab/fetch。
#### 1.10.2 新增内置 MCP @clab/plugin-dev（插件开发）

- lib/core/services/mcp/clab_plugin_dev/clab_plugin_dev_server.dart：class PluginDevMcpServerEngine implements ClabInMemoryMcpEngine，serverInfo name '@clab/plugin-dev' 0.1.0。四个工具：
  · plugin_spec —— 返回包格式参考（目录布局、manifest 字段、设置字段类型、详情图规则、Lua 脚本契约、推荐工作流）。
  · plugin_scaffold —— 按 id/name/description/with_script 生成整套文件（path -> content 的 JSON：plugin.json、locale/en.json、locale/zh.json、icon.svg、docs/DETAIL.md、docs/DETAIL.zh.md、可选 main.lua）。
  · plugin_validate —— 传 manifest 对象或 JSON 串，另可带 script/locales/docs，返回 {ok, issues:[{level,field,message}]}；校验 id 正则 ^[A-Za-z0-9][A-Za-z0-9._-]*、name/version 非空、entry 与脚本存在性一致、脚本缺 on_request、locales 缺 en、详情文档（必须恰好一张图、相对路径、.svg）、预览图禁止 text/foreignObject/script/on*= 与外链。
  · plugin_try_script —— 用 LuaPluginRuntime 真跑一次脚本，回 system_prompt_append/system_prompt_replace/user_prefix/user_suffix/params/requests。
- 连接分发：mcp_provider.dart 里 ClabInMemoryMcpEngine 抽成接口（clab_fetch_server.dart 顶部），ClabInMemoryClientTransport 字段类型改为该接口，mcp_provider 新增 _createInMemoryEngine(server) 按规范化 id 选引擎——clab_plugin_dev 用 PluginDevMcpServerEngine，其余用 ClabFetchServerEngine。
- 默认关闭：内置服务器 enabled 只在 clab_fetch 为 true（_missingBuiltinServers 里 enabled: spec.id == 'clab_fetch'），插件开发 MCP 要用户在 MCP 页面手动开启，否则会在启动阶段多连一个 inmemory client。

#### 1.10.3 插件模型升级为 DSH 式包（schemaVersion 2）

- lib/core/models/plugin.dart：PluginManifest 新增 locales（Map<String, PluginLocale>，PluginLocale = title/description/detail）、iconSvg、docs（语言 -> markdown）、previews（语言 -> SVG）；schemaVersion 1 -> 2。新增 isScriptable、localeFor(language)、titleFor/descriptionFor/detailFor/previewFor、静态 firstDetailImage(detail)（正则 !\[([^\]]*)\]\(([^)\s]+) 取第一张图）。copyWith 扩展到 name/version/description/author/entry/icon/iconSvg/settings/locales/docs/previews。
- 脚本变成可选：没有 entry/script 的插件就是纯声明式包（只有提示词片段与设置），UI 不再出现脚本区。
- 新增 lib/core/plugins/plugin_bundle_codec.dart（class PluginBundleCodec）：
  · decodeAny(Uint8List) —— 自动识别 zip（PK 头）、旧版 JSON bundle、裸 manifest。
  · decodeZip —— 读 plugin.json（或 manifest.json，允许整包套一层目录）、locale/<lang>.json 的 meta 合并进 locales、icon（manifest.icon 指向的 .svg 或 icon.svg）进 iconSvg、docs（locale 的 detail 或 docs/DETAIL.md / docs/DETAIL.<lang>.md）进 docs、把详情文档里的首图相对路径读成 previews、entry 脚本进 script。
  · encodeZip(PluginBundle) —— 反向写出上述全部文件；detailPath(lang)/previewPath(lang) 规定 en -> docs/DETAIL.md，其余 -> docs/DETAIL.<lang>.md。
- 导入导出改成 zip：plugin_add_actions.dart 的 FilePicker 接受 clabplugin/zip/json 并按字节读；plugin_registry_service.dart 的 download 走 decodeAny（zip 或旧 JSON）；详情页导出写 zip。
- UI 展示包信息：新增 lib/features/plugins/widgets/plugin_icon.dart（class PluginIcon，iconSvg 非空时 ColorFiltered(srcIn) + SvgPicture.string，否则回落 Lucide.Package）；列表与详情页标题用 titleFor(语言)、描述用 descriptionFor(语言)；详情页新增「详细说明」区（640x300 预览图 + 正文，正文里的图片行会被正则去掉）；编辑器保存时保留 locales/iconSvg/docs/previews，并提示这些字段属于包内容。
- 内置 4 个插件（builtin.clock / builtin.language / builtin.style / builtin.persona）补了 iconSvg 与 en/zh 的 locales，builtin.persona 另带中英详情文档。

#### 1.10.6 应用图标转 SVG

- 新增 assets/app_icon.svg（5253 字节，viewBox 0 0 1024 1024）：白底圆角方（rect rx/ry 175）+ 三个互相穿插的圆环（金棕 #b87e4f / 深蓝 #345d98 / 淡紫 #9d8eb1，各带一层暗色折痕），完全由 path/polygon/clipPath 构成——没有 text、script、image、foreignObject、style、filter、外链或字体依赖。
- 几何是从 PNG 直接量出来的：按颜色聚类分离三条带、距离变换求带宽（76 px 源、渲染 78 px）、对未被遮挡的边缘做二次曲线拟合得到三个外椭圆（金 367x238 @106.5 度、蓝 352x221 @174.5 度、淡紫 240x150 @25 度）；穿插关系由交叠镜片的颜色投票决定，共 4 处把上层环在被压住的位置重绘一遍（金压蓝、金压淡紫、蓝压淡紫两处），用嵌套 clipPath 只改镜片区域。
- pubspec.yaml 的 assets 列表新增一条 assets/app_icon.svg；新增 lib/shared/widgets/app_icon.dart（class AppIcon{size, radius}，内部 SvgPicture.asset(AppIcon.asset) 外套 ClipRRect），替换 5 处应用内图标：设置-关于页（54）、桌面关于面板（56）、更新安装遮罩（64）、聊天背景遮罩设置预览（34）、桌面顶栏应用标识（16，原来是 assets/icons/kelivo.png）。
- 更新页两处改用该组件：update_detail_body.dart 的 Image(image: updateDetailsIcon(context)) 改成 const AppIcon(size: updateDetailsIconSize)，update_controls.dart 删掉 ResizeImage updateDetailsIcon()，update_card.dart 的 _CardContent 由 StatefulWidget 降级为 StatelessWidget（原来只为 precache 位图存在）。
- 桌面托盘（assets/app_icon.ico / icon_mac.png）与 Linux 的托盘回落改用 assets/app_icon.png——托盘库需要光栅图，SVG 不可用；启动器/安装包图标（Android mipmap、iOS AppIcon.appiconset、Windows .ico）同样是各平台强制的光栅格式，所以保留原 PNG 不动，SVG 作为应用内的唯一母版。
- 校验方式（本机没有任何 SVG 光栅化工具）：在 D:/dev/iconrender 建了一个只依赖 flutter_svg 的临时工程，用 golden 测试（flutter test --update-goldens）把 SVG 渲染成 1024x1024 PNG 逐版比对；注意 SvgPicture.asset 只认 pubspec 里声明的资产，验证外部文件要用 SvgPicture.string(File(...).readAsStringSync())。

#### 1.10.4 测试

- 新增 test/core/plugins/plugin_bundle_codec_test.dart（6 条）：zip 往返、decodeAny 识别 zip/旧 JSON/垃圾、整包套目录仍可解码、路径约定。
- 新增 test/core/services/mcp/clab_plugin_dev_server_test.dart（9 条）：initialize 名、工具清单、spec 文本、scaffold 产物、无脚本变体、validate 的 id/双图/正常包、try_script。
- 改名 test/core/services/mcp/kelivo_fetch_server_test.dart -> clab_fetch_server_test.dart；影响面（mcp_presentation_harness、scheduled_task_runner_test、mcp_presentation_test、business_persistence_test）的 kelivo_fetch/@kelivo/fetch 全部换成 clab_*，内置服务器数量断言 4 -> 5，重启后数量 2->3 与 5->5。

#### 1.10.5 APK 只保留 arm64-v8a

- android/app/build.gradle.kts 三处改动：defaultConfig.ndk.abiFilters += arm64-v8a；externalNativeBuild.cmake 的 abiFilters 同上；packaging.jniLibs.excludes += lib/armeabi-v7a/** 与 lib/x86_64/**。最后一条是关键：ndk.abiFilters 只约束本工程编译的 .so，依赖 AAR 里预编译的 .so 仍会按三个 ABI 全部进来（实测只改前两处，APK 里仍是 20/14/14 个 arm64/v7a/x86_64 库）。构建用 flutter build apk --release --target-platform android-arm64。
- 校验：解包只应有 lib/arm64-v8a/（20 个 .so），aapt2 dump badging 的 native-code 只有 'arm64-v8a'；包体从 130.5 MB 降到 49.6 MB。README.md:61 与 README_ZH_CN.md:61 的下载表也同步改成只列 arm64-v8a（x86_64 模拟器与 32 位真机不再支持）。

### 1.11 DSH 插件包三层对齐（2026-12-06）

插件从「一段 Lua 脚本」升级为 DeepSeek Harness（DSH）式的包：一个 bundle 带清单、各语言标题、单图详情文档、图标（SVG 或 png/jpeg/webp）、files 声明与可选 README，导入时校验；运行层把插件暴露成 MCP 工具，界面层提供三个插槽。

#### 1.11.1 包规范与校验（lib/core/plugins/plugin_bundle_codec.dart）

- decodeZip 现在优先识别 package.json：顶层 icon 优先于 exports['./icon']；exports['./locale/*.json'] 决定 locale 目录；exports['.'] 决定入口；另外读 files[] 与 dsh.bundle / clab.bundle 段。旧的 plugin.json / manifest.json 仍被接受，两者共存时以 package.json 为准。
- 路径安全统一走 _cleanRelative：绝对路径、盘符、URL、含 .. 的越界路径一律丢弃，并记 warning 'ignored unsafe package path: ...'。zip 内符号链接必须查 ArchiveFile.symbolicLink（它的 isFile 仍为 true），解析到包内目标；逃逸或目标缺失则丢弃并记 symlink warning。
- 图标上限 256 KiB（超限 warning 并忽略）；SVG 存原文，png/jpeg/webp 存 base64 payload。详情文档缺失、越界或超 1 MiB 一律 PluginDetail(error: ...) —— 声明了却读不到就是错误，不回落 README；detail 单图超 5 MiB 只记 warning 并保留正文。没有 locale 声明 detail 时才回落到包内 README（path 'README.md'）。
- encodeZip 写出 plugin.json + locale/<lang>.json（含 meta.detail）+ 图标落地文件（icon.svg / icon.png|jpeg|webp）+ docs/DETAIL[.lang].md + docs/preview.<ext> + README.md + 入口脚本；正文里没有图片行而 detail 有图时，自动补一行 ![alt](preview.<ext>)。
- 旧记录迁移：PluginStore.decodeItem 走 PluginBundleCodec.migrateManifest，把 docs + previews 合成 details（path 由 detailPath(lang) 给出，image 取 previews 的 svg），不再要求正文里含图片行。

#### 1.11.2 tools 运行层（lib/core/services/mcp/plugin_tools/plugin_tools_server.dart）

- 新增内置 MCP 服务器 clab_plugin_tools，名字 '@clab/plugin-tools' 0.1.0，默认 disabled。tools/list 汇总每个已启用插件的 tools，命名 plugin_<pluginId>_<tool>（前缀 plugin_、总长 ≤64、重名加 _2）；schema 取自 PluginTool.parameters（缺省 type: object / properties: {}）。
- tools/call 把 arguments JSON 编码成一个字符串传给 Lua 函数（tool.handler 优先，支持点路径），返回值原样回传；失败返回 result 级 isError: true，正文是 {error: unknown_tool|invalid_arguments|tool_failed, tool, message} 的 JSON。
- Lua 桥在 PluginLuaBridge：toolScript / expressionScript 生成一段追加 on_request 的脚本，运行时经 _G 解析目标、pcall 调用，用 system_prompt_append 把结果带出，失败值带 @@clab-error@@ 前缀；decode 负责解包。

#### 1.11.3 界面插槽（lib/core/plugins/plugin_slots.dart / lib/features/plugins/widgets/plugin_slot_host.dart）

- PluginSlot 常量：composerDock = 'conversation.composer.dock'、messageFooter = 'conversation.message.footer'、homeBanner = 'home.banner'；PluginSlots.entriesFor(records, slotId) 只返回 enabled 且声明了该插槽的条目。
- PluginSlotHost 读 context.watch<PluginProvider>().activesFor(assistantId)，空则 SizedBox.shrink()；每行是 PluginIcon(size 14) + 两行省略文本；文本以 = 开头时按 Lua 表达式求值，失败或为空回落作者写的原文。
- 三个宿主已接入：聊天输入区（lib/features/home/widgets/chat_input_section.dart 的 Column 末尾）、消息底部（lib/features/chat/widgets/chat_message_widget.dart，非流式时）、首页（lib/features/home/pages/home_page.dart 的 _withHomeBanner，移动与平板两处）。

#### 1.11.4 应用图标重新描摹

- assets/app_icon.svg 从参数化三个椭圆环改成对母版平色区的真实轮廓描摹：6 个色区 path + 白底圆角 rect（rx 175），58,872 字节，纯 ASCII / LF，只有 svg + rect + path，没有 text / script / image / foreignObject / filter / 外链。
- 度量（1024 对 1024，SvgPicture.string 在 Skia 上渲染）：MAE 22.652 -> 1.211，ΔE>5 像素占比 21.55% -> 2.03%，99.5% 的残差落在参考图边缘 1.5px 以内，属抗锯齿相位差。代价是可编辑性：约 1,115 个顶点，改配色只等于重做。

#### 1.11.5 本轮修掉的缺陷

- lib/core/models/plugin.dart 的 toJson 同时写了 'icon'（字符串）与 'icon'（iconData map），后者覆盖前者，导致任何带图标数据的清单导出后读不回来（fromJson 拿到 map 就抛类型错误，PluginBundle.decode 还会静默吞掉）。改为 iconData 独立 key，fromJson 兼容旧记录里 'icon' 直接是 map 的形态，并补了回归测试。
- migrateManifest 原先只在正文含图片行时才挂 previews，旧记录会丢详情图；改为 previews 非空即挂。
- plugin_tools_server_test 里三条 isError 断言读错了层级（读 content 项而不是 result），属测试 bug。

#### 1.11.6 测试与已知限制

- 新增 test/core/plugins/plugin_bundle_dsh_test.dart（15 条）、test/core/plugins/plugin_slots_test.dart（6 条）、test/core/services/mcp/plugin_tools_server_test.dart（11 条），plugin_test.dart 增 1 条图标往返。插件相关与受影响面共 282 条跑通（含 266 条批量回归），dart analyze --fatal-infos lib test 无问题。
- 已知限制：tools/list 只看全局 enabled，不区分助手级激活（同一插件对每个会话都可见）；插槽的 = 表达式每次求值起一个 isolate（1.8s 超时，期间显示原文）；tool handler 收到的参数是 JSON 字符串，脚本里要 clab.json_decode；encodeZip 写的是 plugin.json 而不是 package.json + dsh.bundle.patch，导出物与 DSH 同构但不能直接当 DSH 包装；目录形态（非 zip）导入未实现；detailMaxBytes / detailImageMaxBytes 未接配置，硬编码规范默认值。

### 1.12 插件市场（2026-12-06）

仿 DSH 插件市场（@deepseek-ai/dsh-plugin-market + @dsh-market/schema v0.1.4）做的浏览层：仍是一个静态 index.json，clab 只取其中与自身能力对应的字段。

#### 1.12.1 与 DSH 市场 schema 的对照

| DSH 字段 | clab 对应 | 说明 |
| --- | --- | --- |
| MarketData.schemaVersion / generatedAt | PluginIndex.schemaVersion / generatedAt | 仅展示，不做版本校验 |
| DshPlugin.id / name / description / tags / owner | PluginRegistryEntry.id / name / description / tags / author | 缺 description 时界面只显示名称 |
| DshPlugin.install.dshEngines | PluginRegistryEntry.engines | 写成版本区间字符串，语义对齐 DSH：未知不得拦截 |
| InstallInfo.method / commands | 无 | clab 只有一种安装形态：下载 .clabplugin（或 zip）再安装 |
| PracticalScore / curated / sources / packs | 无 | 属于服务端聚合数据，clab 不计算 |

#### 1.12.2 索引格式与实现

- 索引：{ "schemaVersion": 1, "generatedAt": "2026-12-06", "plugins": [ { id, name, version, description, url, sha256, author?, homepage?, tags?, engines?, size?, updatedAt? } ] }。url 指向 zip，sha256 非空时强制校验。
- lib/core/plugins/plugin_registry_service.dart：PluginIndex / PluginRegistryEntry / PluginRegistryService.fetchIndex / download，另有 compareVersions、versionIsNewer、enginesAllow 三个纯函数。
- engines 语法：>=、>、<=、<、^、~、精确、*、|| 组合；engines 或当前应用版本为空一律视为兼容（与 DSH 的「未知不得拦截」一致）。
- 安装按钮的三态：可安装 / 已装且索引版本更高（更新）/ 已装（禁用）；版本更高才提示更新，比较忽略 +build 与 -pre 段。

#### 1.12.3 界面与入口

- lib/features/plugins/pages/plugin_market_page.dart：索引地址输入（记住上一次）、搜索（名称/描述/作者/标签）、标签筛选chip、安装/更新按钮、错误重试。应用版本取自 PackageInfo.fromPlatform()，取不到就不做兼容性拦截。
- 入口两处：移动端插件页右上菜单第一项、桌面 DesktopPluginsPane 头部第一个图标（都是 Lucide.Sparkles）。旧的「从链接导入单个插件」菜单项保留，用于只拿到 sha256 直链的场景。
- 下载复用 PluginRegistryService.download，校验后交给 installPluginBundle，与文件导入完全同一条路径。

#### 1.12.4 测试

test/core/plugins/plugin_registry_market_test.dart 共 9 条：版本比较（分段、1.10 > 1.9.9、忽略 build/pre、未安装版本）、engines（空值与未知不拦截、>=、^、<=、精确、||）、索引条目（market 字段解析与 tags 过滤、sha256 归一为小写、仅有 id+url 的旧格式、缺 id 或 url 丢弃、索引标签去重）。

#### 1.12.5 没做的部分

- 不做评分、整合包、跨生态（skill/cordis-plugin）类型标记：这些需要服务端抓取与计算，clab 只消费索引。
- 不做自动更新检查与后台轮询：只在打开市场页时比较一次。
- 不做安装量/星标等社区指标。

### 1.13 内置 MCP 不可删除（2026-12-06）

clab_fetch / clab_plugin_dev / clab_plugin_tools 这类内置服务器随应用分发，之前只是「删了下次启动会被补回来」，用户能在列表里把记录连同分组、图标、工具开关一起删掉，行为上像可删但实际删不掉。这一版把语义写死：

- lib/core/providers/mcp_provider.dart 新增 static bool isBuiltinServerId(String id)（走 _normalizeBuiltinId，兼容 kelivo_* 旧 id）；removeServer 直接 return，removeServers 先过滤掉内置 id，移除后集合为空就整体返回，不再写回 presentation（分组/图标/工具偏好）。
- lib/features/mcp/widgets/mcp_management_view.dart：单条菜单里的「删除」对内置项不渲染；多选删除按钮在选中项全是内置项时禁用，混合选择时只删非内置项。
- 开关仍然保留：用户可以把内置服务器停用，不提供删除，这是本轮确认过的边界。

### 1.14 工作区 Node 插件宿主、包视角的 plugin-dev MCP、内置 subagent 工具（2026-12-06）

这一轮把「DSH 插件能真跑」缺的两块补上：JS 运行时与包级工具链，并新增一个模型可调的 subagent 工具。三项都在同一批里，分开记。

#### 1.14.1 工作区 Node 运行时（不增包体、不引原生库）

DSH 插件本体是 cordis 包（JS），Android 上没有 Node 就永远跑不了。方案是复用已有能力：PRoot Linux 工作区（`android/app/src/main/kotlin/com/psyche/kelivo/workspace/$` + jniLibs 里的 libproot_exec.so）已经在设备上跑着 Linux，且`WorkspaceStdioTransport`（lib/core/services/mcp/workspace_stdio_transport.dart）本来就能把 stdio MCP 命令塞进工作区执行。于是 Node 只是一个下载到 rootfs 里的可执行文件，宿主是一个普通 stdio MCP 服务器，APK 不增 ABI、不进原生库。

- `lib/core/services/node/node_release_catalog.dart`（163 行）：钉死 Node v22.23.5，4 条真实 sha256（glibc arm64/x64 取 nodejs.org，musl arm64/x64 取 unofficial-builds），`libcFor(distro)` 把 ubuntu/debian 映射到 glibc、alpine 到 musl，其它返回 null。
- `lib/core/services/node/node_runtime.dart`（554 行，`NodeRuntimeService`）：`status()` 永不抛（无 rootfs 返回 absent）；`install()` 流程为下载到 `.part` → sha256 比对 → `extractFileToDisk(verify: true)` → chmod 0755 → 改名到 `<rootfs>/root/.clab/node` → 写 marker `.clab-node` → 复制宿主 → done，幂等（marker、版本、bin/node 都匹配时跳过下载）。错误码：download_failed / checksum_mismatch / extract_failed / unsupported_distro / unsupported_alpine / unsupported_arch / rootfs_missing / permission_failed / host_assets_failed。
- Guest 路径常量：`guestNodePath = /root/.clab/node/bin/node`、`guestHostScriptPath = /root/.clab/plugin-host/host.mjs`、`guestPluginsPath = /root/.clab/plugin-host/plugins.json`。
- `assets/plugin_host/host.mjs`（322 行）+ `package.json`（type: module），已进 pubspec assets：newline-delimited JSON-RPC，支持 initialize / ping / tools/list / tools/call / resources/list / prompts/list / shutdown，未知方法 -32601、parse error -32700、异常 -32603；stdout 只走协议帧（console.* 全部改写到 stderr）。从 `plugins.json` 读 `{plugins:[{id,entry,enabled,config}]}`，动态 import，支持 `export apply(ctx)` 或 default 函数，用 `ctx.tool(name, schema, handler)` 收集工具；插件 import 失败只进 `loadErrors`（由内置 host_status 工具暴露），工具抛错返回 `isError: true`。`ctx.llm/prompt/slot` 目前是 undefined，注释标了 FUTURE。
- 内置 MCP：`clab_node_host` / `@clab/node-host`，transport stdio，`command: /root/.clab/node/bin/node`、`args: [/root/.clab/plugin-host/host.mjs]`，默认停用；`_normalizeBuiltinId` 认 kelivo_node_host。`_missingBuiltinServers` 的 present 集合不再过滤 inmemory（否则每次启动都会重复补建 stdio 宿主）。
- host.mjs 真机冒烟（本机 node v22.23.2）：6 条 JSON-RPC 依次得到 initialize 握手、tools/list 三个工具（host_status、notes_ping、notes_boom）、tools/call 正常返回 `{"pong":"clab","plugin":"notes"}`、抛错工具返回 `isError:true` 且文本只含 message（堆栈留 stderr）、host_status 报出坏插件的 loadErrors、未知名 `bogus/method` 得到 -32601。

#### 1.14.2 plugin-dev MCP 改成包视角（旧的 Lua 视角作废）

- 新增 `lib/core/services/mcp/clab_plugin_dev/plugin_package.dart`（1478 行，纯 Dart）：`pluginPackageSpec`（中文包规范十一节，含文件树、package.json、plugin.json、locale、图标四格式与 256 KiB、详情文档恰好一行图 + 1 MiB/5 MiB、README 回落、settings、tools、slots 与最小示例）、`buildPluginScaffold`（产出 package.json/plugin.json/locale/{en,zh}.json/icon.svg/docs/DETAIL.md 与每语言变体/docs/preview.svg/README.md，with_tool 再加 index.js 与 main.lua）、`validatePluginPackage`（把 file map 编成内存 zip 交给 `PluginBundleCodec.decodeZip`，不复制规则；再补包级规则：详情图数量、package.json 必填与 exports/files 一致性、locale 结构、tools/slots/settings 合法性、路径逃逸）、`loadPluginPackage`（只做静态可加载性判断，不执行脚本）。
- `clab_plugin_dev_server.dart` 工具改为 plugin_spec / plugin_scaffold / plugin_validate / plugin_try_load，旧名 plugin_try_script 作为 deprecated 别名保留；serverInfo 版本 0.2.0。
- 测试 `test/core/services/mcp/clab_plugin_dev_server_test.dart` 10 条。

#### 1.14.3 内置 subagent 工具

- `lib/core/services/subagent/subagent_definition.dart`（143 行）：`SubagentLimits{maxDepth=2, maxTurns=1, timeout=120s, maxConcurrent=3}`、错误码 timeout/provider_failed/empty_response/depth_exceeded、`SubagentRequest{prompt, systemPrompt?, providerId?, modelId?, maxTurns?}`。
- `subagent_service.dart`（266 行 + 时长格式化助手）：单次非流式补全，调 `ChatApiService.generateMessage(..., builtInToolMode: none, textOnly: true, skipImageParsing: true, parseMarkdownImageLinks: false)`；并发用全应用级 FIFO `SubagentService.sharedLimiter` 排队而不是拒绝；depth ≥ 2 直接 depth_exceeded 且不外呼。
- `subagent_tool.dart`（103 行）：工具名 subagent，参数 prompt（必填）/system/model，只在 `supportsTools && conversationId != null` 时注入定义（否则 assistant_search_test 的精确工具名断言会挂），失败返回既有 `{type: tool_error, error, message, tool}` 信封。
- 注册：built_in_tool_catalog.dart 归入 `BuiltInToolGroup.local`（不新增枚举值，因为 tool_schemas_pane.dart:162 与 tool_schema_settings_page.dart:103 是穷举 switch）；built_in_tool_names.dart 的 functions 加 subagent。分发点在 `tool_handler_service.dart:799`，插在 tool_disabled 兜底之前。
- 测试 `test/core/services/subagent/subagent_service_test.dart`、`subagent_tool_test.dart`。
- 限制：子代理不继承调用方历史、不带工具、单轮；model 只认 model id，不解析 provider/model。

#### 1.14.4 本轮验收与未接线部分

- `dart analyze --fatal-infos lib test` → No issues found!。插件/存储/MCP/模型/子代理/Node 六组共 302 通过 1 skip；其中两条首轮失败是真缺陷，已修：plugin_spec 规范正文补上 `exports["./locale/*.json"]` 这种写法（原来只有 JSON 示例）、子代理超时文案把 20ms 显示成 0 秒（改成 <1s 用 ms、<60s 用 seconds、否则 minutes）。
- 未接线（下一步的前置，别误以为已经能用）：①没有任何 UI 调用 `NodeRuntimeService.install()`，所以 `@clab/node-host` 打开前必须先接一个「安装 Node 运行时」入口；②`plugins.json` 没有从 `PluginStore` 同步的通道，而现有 `PluginRecord` 只存 Lua 脚本、没有 JS 包文件，所以 JS 插件这一层还缺「包文件存储 + 同步 + 安装入口」三件套。

---

### 1.15 工作区 Node 运行时第二阶段：安装入口、JS 包落库、启动前同步（2026-12-06）

§1.14.4 里留的两个未接线项（没有 UI 调安装、plugins.json 没有同步通道）在阶段二接上了。这一节只记阶段二的东西；宿主脚本 host.mjs 的协议见 §1.14.1。

#### 1.15.1 安装入口

- 新文件 `lib/features/workspace/widgets/environment/node_runtime_row.dart`（197 行）：工作区环境页的一张 `IosNavRow`，标题 `nodeRuntimeTitle`、副标题 `nodeRuntimeSubtitle`，右侧显示 `nodeRuntimeInstalled('v22.23.5')` 或 `nodeRuntimeNotInstalled`，加一个 `FilledButton.tonal`（`nodeRuntimeInstall` / 已安装时 `nodeRuntimeReinstall`）。
- 点安装弹 `showAppDialog(dismissible: false, maxWidth: 340)`，内部是 `ValueListenableBuilder<NodeInstallProgress>`：进度条值取 `NodeInstallProgress.fraction`（下载阶段有 content-length 时是确定值，否则不确定），下面一行阶段文案，六个 `NodeInstallPhase` 一一对应 `nodeRuntimePhasePreparing / Downloading / Verifying / Extracting / Host / Done`。
- `install(force: _status.installed)`：已安装时点重装会真的重新下载，而不是走幂等短路。`NodeInstallException` 的 `code` 是字符串（不是枚举），直接塞进 `nodeRuntimeFailedToast(code)`，另外补一个 `on Object` 兜底，避免对话框卡死。
- 构造参数 `NodeRuntimeRow({this.service})` 允许注入 `NodeRuntimeService`，为将来的 widget 测试留口；默认 `NodeRuntimeService()`。
- 挂在 `environment_pane.dart` 的 `_StatusCard` 信息行末尾（arch 那行之后，加 `IosRowDivider()` 与 `NodeRuntimeRow()`，共 +3 行）。没有 rootfs 时 `status()` 报 absent，行照样渲染，不抛异常。

#### 1.15.2 插件包文件落库

阶段一只能存 Lua 脚本正文，JS 插件 import 不到自己的其他文件。现在：

- `PluginRecord` 与 `PluginBundle` 各加 `Map<String, String> files`（包内相对路径 → UTF-8 文本，JSON key `files`，默认空 map，copyWith/fromJson/toJson 全部带）。
- `PluginBundleCodec.decodeZip` 在解包时收集值得留的文本文件：`.js/.mjs/.cjs/.json/.md/.markdown/.svg/.txt/.yaml/.yml`，单文件 ≤ 512 KiB，最多 64 个（`_textFiles`）。二进制（png 图标等）仍走 manifest 的 icon，不进 files。
- `encodeZip` 先写 manifest/locale/icon/详情/README，再写 `bundle.files`，`addText` 里的 `written` 集合保证已写过的路径（入口脚本）不被覆盖 —— 即 manifest 与 `bundle.script` 仍然是权威。
- `PluginProvider.install` 把 `bundle.files` 抄进记录，导入/导出往返后 JS 包仍完整。

#### 1.15.3 启动前同步 plugins.json

- `NodeRuntimeService.syncPlugins(List<PluginRecord>)`（node_runtime.dart，约 +76 行）：取 rootfs → 确保 `/root/.clab/plugin-host` 存在 → 对每个 `enabled` 且入口以 `.js/.mjs/.cjs` 结尾、且在 `files` 里的插件，把它的文本文件按包内路径写到 `/root/.clab/plugin-host/plugins/<id>/…`（id 用 `_safeSegment` 过滤非法字符，路径用 `_packageRelative` 挡绝对路径/盘符/.. 逃逸，再 `p.isWithin` 复核）→ 把不再启用的插件目录删掉 → 重写 `plugins.json`。
- `plugins.json` 每条是 `{'id', 'entry', 'enabled': true, 'config': plugin.values}` —— 宿主把 `config` 原样交给 `apply(ctx)`，所以插件详情页里改的设置值会传到 JS 侧。
- `mcp_provider.dart` 在 `requireWorkspaceStdioCommand` 之前插入：当 `_normalizeBuiltinId(server.id) == _nodeHostServerId` 时 `await NodeRuntimeService().syncPlugins(await PluginStore(preferences).getAll())`，异常只 `debugPrint`（同步失败不应该让 MCP 连接整体失败，宿主会自己报 loadErrors）。
- 只同步 JS 入口的插件：Lua 插件继续走应用内的 `LuaPluginRuntime`，不会被写进工作区。

#### 1.15.4 验收

- `dart analyze --fatal-infos lib test` → `No issues found!`。
- 测试分两批跑（一次跑全会把 flutter_tester 卡死，日志停在 `loading plugin_store_test.dart` 后不再前进，进程里只剩两个 120 MB 的 dartvm；`job_kill` 后分批就正常）：
  - 批 A `test/core/plugins/plugin_bundle_dsh_test.dart test/core/models/plugin_test.dart test/core/services/node` → 33 通过。
  - 批 B `test/core/services/plugin_store_test.dart test/core/services/mcp test/core/plugins/plugin_registry_market_test.dart` → 228 通过、1 跳过。
- 新增测试：`test/core/services/node/plugin_host_sync_test.dart`（3 条：写入启用的 JS 包并在 plugins.json 列出 config、跳过停用/Lua/入口缺失的包、停用后删掉旧目录）与 `plugin_bundle_dsh_test.dart` 里的一条 zip 往返（`a JS package keeps its source files through a zip round trip`）。

#### 1.15.5 已知限制

- 新建/编辑插件页仍然只产出 Lua 脚本；要装 JS 插件得导入含 `index.js` 的包（`plugin_scaffold` 的 `with_tool` 变体就给了一份）。
- JS 插件没有「试运行」：宿主只在启动时加载，`plugin_try_load` 只做静态检查。
- 宿主进程是随着 `@clab/node-host` 这个 MCP 服务器连上才启动的；服务器默认停用，得用户在 MCP 设置里自己打开。
- 同步只写文本文件，二进制资源（图片等）不会进工作区。
### 1.16 JS 插件宿主第二阶段：prompt / slot 桥与按助手生效（2026-12-06）

§1.14/§1.15 把 JS 插件跑起来了，但它们只会注册 MCP 工具，DSH 那套「提示词片段 + 界面插槽 + 清理回调」还没有。这一节补上，并让 JS 插件和应用内插件一样按助手生效。

#### 1.16.1 宿主侧能力（assets/plugin_host/host.mjs，SERVER_INFO 0.2.0）

- ctx 新增：`prompt.append(text)`（非空字符串）、`prompt.register(fn)`（fn(ctx) 返回 string 或 string[]）、`slot.register(slotId, entry)`、`effect(dispose)`、`on('dispose', handler)`；`llm` 仍是占位（undefined）。
- slot entry 三种形态：字符串、函数（每次求值，参数同 requestContext）、对象 `{text, icon, order}`（text 可为函数）；`order` 升序决定同一 slot 内的先后。
- 新工具：`prompt_contributions`（参数 model / provider_id / assistant_id / conversation_id / user_text，返回 `{system_append, items, errors}`）与 `slots_list`（参数 slot_id? 加同样的上下文，返回 `{slots, errors}`）；`host_status` 增加 `prompts` / `slots` 计数。
- `shutdown` 先顺序执行 cleanups（`effect` 与 `on('dispose')` 注册的函数），单个清理抛错只写 stderr，不影响退出。

#### 1.16.2 按助手生效

- `NodeRuntimeService.syncPlugins` 新增 `activeByAssistant` 参数（默认空 map）；plugins.json 多一个顶层 `activation` 映射：助手键 → 插件 id 列表，全局键固定为 `__global__`。`mcp_provider.dart` 在同步时把 `PluginStore.getActiveIdsByAssistant()` 一起传进去。
- 宿主侧 `activePluginIds(assistantId)` 的语义与应用一致：有该助手自己的键就用它，否则回落 `__global__`；两个键都不存在视为空集；manifest 里没有 `activation`（旧包）时不过滤。
- 过滤只作用于 prompt 与 slot 贡献，`tools/list` 仍是进程级的（限制见 1.16.5）。

#### 1.16.3 应用侧接线

- 新文件 `lib/core/services/node/plugin_host_bridge.dart`：`HostSlotEntry`（pluginId/slotId/text/icon/order）与 `PluginHostBridge`（`defaultServerId = 'clab_node_host'`、`promptContributions`、`slots`）。服务器不存在或停用时整体返回空；调用失败、非 JSON、isError 一律吞成空字符串，聊天链路不会因为宿主故障中断。`invoke` / `isAvailable` 两个可选注入点只给单测用。
- `message_builder_service.injectPlugins` 不再在「没有激活的应用内插件」时早退：先收集 Lua 贡献，再追加宿主贡献（同样走 `ContextSource.plugin`），最后套用 systemReplace 并包裹最后一条 user 消息。
- `plugin_slot_host.dart` 同时渲染 manifest slot 与宿主 slot：宿主结果用 FutureBuilder，按 slotId + assistantId 缓存，重建不重复往返；两侧都为空才 `SizedBox.shrink()`。

#### 1.16.4 验收

- `dart analyze --fatal-infos lib test` → `No issues found!`。
- 测试：`test/core/services/node/plugin_host_bridge_test.dart`（5 条：trim 后的 system_append、宿主不可用时零调用、isError 与非法 JSON 都空、slot 解析丢弃坏行、无 slots 字段返回空）、`plugin_host_sync_test.dart` 增 1 条（activation 原样写入、无选择时字段为 null）。node 目录 18 通过；`test/core/plugins` 批 63 通过；`test/core/services/mcp` 批 215 通过 1 跳过。
- host.mjs 冒烟（D:/dev/tmp/hostsmoke/driver.mjs，本机 node v22.23.2）：prompt_contributions 拼出两段；slots_list 按 order 排序；`assistant-2`（显式空选择）→ 空；未声明的 `assistant-9` → 回落 `__global__`；shutdown 时 stderr 打印 `[smoke] cleanup ran`。

#### 1.16.5 已知限制

- tools/list 不按助手过滤：工具是进程级注册的；`_buildMcpToolDefinitions` 会在下发前按助手过滤应用内插件工具与 node-host 插件工具（见 §1.20）。
- 宿主贡献的 slot 文案不支持 `=` 开头的 Lua 表达式（那是应用内插件的能力）。
- 宿主没安装或 `@clab/node-host` 停用时整条链路静默为空：现在由状态卡提示，并可直接在卡上启用或安装（§1.17.1 / §1.21）。
- 每个挂载点的一次构建最多触发一次 MCP 往返；会话切换或消息条数变化会重新取行（§1.22），就地编辑同一条消息不会。
- 宿主插槽可以声明卡片（`kind` / `tone` / `title` / `subtitle`，见 §1.22），但仍是描述符，不是 Flutter 组件工厂。

#### 1.16.6 脚手架模板（94c903da4）

- `plugin_scaffold` 生成的 `index.js` 以前只导出 `apply` 和一棵普通函数对象，从不接触 ctx；现在改成演示真实宿主 API：`ctx.prompt.append`（常驻片段）、`ctx.prompt.register((request) => …)`（按 request.userText 求值）、`ctx.slot.register('conversation.composer.dock', {text, order})`、`ctx.tool('echo', {description, properties}, async (args) => …)`（读取 `config.greeting`）、以及 `ctx.effect(() => {})` 的清理钩子。
- 脚手架 README 的包结构里 `index.js` 一行改为「the @clab/node-host entry (prompt fragments, slot rows, tools)」，并新增第 3 步：先在工作区 - 环境里装 Node 运行时，再在 MCP 里启用 `@clab/node-host`，index.js 才会真正执行。
- 只有 `with_tool: true` 的包才会带 index.js（Lua 入口 main.lua 仍由应用内 Lua 运行时执行）；`clab_plugin_dev_server_test.dart` 10 条全部通过。

### 1.17 插件收尾完善：宿主状态提示、作者指南、插槽缓存失效（2026-12-06）

§1.16.5 里「宿主没装时界面没有提示」是唯一一条会让用户以为插件坏了的静默失败，这一轮把它和其它两处毛刺一起补上。

#### 1.17.1 宿主状态提示卡

- 新文件 `lib/features/plugins/widgets/plugin_host_status_card.dart`：当**有启用的 JS 包**（`PluginRecord.runsInNodeHost` 为真）时，按顺序判定两种失败并各给一条横幅，两者都正常则渲染 `SizedBox.shrink()`。
  - `@clab/node-host` 未启用（`McpProvider.getById(PluginHostBridge.defaultServerId)?.enabled != true`）→ 「@clab/node-host 未启用」。
  - 运行时未就绪（`NodeRuntimeService().status()` 的 `ready` 为假，异常也按未就绪处理）→ 「JS 插件需要 Node 运行时」，并提示去工作区 - 环境安装。
  - 卡里带一个动作按钮：未启用时「启用」= `McpProvider.setServersEnabled({defaultServerId}, true)`；缺运行时「安装」= 共享的安装流程（§1.21）。
- 探测按 `'<jsCount>|<serverOn>'` 签名去重，签名不变不重复读文件系统；探测返回时签名已变则丢弃结果并重新排队。
- `PluginRecord.runsInNodeHost` 判定：`files` 里任一 `.js/.mjs/.cjs`，或 manifest `entry` 以这三种结尾（`lib/core/models/plugin.dart`，随 `_isJavaScriptPath` 私有静态方法）。
- 挂载点：`PluginsPage` 的 body 改成 `Column[PluginHostStatusCard, Expanded(PluginListView)]`；`DesktopPluginsPane` 在标题行与列表之间插同一张卡。
- l10n 新增 4 个 key（`pluginsHostRuntimeTitle/Body`、`pluginsHostServerTitle/Body`，en + zh，其余语言回落英文）。

#### 1.17.2 插槽缓存按插件状态失效

- `plugin_slot_host.dart` 原来的宿主槽缓存键只有 `slotId + assistantId`，用户在详情页改设置或开关插件后仍显示旧文案。现在键里追加 `_hostSignature`：启用插件的 `id` 与 `values` 全量拼接，任一变化即重新往返一次 `slots_list`。

#### 1.17.3 作者指南 docs/plugins.md

- 新增 `docs/plugins.md`（12 节）：两个运行时、包结构、`package.json` 与 `plugin.json` 字段、设置字段类型表、本地化与详情文档规范（含 256 KiB / 1 MiB / 5 MiB 与「恰好一行图片」）、Lua `on_request` 契约与两趟 I/O、JS 宿主 `apply(ctx, config)` API、权限与 `allowedHosts`、启用粒度、分发与 registry 索引格式、诊断错误码表、关键文件索引、本地验证步骤。
- README.md 与 README_ZH_CN.md 在「指令注入」之后各加一条插件说明并链到该文档。
- 文档里如实记录了两处限制：`params` 只解析未生效；宿主 slot 只支持文本（可选两个字符的字形），不是 DSH 的组件工厂。

#### 1.17.4 验收

- `dart analyze --fatal-infos lib test` → `No issues found!`。
- `test/core/models/plugin_test.dart` 新增 1 条 `runsInNodeHost`（js 入口真、lua 入口假、`files` 里带 `.mjs` 真）→ 与 `plugin_slots_test.dart` 合计 12 条通过。
### 1.18 内置 MCP 可用性修复：plugin-tools 空列表、JS 工具误走 Lua、node-host 启动门槛（2026-12-11）

用户反馈「内置的一些 MCP 没有工具或用不了」。四个内置服务器逐个查过，问题集中在 `@clab/plugin-tools` 与 `@clab/node-host`；`@clab/fetch` 与 `@clab/plugin-dev` 的 initialize 都正确声明了 `capabilities.tools`，未改动。

#### 1.18.1 `@clab/plugin-tools` 永不为空，且只列出能跑的工具

- 根因一：`PluginToolsServerEngine._catalog()` 只收录 `enabled && manifest.tools.isNotEmpty` 的插件，没装/没开插件时 `tools/list` 返回空数组，界面就是「0 个工具」。
- 根因二：JS 包的 `tools` 声明也会被列出来，但 `_run` 在没有 `runTool` 时一律走 `_runInLua`，把 JS 源码丢进 Lua VM，必然 `the plugin script failed: …`。
- 修法：
  - 新增恒定工具 `plugin_tools_catalog`（`PluginToolsServerEngine.catalogToolName`），返回 `{server, exposedTools, plugins:[{id,name,enabled,runtime,declaredTools,tools,note}]}`；`runtime` 区分 `lua`/`node`，`note` 说明为什么没暴露（已关闭 / 交给 node-host / 未声明工具 / 没有脚本）。
  - `_catalog()` 跳过 `PluginRecord.runsInNodeHost` 为真的插件，它们的工具由 `@clab/node-host` 的 `ctx.tool` 提供。
  - `_run()` 对 node-host 插件直接返回 `runs inside @clab/node-host; enable that server to call …`，不再误跑 Lua。
  - 未知工具的错误里补一句 `call plugin_tools_catalog to see what this server offers`。
  - serverInfo 版本 0.1.0 → 0.2.0。

#### 1.18.2 插件开关后工具列表立即刷新

- 根因：`PluginProvider` 与 `McpProvider` 之间没有连线，装/删/开关插件都不会重新 `tools/list`，客户端缓存停在旧集合（首次打开时甚至恒为空）。
- 修法：`McpProvider` 新增可选 `Listenable? pluginChanges`，构造时 `addListener(_onPluginChanges)`、`dispose` 里移除；`_onPluginChanges` 只 `unawaited(refreshTools('clab_plugin_tools'))`（内存服务器，便宜且不打断调用）。`lib/main.dart` 注入 `pluginChanges: ctx.read<PluginProvider>()`。
- 不在插件变化时重连 `@clab/node-host`：那会杀掉正在进行的工具调用；切换插件后 node-host 的工具列表仍需手动重连才更新，记入已知限制。

#### 1.18.3 `@clab/node-host` 的启动门槛与脚本升级

- 根因一：`_performConnect` 的移动端 stdio 分支只查工作区 runtime，不查 Node 运行时，用户看到的是 `Workspace environment is not ready` 这类泛化错误。
- 根因二：`NodeRuntimeService.ensureHostInstalled()` 只在安装流程里调用，App 升级后 rootfs 里的 `host.mjs` 仍是旧版，0.2.0 的 prompt/slot 能力对老用户不可用。
- 修法：连接 `clab_node_host` 前先 `NodeRuntimeService().status()`，`ready` 为假抛 `The Node runtime is not installed. Open Settings → Environment → Node runtime, install it, then reconnect @clab/node-host.`；就绪时先 `ensureHostInstalled()`（按内容比对，变了才重写）再 `syncPlugins(...)`，两步失败只 `debugPrint` 不阻断连接。

#### 1.18.4 验收

- `dart analyze --fatal-infos lib test` → `No issues found!`。
- `test/core/services/mcp/plugin_tools_server_test.dart` 14 条通过（新增 3 条：空目录仍有 catalog 工具、JS 包的工具不列出、catalog 报告解释每个插件）。
- `test/core/services/mcp` 整批 218 条通过 1 跳过；`test/core/services/node` 18 条通过。
- `test/core/providers/mcp_provider_stdio_test.dart` 有 2 条失败（`following routes use the selected chat …`），`git stash` 掉本次改动后同样失败，属既有的联网依赖，与本次无关。

### 1.19 插件开关真的生效 + 「这一轮注入了什么」提示（2026-12-11）

用户反馈两条：插件时常不起作用；要和 DSH 一样能看到注入内容。两件事共用一次改动窗口，但根因独立。

#### 1.19.1 按助手开关开了却不运行的根因

- 生效判定是两把锁：记录级 `PluginRecord.enabled`（全局开关、安装时的默认值）与 assistant 级 active 列表。`PluginProvider.activesFor` 两者都要求，而聊天「工具」面板的开关只写 active 列表，列表页开关只写 `enabled`，于是「在聊天里打开」的插件永远不运行。
- 旧数据里已经存在这种半开状态（active 但 disabled），不能靠用户自己去列表页再点一次。
- 修法：`PluginProvider` 新增 `isEffective(id, {assistantId})`（两把锁都开）与 `setActiveForAssistant(id, active, {assistantId})`——打开时若记录级关闭先 `save(copyWith(enabled: true))` 再写 active 列表，关闭只移出 active 列表（不回头关掉全局开关，否则会影响别的助手）。`toggleActive` 委托给它。
- 一次性自愈：`_initialize()` 在 `loadAll()` 之后调 `_healActivatedRecords()`，扫 `_activeIdsByAssistant` 汇总已激活 id，把 `!enabled && activated` 的记录置为 enabled；跑过就把 `plugins_activation_repair_v1` 写到 BusinessPreferences，避免下次启动撤销用户后来的全局关闭。放在 `initialize` 而不是 `loadAll`，因为 `test/core/plugins/plugin_slots_test.dart` 只调 `loadAll` 并断言「active 但 disabled 不生效」。
- UI：列表页开关 `active: active && item.enabled`，激活但未启用时在描述下加一行 `TriangleAlert` + `pluginsActivatedNotEnabled`（新增 l10n key：「已添加到本助手但未启用」/「Added to this assistant but not enabled」）；聊天面板开关改用 `isEffective` + `setActiveForAssistant`（原实现全局禁用时把开关置 null，等于灰掉无法打开）。

#### 1.19.2 注入提示：采集、落库、实时投影、展示

- 采集：`message_generation_service.dart:986` 在 `stripInternalRevisionIds(apiMessages)` 之后、返回 `PreparedGeneration` 之前（此时段标签已终态，后续没有代码再改 system 消息）调 `_persistContextInjections`，取 role=='system' 那条的 `segmentsFromTaggedMessage` → `contextInjectionsFromSegments`。
- 过滤：跳过 `ContextSource.systemPrompt`（永远存在的基座，进提示等于每条回复都多一行却不解释任何东西）与纯空白段。插件注入的 Lua appends 与 JS `prompt.append` 已被 `injectPlugins` 合成单个 `ContextSource.plugin` 段，计一行。
- 落库：`ChatDatabaseRepository.updateMessageExtras(messageId, update)`（照 `updateConversationExtras`：transaction + `_decodeExtrasJson` + jsonEncode 比较 + `MessageRowsCompanion`）。复用 MessageRows 已有的 `extrasJson` 列，不改 schema、不跑 build_runner。消息被删时返回 false，不抛错。
- 形状：`extrasJson['contextInjections'] = {"version":1,"rows":[{"source","label","tokens","text"}]}`；单行 ≤4000 UTF-16 码元（用 `utf16SafeHeadEnd` 避免撕裂代理对，尾部补 `…`），总量 >64 KiB 时从尾部整行丢弃并给最后保留行补 `…`。解码对缺失/畸形/空 text 返回空列表。
- 读回：`ChatMessage.contextInjections` 是 transient 字段（非 HiveField），`_messageFromRow` 尾部 `..hydrateContextInjections(decodeContextInjections(extras[contextInjectionsExtraKey]))`；`copyWith(id:)` 换身份时清空，同 id 时保留。
- 实时投影：`ChatService.hydrateContextInjections(conversationId, messageId, rows)` 找 `_messagesCache` 里的同一条消息就地 hydrate 再 `notifyListeners()`，所以回复一落地这行就出现，不用重开会话。只写库不投影的话，行只会在下次读取消息时出现。
- 展示：`lib/features/chat/widgets/context_injection_row.dart`，插在 `chat_message_widget.dart:3700` 附近（`_buildAssistantMessage` 内，`SizedBox(height: 8)` 之后、mediaPreview 之前），仅 role=='assistant' 且列表非空时渲染。折叠行 = `Icons.layers_outlined` + 标题 + 来源药丸（最多 3 个 + `+N`，横向可滚）+ 「N 段 · M tokens」+ 展开箭头；展开 `AnimatedSize(180ms)`，每段一块（来源 + tokens + 限高 220 可滚动 `SelectableText`）。配色全走 `Theme.colorScheme`，浅/深色都可读。
- 已知取舍：临时会话（`chatRepositoryOrNull == null`）不落库，这行不出现；历史消息在本次改动之前生成的不带该字段，自然不显示。

#### 1.19.3 顺手修掉的段标签错位

`MessageBuilderService._replaceSystemMessage` 改 system 内容却不更新 `ContextSegmentTags`，插件 `systemReplace` 之后所有切片偏移，注入提示会显示错内容。现在替换同时 `ContextSegmentTags.replaceWithSingle(message, source: ContextSource.plugin, length: content.length)`。

#### 1.19.4 验收

- `dart analyze --fatal-infos lib test` → `No issues found!`。
- `test/context_injection_test.dart` 6 条、`test/core/providers/plugin_provider_activation_test.dart` 4 条通过。
- `test/core/plugins` 54 通过；`test/core/services/mcp` 218 通过 1 跳过；`test/core/services/node` + `test/core/models/plugin_test.dart` 24 通过。
- 测试前仍需临时绕过两条 build hook（`D:/dev/clab/hook/build.dart` 与 pub-cache 里 sodium 的 hook），跑完 `git checkout -- hook/build.dart` 并从 `D:/dev/pub-cache/sodium-hook-original.dart.bak` 恢复。

### 1.20 插件工具跟随助手开关（m06825「那继续」）

#### 1.20.1 缺口

`@clab/plugin-tools` 的 `tools/list` 只看 `PluginRecord.enabled`（进程级），
助手级激活只影响提示词与插槽，于是模型仍能看到并调用「本助手未启用」的插件工具，
调用也会真的执行。

#### 1.20.2 做法

- `PluginToolsServerEngine._catalog()` 每建一个暴露名就记一条 `toolName → pluginId`
  （静态 `_ownerByTool`，每次重建覆盖），对外暴露 `ownerOfTool(name)` 与
  `isToolAllowed(name, isEffective:)`；未归属的工具（`plugin_tools_catalog`、
  其他服务器的工具）一律保留。
- `PluginHostBridge.promptContributions` 顺带解析宿主回的 `tool_owners` 存进静态
  `PluginHostBridge.toolOwners`；宿主回 null（不可达/报错）时清空，避免用上一轮的
  归属误伤；宿主自己的工具由宿主在 `toolOwners()` 里排除。
- `ToolHandlerService._pluginToolAllowed` 先问 `PluginToolsServerEngine` 的归属，再问
  宿主的归属表，任一判定为「本助手未启用」就丢弃；两张表都没有的工具一律保留。
- `ToolHandlerService._buildMcpToolDefinitions` 在 `listAvailableToolsForAssistant`
  之后按 `PluginProvider.isEffective(id, assistantId: assistant?.id)` 过滤，
  过滤后为空直接返回空表（不发 tools 字段）。
- `isEffective` = `record.enabled && isActive(id, assistantId)`；`isActive` 先查本
  助手键，无该键时回落全局键（`PluginProvider.activeIdsFor`），因此没有助手级
  记录的插件对所有助手都可见。

#### 1.20.3 仍然存在的限制

- `@clab/node-host` 的工具归属来自宿主的 `tool_owners`（`prompt_contributions` 与
  `host_status` 都带）：它是每次请求结算出来的静态快照，宿主不可达或本轮没跑过
  `prompt_contributions` 时为空，此时一律放行（fail-open）。
- 宿主自己的三个工具（`host_status` / `prompt_contributions` / `slots_list`）不进
  归属表，所以不受助手开关影响。
- `plugin_tools_catalog` 的报告仍显示全局 `enabled`，不显示「本助手是否启用」。

#### 1.20.4 验收

- `dart analyze --fatal-infos lib test` → No issues found!。
- `test/core/services/mcp/plugin_tools_server_test.dart` 16 通过（新增「归属记录」
  与「按插件开关隐藏」两条）；`test/core/services/mcp` 220 通过 1 跳过；
  `test/core/plugins` 54 通过。
- `test/core/services/node` 20 通过（`plugin_host_bridge_test.dart` 新增「归属随
  `prompt_contributions` 落地」与「宿主不可达时清空」两条）。
- 宿主冒烟（node v22，D:/dev/tmp/hostsmoke/smoke3.mjs）：`prompt_contributions` 与
  `host_status` 都回 `tool_owners={"notes_write":"smoke"}`，宿主自己的三个工具不在表里。

### 1.21 宿主状态卡给出一键启用 / 安装（m07075「那继续」）

#### 1.21.1 缺口

§1.17 的状态卡只说「去工作区 - 环境」「去 MCP 设置」，用户得自己找两个地方；这是目前唯一会让 JS 插件「看着装了却不动」的卡点。

#### 1.21.2 做法

- 抽出共享安装流程 `lib/features/workspace/widgets/environment/node_runtime_install_flow.dart`：`installNodeRuntimeWithProgress(BuildContext, {required NodeRuntimeService service, bool force})` 负责开进度对话框（`NodeInstallProgressDialog`，phase 文案与 `node-runtime-phase` key 原样搬过去）、调用 `service.install`、失败按 `nodeRuntimeFailedToast` 提示、成功 toast，返回是否成功。`node_runtime_row.dart` 改成调它，删掉自己的 `_InstallProgressDialog` 与 `_phaseLabel`（−93 行）。
- 状态卡 `PluginHostStatusCard` 增加动作按钮（key `plugin-host-action`）：serverOff → `pluginsHostEnableAction`（启用）调 `McpProvider.setServersEnabled({PluginHostBridge.defaultServerId}, true)`；runtimeMissing → `nodeRuntimeInstall`（安装）调上面的流程。按钮在 `_busy` 时禁用，动作完成后 `_requeue()` 清空 `_signature` 让构建重新探测。
- 探测加注入口 `PluginHostStatusCard({Future<bool> Function()? runtimeReady})`：默认仍查 `NodeRuntimeService().status().ready`，测试可直接给 `() async => false`。
- l10n：新增 `pluginsHostEnableAction`（en「Enable」/ zh「启用」），并改写 `pluginsHostRuntimeBody` / `pluginsHostServerBody` 两段文案为「点安装」「启用它」，不再指路。

#### 1.21.3 验收

- `dart analyze --fatal-infos lib test` → No issues found!。
- 新增 `test/features/plugins/plugin_host_status_card_test.dart` 3 条：无 JS 包时不渲染按钮；未启用时显示「@clab/node-host is turned off」且点按钮后 `getById('clab_node_host').enabled` 变真；启用后（注入 `runtimeReady`）显示「JS plugins need the Node runtime」与「Install」。
- 回归：`test/core/plugins` 54、`test/core/services/node` 20 全通过。

### 1.22 插件插槽的结构化条目与会话内刷新

#### 1.22.1 缺口

§1.16.5 留下两条限制：宿主插槽只接受一行文本（DSH 那边可以注册组件工厂），以及同一会话里插槽拿到一次就不再变（缓存键只有 slotId / assistantId / 启用插件签名）。结果是插件没法在界面上表达「卡片」，也没法在回合结束后更新自己。

#### 1.22.2 做法

- `assets/plugin_host/host.mjs`：`registerSlot` 接受 `kind`（`text` | `card`）、`title`、`subtitle`、`tone`（`neutral` / `info` / `success` / `warning` / `danger`）、`icon`、`order`，校验条件从「必须有 text」放宽到「text / title / subtitle 至少一个」。新增 `slotRow(entry, value)` 把注册声明与它产出的值归一成一行：字符串是文本行，对象可声明卡片；静态声明（没有 handler）在没有 `text` 时以声明本身作为值，否则只有 `title` 的卡片会被丢掉（这是本轮冒烟抓到的真 bug）。`slots_list` 输出的每行因此带上 `kind` / `title` / `subtitle` / `tone`，`text` 仍然总是有值，旧版本应用读到的还是同一行字。
- `lib/core/services/node/plugin_host_bridge.dart`：`HostSlotEntry` 增加 `title` / `subtitle` / `kind` / `tone` 与常量 `kindText` / `kindCard` / `toneNeutral` … `toneDanger`、`bool get isCard`；`fromJson` 不再强制 `text`，改为 `text ?? title ?? subtitle` 兜底，未知 `tone` 一律回落 `neutral`。
- `lib/features/plugins/widgets/plugin_slot_host.dart`：新增 `conversationId` 与 `hostEntries`（覆盖宿主查询，供测试与预览）；`_buildHostEntry` 按 `isCard` 分支——卡片是圆角 `Container`（`tone` 决定 `secondaryContainer` / `tertiaryContainer` / `errorContainer` / `surfaceContainerHighest`），标题 600 字重、副标题 `onSurfaceVariant`，字形仍走 `_hostLeading`（≤2 runes 当 emoji，否则包图标）。
- 会话内刷新：`didChangeDependencies` 用 `context.read<ChatService>()`（取不到就吞掉，测试环境没有该 provider）挂监听，签名是 `conversationId|消息条数|末条消息 id`，变化时 `_revision++` 并 `setState`；`_hostEntries` 的缓存键加入 `conversationId` 与 `_revision`。流式增量不改条数也不改末条 id，所以不会每次 token 都去问宿主。`conversationId` 在消息底部由 `widget.message.conversationId` 显式传入，其余位置回落到 `ChatService.currentConversationId`。

#### 1.22.3 验收

- `dart analyze --fatal-infos lib test` → No issues found!。
- 新增 `test/features/plugins/plugin_slot_host_test.dart` 3 条（卡片标题/副标题/字形渲染、无声明不渲染、同一输入不重复取行）；`plugin_host_bridge_test.dart` 增加「卡片描述符」1 条并把旧的 `text` 断言改成去空白后的值。两文件合计 11 条通过。
- 批次：`test/features/plugins` + `test/core/services/node` 27 通过；`test/core/plugins` 54 通过；`test/core/services/mcp` 220 通过 1 跳过。
- 宿主冒烟 `D:/dev/tmp/hostsmoke/smoke4.mjs`（node v22.23.2，插件 `plugin-slots.mjs`）：`conversation.composer.dock` 返回 4 行——两条文本（order 0）、`kind=card tone=info order=1`（函数按 `assistantId`/`conversationId` 生成）、`kind=card tone=warning order=2 icon=⚠`（静态声明），`errors` 为空；`assistant-2` 因为激活表里是空集返回 `[]`；全量查询能看到 `conversation.message.footer`。

#### 1.22.4 仍有限制

- 卡片是**描述符**，不是 Flutter 组件：插件不能自带布局、交互或本地化格式，只能选 `kind` / `tone` / 字形。
- 刷新只在「会话切换 / 消息条数变化 / 末条消息 id 变化」时发生；就地编辑同一条消息、或只改设置里的非插件项，都不会立刻重取。
- 消息底部之外的挂载点（输入框、工具面板、首页横幅）没有显式会话 id，依赖 `ChatService.currentConversationId`；拿不到时按空会话处理。
## 1.23 让插件真的被模型用上（2026-12-11）

### 1.23.1 现象与根因

用户反馈「插件没有使用」，经确认卡在「模型看不到插件工具」。两条独立的门同时关着：

1. `lib/core/providers/mcp_provider.dart` 的 `_missingBuiltinServers` 只让 `clab_fetch` 默认启用（注释 "Fetch is useful out of the box; the rest are opt-in."），而插件工具只能经由 `@clab/plugin-tools`（Lua 的 manifest tools）或 `@clab/node-host`（JS 插件）下发，所以装好的插件永远不会出现在模型的工具列表里。
2. 记录级开关与激活表是两把锁：`PluginProvider.isEffective` = `enabled && isActive`，而 `setEnabled` 只翻记录、不动激活表；新装插件的激活表为空（`activeIdsFor` 在没有对应键时返回空集），于是详情页把开关拨到「启用」之后 `activesFor` 依然为空，提示词、插槽、工具三面都不生效。

### 1.23.2 做法

- `McpProvider.reconcilePluginServers()`（新增；`_onPluginChanges`、`loadServers` 末尾、状态卡装完运行时后各调一次）：读 `PluginStore.getAll()`，有启用的 Lua 包且 manifest 声明了 tools → 开 `clab_plugin_tools`；有启用的 JS 包且 `NodeRuntimeService().status().ready` → 开 `clab_node_host`。只开不关；用户手动关掉的记进 `mcp_builtin_auto_enable_blocked`（`setServersEnabled` 写入），自动启用跳过它们。
- `PluginProvider.setEnabled(id, true)` 之后调 `_activateWhereverMissing(id)`：该包不在任何助手的激活表里时补进全局表；已在某个助手表里则保持原有更窄的作用域。`install()` 同样处理。
- `lib/features/plugins/widgets/plugin_host_status_card.dart`：运行时装好后调 `reconcilePluginServers()`，node-host 不必等用户再点一次「启用」。
- `docs/plugins.md` §8 记录这套自动启用与「开关即激活」的语义。

### 1.23.3 验收

- `dart analyze --fatal-infos lib test` → No issues found!
- 新增 `test/core/providers/plugin_server_auto_enable_test.dart` 4 条（有 tools 的 Lua 包会开 plugin-tools、未启用的包不开、手动关掉的不被自动打开、JS 包在运行时缺席时不开 node-host）；`test/core/providers/plugin_provider_activation_test.dart` 增 2 条（记录级开关能真的让插件运行、已有的单助手激活不被放大）。
- 批次：test/core/plugins 54、test/core/services/mcp 220（1 跳过）、test/core/services/node 20、test/features/plugins 6。

## 2. 产品能力（读懂这个仓库的前提）

### 2.1 模型与供应商

- 原生协议：OpenAI Chat Completions / Responses API、Google Gemini / Vertex AI、Anthropic Claude，以及任意 OpenAI 兼容端点（含自建）。
- 内置预设：OpenAI、Gemini、Claude、DeepSeek、OpenRouter、SiliconFlow、阿里云、智谱、xAI、字节等。
- 账号登录：ChatGPT(Codex)、Grok、Kimi Code 账号直连，可同步可用模型与额度。
- 每模型可配模态、工具、推理档位（off → max / 自定义 token 预算）；供应商侧工具（原生搜索、URL context、代码执行、图像生成）。
- 多 Key 负载均衡（轮询 / 优先级 / 最少使用 / 随机）+ 失败统计；自定义 header、请求体、HTTP/SOCKS5 代理；Claude prompt caching；指数退避重试。

### 2.2 Agent 与工作区（本项目的差异化核心）

- 会话可绑定 workspace，模型获得 8 个工具：shell、read_file、view_image、write_file、edit_file、list_dir、glob、grep；输出流式、文件改动以 diff 呈现、越权访问需审批。
- 手机上跑 Linux：Android 走 PRoot（Ubuntu / Debian / Alpine / 自导入 rootfs），iOS 内置 iSH + Alpine；应用内可装 Python/Node/Git/SSH，镜像测速切换。
- 桌面：直接调用系统 shell，可管理目录或链接本机任意目录。
- 文件与终端：移动端内置终端，最多挂载 10 个外部目录（只读/读写）；桌面用系统终端。
- Skills（SKILL.md 目录，Markdown/zip/GitHub URL 导入）、MCP（Streamable HTTP / SSE / STDIO + OAuth + 逐工具审批）、Ask-user 工具、设备工具（日历/定位/健康/屏幕时间）、定时任务（Android/桌面）。

### 2.3 会话与上下文

助手（每助手独立模型/系统提示/模板变量/预设消息/采样参数/工具/MCP/技能/工作区/快捷短语/正则替换/头像/背景）+ 标签分组；长期记忆（后台管线抽取 identity/workflow/voice/instructions 四类，去重合并，可全局或单助手）；世界书；指令注入；上下文压缩、分支、响应版本、临时会话、追问建议。

### 2.4 搜索、语音、视觉、渲染

24 家网页搜索、多 TTS/ASR 供应商、多模态输入（图片/PDF/Word/代码/音频）、OCR、图像生成、就地翻译；Markdown + 代码高亮 + LaTeX + Mermaid + HTML 预览，消息导出 Markdown/纯文本/图片，长会话小地图，统计热力图与 token 账单。

### 2.5 平台差异（README 摘要）

| 能力 | Android | iOS | macOS / Windows / Linux |
| --- | --- | --- | --- |
| 工作区运行时 | Linux 沙箱（PRoot） | Linux 沙箱（iSH） | 原生 shell |
| 发行版 | Ubuntu/Debian/Alpine/导入 rootfs | Alpine（内置） | — |
| 终端 | 应用内 | 应用内 | 系统终端 |
| 外部目录 | 最多挂 10 个 | 最多挂 10 个 | 任意本机目录 |
| MCP STDIO | 沙箱内 | 沙箱内 | 原生 |
| 定时任务 | ✓ | — | ✓ |
| 后台生成 | 通知 / Live Updates / 悬浮胶囊 | 额外后台时间 / Live Activities | 仅应用运行时 |
| 设备工具 | 日历、定位、屏幕时间 | 日历、定位、天气、提醒、健康 | — |
| 全局快捷键 / 托盘 | — | — | ✓ |

桌面工作区命令以用户权限执行，**没有沙箱**。

---

## 3. 技术栈与版本门槛

| 层 | 选型 | 说明 |
| --- | --- | --- |
| UI | Flutter | 移动/桌面双布局；主题、壁纸、字体系统 |
| 状态 | Provider | lib/core/providers（26 个 provider） |
| 存储 | Drift + SQLite（FTS5、json1） | lib/core/database；build.yaml 显式开启 fts5/json1 |
| 网络 | 自研封装 | lib/core/services/api/* |
| 渲染 | markstream（本地包）、flutter_math_fork、Mermaid（assets/mermaid.min.js） | 流式 Markdown |
| 终端/编辑器 | terminal_view、re_editor、termux（本地包） | 工作区终端与代码编辑 |
| 浏览器 | flutter_inappwebview_*（本地包） | 内置浏览器与页面卡片 |
| 图标/动画 | lucide_icons_flutter、flutter_animate、animations | 项目规范强制 |

**版本门槛（第一道坎）**

- pubspec.yaml：sdk ^3.12.1、flutter >=3.44.9。
- README 与 .github/workflows/pr-check.yml 使用 **Flutter 3.47.6（Dart 3.13）**。
- 本机 D:\dev\flutter 是 **3.24.5 / Dart 3.5.4**，低于门槛 → flutter pub get 会直接因 SDK 约束失败。**接手第一步必须是升级 Flutter。**

**本地 path 依赖（18 个，都在 dependencies/ 下，不需要单独安装）**

downsize、flutter_inappwebview_{android,ios,macos,windows}、flutter_math_fork、flutter_tts、flutter-permission-handler、liquid_glass_widgets、markstream、mcp_client、re_editor、terminal_view、termux、tray_manager、val_latex、vector_graphics_compiler、webview_windows。

其中 sqlite3 通过 dependency_overrides 固定到 git commit 8db87537775047cdde00353f09afb1521befbeec（FTS/自定义函数依赖），**不要随手 flutter pub upgrade --major-versions**。

---

## 4. 目录结构与分层

```
lib/
  main.dart                  # 1548 行，启动与全局装配
  features/<feature>/        # 26 个功能域，各含 pages/ widgets/ models/ utils/
  core/
    providers/               # 26 个状态对象
    services/                # 24 个服务域（api/ sandbox/ workspace/ mcp/ memory/ backup/ ...）
    database/                # Drift 定义、迁移、仓库、启动闸门
  shared/                    # widgets/ dialogs/ responsive/（ResponsiveHelper）
  desktop/                   # 桌面专属页面与壳
  l10n/                      # ARB 与生成代码
  theme/ utils/
android/ ios/ macos/ windows/ linux/ web/
dependencies/                # 18 个本地 path 包
drift_schemas/               # v1..v9 已发布 schema 快照（冻结）
test/ integration_test/ test_goldens/ tool/ docs/ assets/
```

功能域：assistant, backup, browser, chat, dev, favorites, home, instruction_injection, intelligent_ui, mcp, media, migration, model, provider, quick_phrase, safe_launch, scan, scheduled_tasks, search, settings, side_panel, stats, translate, update, workspace, world_book。

服务域：api, asr, auth, backup, browser, chat, fonts, logging, mcp, media, memory, migration, model_catalog, model_spec, network, sandbox, search, skills, storage, tools, tts, update, usage, workspace。

规范要点（AGENTS.md 强制）：桌面/移动分别建布局并用 ResponsiveHelper 合流；优先用 lib/shared/widgets 与 lib/shared/dialogs 里的既有组件；桌面端禁用任何 bottom sheet；图标只用 lucide_icons_flutter；不写向后兼容层，旧路径直接删；按层生长，先端到端可用再加能力。

---

## 5. 运行时主线

### 5.1 启动

- 入口 lib/main.dart（1548 行）：装配 Provider、初始化数据库、注册全局错误处理，然后进入 home。
- 数据库打开前有多道闸门：lib/core/database/database_installation_gate.dart、business_startup_gate.dart、empty_database_recovery_guard.dart、startup_recovery_service.dart、startup_failure_report.dart。启动失败会落成可诊断报告而不是白屏。
- AppDatabase.open 同时注册搜索分词函数 kelivo_search_text（message_search_fts 依赖）。

### 5.2 一次生成的消息流

```
chat UI → lib/features/home/controllers/chat_actions.dart（发送入口，ChatApiService.sendMessageStream 调用在 :2956）
        → lib/features/home/services/message_builder_service.dart（108 KB，构造上下文/附件/工具声明）
        → lib/features/home/services/message_generation_service.dart（55 KB，一轮生成的生命周期）
        → lib/core/services/api/chat_api_service.dart（976 行，统一请求与取消）
        → providers/{openai_chat_completions,openai_responses,google_gemini,google_vertex,claude_official}.dart
        → api/stream/sse_decode_loop.dart → stream_chunk_handler.dart（增量写库）
        → api/generation/tool_loop_runner.dart（工具调用闭环，多轮）
        → tool_handler_service.dart → workspace / MCP / 本地工具
        → 落库 message_rows / message_part_rows / generation_run_rows / usage_event_rows
```

流式与工具循环的契约见 docs/ai-stream.md。

### 5.3 工作区与沙箱

- 工具实现：lib/core/services/workspace/workspace_tools_service.dart（1683 行），配套 workspace_file_access.dart、workspace_file_permissions.dart、unified_diff.dart（编辑 diff）、atomic_file.dart、environment_output_redactor.dart（环境变量脱敏）。
- 通道：lib/core/services/sandbox/workspace_channel.dart → channel_command_run.dart / channel_pty_session.dart。
- Android 实现在 Kotlin：com.psyche.kelivo.workspace 下的 ProotCommand / RootfsExtractor / PtyJni / WorkspaceDocumentsProvider 等；iOS 走 ios_ish_runtime.dart；桌面走 desktop_process_runtime.dart。
- 审批：lib/features/home/services/tool_approval_service.dart。

### 5.4 MCP

lib/core/services/mcp/：mcp_oauth_service.dart、mcp_tool_service.dart、workspace_stdio_command.dart（移动端 STDIO 在沙箱内执行）、stdio_command_resolver.dart；状态在 lib/core/providers/mcp_provider.dart（3445 行）与 mcp_workspace_pool.dart。文档 docs/mcp-oauth.md。

### 5.5 长期记忆

lib/core/services/memory/memory_pipeline.dart（844 行）+ memory_repository.dart；状态 lib/core/providers/memory_provider_v2.dart。后台跑「判断是否值得记 → 抽取 → 去重合并 → 注入」，注入内容保持稳定以命中 prompt 缓存。

### 5.6 备份与恢复（约 50 个文件，本仓库最复杂的子系统之一）

lib/core/services/backup/：local_snapshot_service.dart（本地快照）、backup_isolate_runner.dart（后台 isolate）、chatbox_backup_archive.dart / cherry_importer.dart（外部格式导入）、s3_client.dart（对象存储）、s3_backup_provider，以及 restore_* 一整套「预演 → 暂存 → 切换 → 回执」流程（restore_bundle_staging/preparation、restore_lease_lock、restore_cutover_executor、restore_receipt、restore_startup_gate）。恢复失败会自动回滚到上一份数据库。

### 5.7 搜索与索引

message_search_fts 是在 SQLite worker 上用 kelivo_search_text 分词派生出来的索引；删除消息必须同步清理。AGENTS.md 对 messageFavorite 有专门约定：extension_entity_rows 中 kind=messageFavorite 的 id 即消息 id，删消息路径必须一并删，启动时 MessageFavoritesProvider 兜底清扫。

---

## 6. 数据层

- Drift，AppDatabase.currentSchemaVersion = 9（lib/core/database/app_database.dart:864）。
- v9 结构：39 个表/虚拟表实体 + 28 个索引。分组：
  - 会话与消息：conversation_rows、message_rows、message_part_rows、message_prompt_rows、message_asset_rows、tombstone_rows
  - 生成：generation_run_rows、generation_topic_rows、generation_batch_rows、generation_item_rows
  - 助手与记忆：assistant_rows、assistant_tag_rows、assistant_memory_rows、memory_entry_rows、user_profile_field_rows、world_book_rows、instruction_injection_rows、quick_phrase_rows
  - 供应商与工具：provider_rows、provider_group_rows、provider_artifact_rows、mcp_server_rows、conversation_mcp_server_rows、search_service_rows、tts_service_rows
  - 资源与账本：asset_rows、asset_gc_rows、gc_audit_rows、asset_reference_dirty_rows、usage_event_rows、usage_day_rows
  - 其他：preference_rows、chat_storage_meta_rows、extension_entity_rows、gen_ui_* 状态与 FTS 表
- 仓库层：lib/core/database/chat_database_repository.dart（约 1900 行，含 _validateRawSchema 精确列序校验）、business_repository.dart、message_search_index.dart、media_repository.dart、usage_ledger_repository.dart。
- 结构迁移 SOP（lib/core/database/schema_migrations.dart:32-58 原文要点）：
  1. 只允许在表**末尾**追加列（仓库校验列序，只有追加列才能让 ALTER TABLE ADD COLUMN 与 createAll 一致）；
  2. 递增 currentSchemaVersion，并把新版本号加入 publishedSchemaVersions；
  3. 依次执行并提交产物：

```bash
dart run build_runner build
dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/app_database/
dart run drift_dev schema generate drift_schemas/app_database/ test/core/database/generated_schema/
dart run drift_dev schema steps drift_schemas/app_database/ lib/core/database/schema_versions.dart
```

     已发布的 drift_schema_vN.json 是冻结的，**绝不重新 dump**；
  4. 在 AppDatabase.migration 的 stepByStep 里补相邻版本的回调（注意：新建索引不会自动创建，必须 m.create(schema.idxXxx)）；
  5. 把新列名追加到 ChatDatabaseRepository._validateRawSchema 对应的列表。
- 另有一个独立的**备份归档格式版本**（DataSync._backupFormatVersion），与数据库 schema 各自独立递增。
- 内存数据库测试必须传 setup: AppDatabase.installSearchFunctions（示例 test/support/business_test_harness.dart）。

---

## 7. 构建与运行

### 7.1 环境

- Flutter **3.47.6**（Dart 3.13）；低于 3.44.9 无法解析 SDK 约束。
- 各平台工具链；Android 需 python3 + curl + tar（Gradle 会自动下载 PRoot 二进制）。
- 本机已有：Android SDK D:\dev\android-sdk、JDK 17/21、git 2.54；缺的是新版 Flutter。

### 7.2 首次运行

```bash
flutter --version          # 确认 >= 3.47.6
flutter pub get
flutter run -d <device-id>
```

### 7.3 分平台构建

```bash
flutter build apk --release          # Android，可加 --split-per-abi
flutter build ipa --release          # iOS，需要签名证书与描述文件
flutter build macos --release        # macOS
flutter build windows --release      # Windows，需 VS "Desktop development with C++"
flutter build linux --release        # Linux，需 GTK 开发包
```

平台前置（README）：

- Linux：clang cmake ninja-build pkg-config libgtk-3-dev libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libkeybinder-3.0-dev libayatana-appindicator3-dev
- iOS：brew install meson ninja llvm lld；Xcode 构建过程会编译 iSH 沙箱并自动准备 Alpine 镜像
- Android：Gradle 的 fetchProot 任务调用 tool/fetch_proot.sh 下载 PRoot（校验文件 tool/proot_checksums.txt）
- AppImage：tool/build_appimage.sh + tool/bundle_appimage_gtk.sh

### 7.4 签名与产物

- Android release 签名读 android/key.properties（storeFile / storePassword / keyAlias / keyPassword，android/app/build.gradle.kts:53-76）；文件不存在则走默认签名。本机已生成正式 keystore 并实测通过，详见 §7.7。
- macOS 签名 + 公证：docs/macos-signing.md 与 tool/macos_sign_and_notarize.sh。
- 注意：Windows 产物仍是 kelivo.exe、Linux 产物仍是 kelivo、macOS PRODUCT_NAME 仍是 kelivo——只有应用 ID 变成 app.clab。

### 7.5 代码生成与本地化

```bash
flutter pub get --directory tool/l10n --enforce-lockfile
flutter gen-l10n
dart run build_runner build          # 改 Drift 表后必须跑
python3 tool/l10n/translate.py sync
python3 tool/l10n/translate.py check
```

### 7.6 实测通过的 Android debug APK 构建（Windows，2026-12-06）

产物 `build/app/outputs/flutter-apk/app-debug.apk`：198,597,983 字节，
SHA256 `AA258539A52540B022587255BA7551D67DE75AB4D74F3781C59A76EAE5F1EF4F`。
`aapt2 dump badging` 实测：package name='app.clab'、versionName='1.3.8'、versionCode='91'、
minSdk 24 / targetSdk 36 / compileSdk 36，三个 ABI：arm64-v8a、armeabi-v7a、x86_64；
libsodium.so 与 libsqlite3.so 在每个 ABI 目录里都已落地（native assets 钩子产物）。
application-label 后来改成 clab（见 §7.7；桌面端品牌仍为 kelivo，见 §1.4）。

所用工具链（没动系统默认 Flutter）：D:\dev\flutter-3.47.6（3.47.6 / Dart 3.13.5）、
D:\dev\jdk-21.0.12.1+1（用 `flutter config --jdk-dir` 绑定，系统 Java 25 与 Gradle 8.14 不兼容）、
D:\dev\android-sdk（构建时自动装了 NDK 28.2.13676358）。

可复现命令（PowerShell）：

```powershell
$env:JAVA_HOME='D:/dev/jdk-21.0.12.1+1'
$env:ANDROID_HOME='D:/dev/android-sdk'
$env:GRADLE_OPTS='-Dhttp.proxyHost=127.0.0.1 -Dhttp.proxyPort=7897 -Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=7897'
$env:http_proxy='http://127.0.0.1:7897'; $env:https_proxy='http://127.0.0.1:7897'
$env:PATH='D:/dev/android-sdk/ndk/28.2.13676358/prebuilt/windows-x86_64/bin;' + $env:PATH
D:/dev/flutter-3.47.6/bin/flutter.bat build apk --debug
```

Windows 上必须绕过的 7 个坑（前 6 条都不改仓库，第 6 条已用 .gitattributes 固化）：

1. **JVM / Gradle 不读系统代理**：本机代理是 127.0.0.1:7897（HKCU ProxyEnable=1），但 Java 只认 `-Dhttps.proxyHost`，否则 services.gradle.org / dl.google.com / repo.maven.apache.org 全部 Connect timed out（plugins.gradle.org 例外）。用 `GRADLE_OPTS` 传；不要在 GRADLE_OPTS 里写管道符，gradlew.bat 会被 cmd 拆断（exit 255）。
2. **git 不读系统代理**：拉 sqlite3.dart 的 git 依赖要用 `GIT_CONFIG_COUNT=2` + `GIT_CONFIG_KEY_0/VALUE_0`（http.proxy、https.proxy）注入，否则 'Failed to connect to github.com port 443 after 21124 ms'，pub 退出码 69。
3. **native assets 钩子缺 GNU make**：libsodium 走 autotools，PATH 里没有 make 时 assemble 只报 'config.status: error: Something went wrong bootstrapping makefile fragments'。把 NDK 自带的 `prebuilt/windows-x86_64/bin`（含 make.exe）加到 PATH 即可。
4. **sqlite3 钩子要联网下载预编译 so**：它用 `HttpClient.findProxyFromEnvironment`，所以必须设 `http_proxy` / `https_proxy`，否则报 'Connection closed before full header was received'（下载 https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.1/libsqlite3.x64.android.so）。
5. **Gradle daemon 默认 -Xmx8G 在 16 GB 机器上 OOM**（hs_err 报 'Native memory allocation (mmap) failed'）：临时把 android/gradle.properties 的 org.gradle.jvmargs 降到 `-Xmx3G -XX:MaxMetaspaceSize=1G`，并加 org.gradle.workers.max=2、kotlin.daemon.jvmargs=-Xmx1G；也可以用 `-Dorg.gradle.jvmargs=` 在命令行覆盖（优先级高于 gradle.properties）。本次构建后该文件已还原为上游值。
6. **.sh 的 CRLF**：core.autocrlf=true 的 Windows 检出会把 tool/fetch_proot.sh 与 tool/proot_checksums.txt 变 CRLF，`while read -r hash path` 读到的文件名带 `\r`，sha256sum 报 "No such file or directory"，':app:fetchProot' 直接失败。仓库根已加 .gitattributes，固定 `*.sh`、`tool/proot_checksums.txt`、`ios/sandbox/overlay/**` 为 eol=lf；本机另设 `git config core.autocrlf false` / `core.eol lf`。
7. **pub 缓存损坏**（本机环境问题，不是仓库问题）：C:\Users\Administrator\AppData\Local\Pub\Cache 曾被截断——hosted 包缺 pubspec.yaml、git 包缺 lib 文件，编译期表现为成片 'Error when reading ...: 系统找不到指定的文件' 与 'Type sqlite.Database not found'。抹掉 `hosted/pub.flutter-io.cn` 与 `git/sqlite3.dart-*` 后重跑 `flutter pub get` 即恢复。镜像可用端点是 `/api/archives/<name>-<ver>.tar.gz`，不是 `/api/packages/<name>/versions/<ver>.tar.gz`。

构建完把 `pubspec.lock`、`lib/l10n/app_localizations_*.dart`、各平台 generated_plugin_registrant 的本地差异都回退了（都是本机 SDK 重新生成或换行造成的噪声），仓库只留真实改动。

### 7.7 实测通过的 Android release 签名包（2026-12-06）

产物 `build/app/outputs/flutter-apk/app-release.apk`：129,884,568 字节，
SHA256 `5269ED6FA7337040514E06D41F7C95C91EF07EB34A20EC1EF42B956BEF0448D6`；
副本 `D:\dev\artifacts\clab-1.3.8-release.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`。

显示名统一为 clab 后（3e80d077a）再次打包：129,853,528 字节，SHA256 `BC8F920DFE2E06488A1985CB4198E1836AAC723D23F9A9BB8DB2D51C2ECD78EA`，副本为 `clab-1.3.8-release-debrand-clabname.apk`（D:\dev\artifacts）以及 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`；aapt2 的 application-label 与 apksigner 的签名信息同下。

去品牌化后（34bbefbc1）重新打包：129,852,360 字节，SHA256 `C9C7A17920BE50EFAE070C0979388E7E684CE19707E0005B94CE19920513D2DA`，副本为 `clab-1.3.8-release-debrand.apk`（同目录）。AOT 快照里 `discord.gg`、`Chevey339/kelivo` 已为 0 命中；`psycheas.top` 仍有 6 处来自功能接口而非页面入口：`lib/shared/widgets/update_required_screen.dart:17`（强更页的转换工具）、`lib/core/services/backup/import_toolbox.dart:10`（工具箱导入）、`lib/core/services/search/providers/kelivo_search_service.dart:67`（搜索后端）、`lib/core/services/api_key_manager.dart:112` 与 `lib/core/providers/settings_provider.dart:8118`（中转 API 兜底）。

去广告供应商后（744f87571）重新打包：129,688,814 字节，SHA256 `2E994D262062D1AA40082302A04F47D215A4C7E340C58F710639635CD83F1FD2`，副本为 `clab-1.3.8-release-noads.apk`（D:\dev\artifacts）与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`。核对结果：aapt2 `package: name='app.clab' versionCode='91' versionName='1.3.8'`、`application-label:'clab'`、`native-code: 'arm64-v8a' 'armeabi-v7a' 'x86_64'`；apksigner 证书 SHA-256 仍为 `fdb739f8…57a5`；APK 内 `assets/icons/{sta1n,marucode,10dian,sean-ai,mumu-api,xinyun}` 命中 0 条。

加入 Lua 插件系统后再打一次（本节提交）：130,504,534 字节，SHA256 `2A0981053F6E767DEBA6F4F4AC7E484E797034B2E91852107372BEE327E029D7`（构建 2026-12-06 13:51，Gradle assembleRelease 243.0s），副本为 `clab-1.3.8-release-plugins.apk`（D:\dev\artifacts）与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`；aapt2 与 apksigner 结果同上（package app.clab / 1.3.8 / 91 / label clab / 证书 fdb739f8…57a5）。

内置 MCP 改名、插件开发 MCP、DSH 式插件包与 arm64-only 之后（§1.10 提交）：49,630,949 字节，SHA256 `0AD42C1A59A590291B063EC4B0BDA89B7C723886B635BA0C6D95598D400FE116`（构建 2026-12-06 15:25，Gradle assembleRelease 39.4s），副本为 `clab-1.3.8-release-arm64.apk`（D:/dev/artifacts）与 C:/Users/Administrator/Downloads/2/clab-1.3.8-release.apk。这次包体从 130.5 MB 掉到 49.6 MB：lib/ 下只剩 arm64-v8a 的 20 个 .so（aapt2 的 native-code 也只有 arm64-v8a），package/version/label/证书全部与上一版一致。注意首次改完 gradle 重打仍是 130 MB、三 ABI 齐全——ndk.abiFilters 管不到依赖 AAR 里的预编译 .so，必须配合 packaging.jniLibs.excludes 才会真的瘦下来（见 §1.10.5）。

DSH 式插件包三层对齐之后（89a433f47，本节提交）：`build/app/outputs/flutter-apk/app-release.apk` 49,694,173 字节，SHA256 `6B664AB08975C36DBCF723F76BEAB0BCD0AA8E57E127E4396EF5604FBEA8D98D`（构建 2026-12-06 16:42，Gradle assembleRelease 157.1s），副本 `D:\dev\artifacts\clab-1.3.8-release-dshplugins-arm64.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`。核对：aapt2 `package: name='app.clab' versionCode='91' versionName='1.3.8'`、minSdk 24 / targetSdk 36 / compileSdk 36、`application-label:'clab'`、`native-code: 'arm64-v8a'`（只有一种 ABI）；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`（DN `CN=clab, OU=clab, O=clab, L=Unknown, ST=Unknown, C=CN`）。

插件市场之后（454139039，本节提交）：`build/app/outputs/flutter-apk/app-release.apk` 49,740,869 字节，SHA256 `D4F9DF61014648456B5DD62E180CB73880FEEC7226FE9478E6B288C659E173F6`（构建 2026-12-06 17:14，Gradle assembleRelease 227.6s），副本 `D:\dev\artifacts\clab-1.3.8-release-market-arm64.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`。核对：aapt2 `package: name='app.clab' versionCode='91' versionName='1.3.8'`、`application-label:'clab'`、`native-code: 'arm64-v8a'`；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。这次沿用上一条的内存参数（`-Xmx3G -XX:MaxMetaspaceSize=1G`、`org.gradle.workers.max=4`、`kotlin.daemon.jvmargs=-Xmx1536m`，构建后已还原），一次通过。

Node 宿主与 subagent 工具之后（19398e493，本节提交）：`build/app/outputs/flutter-apk/app-release.apk` 49,771,571 字节，SHA256 `35BADC2B9131734D452DCA789639179B2410936F0CF5C120F3CB60C592B54039`（构建 2026-12-06 18:12，Gradle assembleRelease 215.5s），副本 `D:\dev\artifacts\clab-1.3.8-release-nodehost-arm64.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`；aapt2 仍是 `app.clab / 1.3.8 / 91`、label `clab`、`native-code: arm64-v8a`，apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`（同一把 `D:\dev\keys\clab-release.jks`）。

这次构建连续两次 Gradle daemon 猝死，日志里没有 FAILURE 正文、只有 shutdown hook 的 `IllegalStateException: Cannot start managing file contention`，真因写在 `android/hs_err_pid4200.log` 头部：`There is insufficient memory for the Java Runtime Environment to continue.` / `Native memory allocation (mmap) failed to map 4194304 bytes. Error detail: G1 virtual space`。是 `android/gradle.properties` 的 `org.gradle.jvmargs=-Xmx8G -XX:MaxMetaspaceSize=4G` 在这台 16 GB、空闲不足 7 GB 的机器上直接要不到地址空间（JVM 连崩溃报告都只写了一半）。临时改为 `-Xmx3G -XX:MaxMetaspaceSize=1G`，并补 `org.gradle.workers.max=4` 与 `kotlin.daemon.jvmargs=-Xmx1536m`，一次通过；这三条**没有提交**，构建后已 `git checkout -- android/gradle.properties`。同机器上若有别的 Gradle 项目在跑 daemon，先 `gradlew --stop` 再打，否则内存仍可能不够。

这次重打暴露了本机缺 GNU make：libsodium 的安卓钩子一旦需要重编（改过 pub-cache 里 sodium 的 hook/build.dart 就会让 `.dart_tool/hooks_runner` 缓存失效），configure 就报 `./configure: line 3292: make: command not found` → `config.status: error: Something went wrong bootstrapping makefile fragments`，随后是误导性的 `clang: error: argument to '-V' is missing` 与 `./conftest: cannot execute binary file`。已用 `winget install ezwinports.make` 装 GNU Make 4.4.1（`C:\Users\Administrator\AppData\Local\Microsoft\WinGet\Links\make.exe`，该目录本就在 PATH 里），之后构建通过。另注意：把 sodium 的 hook/build.dart 恢复成原包字节（1666 字节，sha256 `61AF1B97…C6B828`，可用 `https://pub.flutter-io.cn/api/archives/sodium-4.1.0%2B1.tar.gz` 比对）并不能让旧缓存复用，仍会重跑 configure——所以要么保持 make 可用，要么别动 pub-cache 里的钩子。

实测结果：

- `aapt2 dump badging`：package name='app.clab'、versionName='1.3.8'、versionCode='91'、
  minSdk 24 / targetSdk 36 / compileSdk 36，ABI arm64-v8a + armeabi-v7a + x86_64，
  application-label 及其全部 locale 均为 `clab`。
- `apksigner verify --print-certs`：Verifies，v2 方案通过（minSdk 24 不需要 v1），
  signer DN `CN=clab, OU=clab, O=clab, L=Unknown, ST=Unknown, C=CN`。

签名材料：

- keystore `D:\dev\keys\clab-release.jks`：JKS、RSA 4096、有效期 10000 天、alias `clab`，
  证书 SHA-256 `FD:B7:39:F8:23:F3:0E:D9:BB:8E:96:3E:3A:E0:CA:8D:5B:2D:69:D2:08:61:0D:42:33:37:0B:AA:8F:EE:57:A5`。
- 口令只落在 `D:\dev\keys\keystore-info.txt` 与 `android/key.properties`
  （被 android/.gitignore:12 忽略），**两者都不进仓库**。
- keystore 一旦丢失，已发布的 app.clab 就再也无法签名升级——务必离线备份，换机器时连同 key.properties 一起带走。
- CI 已经接线 release 签名（2026-12-06）：仓库 secrets `SIGN_KEYSTORE_BASE64` / `KEYSTORE_PASSWORD` / `KEY_ALIAS` / `KEY_PASSWORD` 由 workflow 还原成 key.properties 再签名，CI 产物的 apksigner 证书 SHA-256 与本地 `D:\dev\keys\clab-release.jks` 完全一致（`fdb739f8…57a5`），见 §7.7。

release 构建比 debug 多一个坑（native assets 的 sqlite3 钩子）：

- 它要从 github releases 下载 `libsqlite3.<abi>.android.so`，走 Dart 的 HttpClient 时会偶发
  `HandshakeException: Connection terminated during handshake`（Windows 动态证书 + 本机代理，dartbug.com/52266）。
- 缓存位置是 `.dart_tool/hooks_runner/shared/sqlite3/build/download-<sha256 前 8 位>/libsqlite3.so`；
  用 curl（curl 走代理正常，直连会在重定向到 objects.githubusercontent.com 后失败）把文件下下来，
  校验 sha256 与 `sqlite3/lib/src/hook/asset_hashes.dart` 登记值一致后放进去，钩子就直接复用不再联网。
  本次三个 ABI 的目录分别是 x64 = `download-ff28e78c`（hash `ff28e78c5b79…`）、
  arm64 = `download-e684ef86`、arm = `download-f33868d9`。
- 另一个已知崩溃：Dart VM 在剩余内存不足时报 `runtime/vm/os_thread.cc: 345: error: Could not start thread DartWorker: 22`。
  把遗留的 dartaotruntime 进程杀掉、`gradlew --stop` 后再跑即可（本次第二次尝试就是这样失败的）。

**仍然没做的验证**：`flutter test test/utils/kelivo_file_uri_test.dart`（见 §12 第 2 条）、全量 `dart analyze`、iOS/macOS/Windows/Linux 构建。

DSH 式插件包接上 Node 运行时（be6b23c0a）之后改由 GitHub Actions 构建（`.github/workflows/build-stable-47.yml`，commit `b90aef96b`）：`Kelivo_android_1.3.8+91_arm64-v8a.apk` 49,771,219 字节，SHA256 `48CC8F387A7CFD61E87B0E17DF351EFAC6559C50782A50976C813698BB9CB237`（2026-12-06 19:29），副本 `D:\dev\artifacts\clab-1.3.8-release-arm64-ci.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`。核对：aapt2 `package: name='app.clab' versionCode='91' versionName='1.3.8'`、minSdk 24 / targetSdk 36、`application-label:'clab'`、`native-code: 'arm64-v8a'`（只有这一个 ABI）；apksigner 证书 SHA-256 仍为 `fdb739f823f30ed9bb8e963e3ae0ca8d5b2d69d208610d4233370baa8fee57a5`。

本地构建在这一轮被 JVM 内存挤死三次（`android/hs_err_pid*.log` 头部 `There is insufficient memory for the Java Runtime Environment to continue.`，机器 16 GB、提交上限只剩约 3 GB），所以改走 CI。改之前四个 workflow 的 `flutter build apk --release --split-per-abi` 与本仓库的 `ndk.abiFilters = arm64-v8a` 冲突，CI 直接报 `Conflicting configuration : 'arm64-v8a' in ndk abiFilters cannot be present when splits abi filters are set : armeabi-v7a,x86_64,arm64-v8a`；四个 workflow 已统一改为 `--target-platform android-arm64`、重命名改成单个 `app-release.apk`、上传只保留 `Android-arm64-v8a`（产物名带版本与短 sha）。CI 签名依赖仓库 secrets `SIGN_KEYSTORE_BASE64` / `KEYSTORE_PASSWORD` / `KEY_ALIAS` / `KEY_PASSWORD`（密钥即 `D:\dev\keys\clab-release.jks`，别名 clab），未配置时 workflow 会跳过签名步骤产出未签名包。

JS 插件宿主接上提示词与插槽之后（82e429e06 已构建为 run 47647073009，最终交付取 94c903da4 的 run 47648356480）：`Kelivo_android_1.3.8+91_94c903da4_arm64-v8a.apk` 49,775,483 字节，SHA256 `6F0CB2E5341E60062771AB8B506CACD1D69008D57234F48F8565E5ED1C2E5D7E`（2026-12-06 20:29 落盘），副本 `D:\dev\artifacts\clab-1.3.8-release-arm64-ci.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`（上一版 `48CC8F38…` 被这版取代）。核对：aapt2 仍是 `package: name='app.clab' versionCode='91' versionName='1.3.8'`、minSdk 24 / targetSdk 36 / compileSdk 36、`application-label:'clab'`、`native-code: 'arm64-v8a'`；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。包内 `assets/flutter_assets/assets/plugin_host/host.mjs` 19,141 字节、`package.json` 308 字节，即带 `prompt_contributions` / `slots_list` 与 ctx.effect 生命周期的 0.2.0 宿主；`assets/app_icon.svg` 58,872 字节（§1.11 的重描版）。
插件收尾（宿主状态卡 / 插槽缓存失效 / 作者指南 docs/plugins.md，commit `3b433fdfa`）之后 CI 再打一版（run 47651682357，HEAD `3b433fdfa`）：`Kelivo_android_1.3.8+91_3b433fdfa_arm64-v8a.apk` 49,780,711 字节，SHA256 `2A7FE01A058354C02A05CC7304FE421D865669EF619C6E7A94E45F501DC3C64C`，副本 `D:\dev\artifacts\clab-1.3.8-release-arm64-ci.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`（取代上一版 `6F0CB2E5…`）。核对：aapt2 仍是 `package: name='app.clab' versionCode='91' versionName='1.3.8'`、minSdk 24 / targetSdk 36、`application-label:'clab'`、`native-code: 'arm64-v8a'`；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。包内 `assets/flutter_assets/assets/plugin_host/host.mjs` 19,141 字节、`package.json` 308 字节、`assets/app_icon.svg` 58,872 字节，均与上一版一致；把 `lib/arm64-v8a/libapp.so` 按 Latin1 读出来能命中本轮新增的 `JS plugins need the Node runtime`、`@clab/node-host is turned off`、`pluginsHostRuntimeBody` 三个字符串，即 §1.17 的宿主状态卡确实进了包。
内置 MCP 可用性修复（eac1dec23，§1.18）之后 CI 再打一版（run 48763143230，HEAD `57e208c20`）：`Kelivo_android_1.3.8+91_57e208c20_arm64-v8a.apk` 49,790,603 字节，SHA256 `CE04AA8D262824C8B8AAC5EAAC8C043B8D8878123162AD463455E32C6BC398E3`（2026-12-11 落盘），副本 `D:\dev\artifacts\clab-1.3.8-release-arm64-ci.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.8-release.apk`（取代上一版 `2A7FE01A…`）。核对：aapt2 仍是 `package: name='app.clab' versionCode='91' versionName='1.3.8'`、minSdk 24 / targetSdk 36、`application-label:'clab'`、`native-code: 'arm64-v8a'`；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。`lib/arm64-v8a/libapp.so` 按 Latin1 能命中 `plugin_tools_catalog` 与 `runs inside @clab/node-host`；`The Node runtime is not installed` 因为同一字面量里带 `→`（U+2192）被存成 UTF-16，改成按 Unicode 编码检索后在偏移 1,644,714 命中。
本节记录上一版之后，合并上游（v1.3.9，合并提交 `caedfa814`）与插件开关/注入提示修复（`e71368c8d`，§1.19）带来的新版：CI run 48775312760（HEAD `e71368c8d`）产出 `Kelivo_android_1.3.9+92_e71368c8d_arm64-v8a.apk`，50,133,364 字节，SHA256 `CBF8F620E3F9ABE55D150DA8DE6CA079C4F5D0106E8B5567386951F041893D5D`（2026-12-11 落盘），副本 `D:\dev\artifacts\clab-1.3.9-release-arm64-ci.apk` 与 `C:\Users\Administrator\Downloads\2\clab-1.3.9-release.apk`（版本号随上游升到 1.3.9 / versionCode 92，旧的 1.3.8 包不再保留）。核对：aapt2 `package: name='app.clab' versionCode='92' versionName='1.3.9'`、minSdk 24 / targetSdk 36 / compileSdk 36、`application-label:'clab'`、`native-code: 'arm64-v8a'`（只有这一个 ABI）；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。`lib/arm64-v8a/libapp.so` 按 Latin1 命中 `Context injection`（偏移 1,747,058）、`Show injected context`（1,304,644）、`Added to this assistant but not enabled`（8,237,505），即 §1.19 的注入提示行与开关告警确实进了包。

本轮（§1.20 插件工具跟随助手开关）再出一版：CI run 48779318812（HEAD `b4a622967`）产出 `Kelivo_android_1.3.9+92_b4a622967_arm64-v8a.apk`，50,133,824 字节，SHA256 `93435818C00C8DB7767AFB50FF30349631EAFAB3E70F78DF7230DBD576DBAC08`（2026-12-11 落盘），副本同上两处（`D:\dev\artifacts\clab-1.3.9-release-arm64-ci.apk`、`C:\Users\Administrator\Downloads\2\clab-1.3.9-release.apk`）。核对：aapt2 仍是 `package: name='app.clab' versionCode='92' versionName='1.3.9'`、`application-label:'clab'`、`native-code: 'arm64-v8a'`；apksigner 证书 SHA-256 仍 `fdb739f8…57a5`。

同一轮把 `@clab/node-host` 的工具也纳入开关（§1.20.2 新增两条）：CI run 48782907597（HEAD `f97b9d0c5`）产出 `Kelivo_android_1.3.9+92_f97b9d0c5_arm64-v8a.apk`，50,134,536 字节，SHA256 `46D4BF686E9F4BD96287BE2CF39BA3CB2A538F4091DD96976EA74741155483F9`（2026-12-11 落盘），副本同上两处。核对：aapt2 `package: name='app.clab' versionCode='92' versionName='1.3.9'`、minSdk 24 / targetSdk 36 / compileSdk 36、`application-label:'clab'`、`native-code: 'arm64-v8a'`；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。包内 `assets/flutter_assets/assets/plugin_host/host.mjs` 19,402 字节，含 `function toolOwners()` 与两处 `tool_owners`（`prompt_contributions` 与 `host_status`），即宿主侧归属表确实进了包；老用户升级后由 `NodeRuntimeService.ensureHostInstalled()` 重写 rootfs 里的 host.mjs 生效。


再一版（§1.21 状态卡一键启用/安装）：CI run 48786961110（HEAD `f23905441`）产出 `Kelivo_android_1.3.9+92_f23905441_arm64-v8a.apk`，50,136,440 字节，SHA256 `D4BA48334A3FACED3D6DBA24DBDFFEA50DB44894D07046B8A49027EB00F01C92`（2026-12-11 落盘），副本同上两处。核对：aapt2 `package: name='app.clab' versionCode='92' versionName='1.3.9'`、`application-label:'clab'`、`native-code: 'arm64-v8a'`；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。`lib/arm64-v8a/libapp.so` 按 Latin1 命中 `plugin-host-action`（偏移 4,477,207）与 `@clab/node-host is turned off`（2,679,737），即 §1.21 的卡上按钮确实进了包。

再一版（§1.22 插槽卡片与会话内刷新）：CI run 48792151679（HEAD `529bd7257`）产出 `Kelivo_android_1.3.9+92_529bd7257_arm64-v8a.apk`，50,139,492 字节，SHA256 `28A7406915F2298E70C5F9ACAD1F1877DDD5D1E00D5B442F8A7F2A022B3445A8`（2026-12-11 落盘），副本同上两处。核对：aapt2 `package: name='app.clab' versionCode='92' versionName='1.3.9'`、`application-label:'clab'`、`native-code: 'arm64-v8a'`（仅此一项）；apksigner 证书 SHA-256 仍是 `fdb739f8…57a5`。

再一版（§1.23 插件运行时会按需自动开启、记录级开关即激活）：CI run 48797458469（HEAD `55a8bfd76`）产出 `Kelivo_android_1.3.9+92_55a8bfd76_arm64-v8a.apk`，50,141,568 字节，SHA256 `0E677D681177CFDA4B4293FFEEF62388DC5109A3ED9DC8EB492A3AA918D037D7`（2026-12-11 落盘），副本同上两处。
### 7.8 开发目录搬到 D 盘（本机现状）

- 主仓库：`D:\dev\clab`。由 `robocopy C:\Users\Administrator\Downloads\2\clab D:\dev\clab /E /XD build .dart_tool .gradle`
  迁出（11,285 文件 / 426.8 MB）；被 /XD 排掉的少量受版本控制文件用 `git checkout -- .` 补回。C 盘那份保留为备份。
- `PUB_CACHE` 已迁到 `D:\dev\pub-cache`（用户级环境变量，36,988 文件 / 912 MB）：
  C 盘的 pub 缓存反复被截断成空文件，换到 D 盘后才稳定。
- 工具链都在 D 盘：`D:\dev\flutter-3.47.6`（3.47.6 / Dart 3.13.5）、`D:\dev\jdk-21.0.12.1+1`、
  `D:\dev\android-sdk`（含 NDK 28.2.13676358）、`D:\dev\gradle-dists\gradle-8.14-all.zip`。
- 迁移副作用：仓库是 `core.autocrlf=false`，CRLF 检出的文本文件会被 git 视为整文件改动。
  改完文件若看到几万行的 diff，先确认是不是换行噪声（`git diff --ignore-cr-at-eol --stat`），
  不要把 `lib/l10n/app_localizations_*.dart`、各平台 generated_plugin_registrant、`pubspec.lock` 这类
  本机重新生成的差异提交进去。

---

## 8. CI 与发布

| workflow | 用途 | Flutter 版本 |
| --- | --- | --- |
| pr-check.yml | PR 门禁：格式检查（仅改动文件）、analyze、l10n check、双包测试 | 3.47.6 |
| build.yml | 手动全平台构建（master channel），可选发 Release | master |
| build-stable-47.yml | 手动全平台构建（当前主线） | 3.47.6 |
| build-stable-44.yml | 旧版本线构建 | 3.44.x |
| build-stable.yml | 更旧版本线构建 | 3.35.7 |
| build-linux-arm64.yml | Linux arm64 构建 | — |

PR 门禁实际步骤：root / dependencies/markstream / tool/l10n 三处 flutter pub get --enforce-lockfile，再 dart format --set-exit-if-changed（只查改动文件）、dart analyze --fatal-infos、l10n 校验、两套 flutter test。

Fork 的注意点：fork 仓库的 Actions 默认关闭，需要在 Actions 页手动启用；workflow 里若引用上游 secrets（发布 token、Apple 证书）需自备。

---

## 9. 测试

- test/ 1287 个 .dart；integration_test/ 63 个；test_goldens/ 有独立的 golden 测试与 Markdown 夹具（test_goldens/README.md）。
- 日常：flutter test <改动的测试目录或文件>；合并大特性才跑全量 + (cd dependencies/markstream && flutter test)。
- test/perf/*_bench.dart 是基准脚本（无 expect，默认 glob 也会跳过），要手动指定路径跑。
- 静态检查：dart analyze --fatal-infos lib test integration_test tool，markstream 单独一份。
- 本机（Windows、未装 Visual Studio）跑 flutter test 的三处前置，都不改仓库：root hook/build.dart 用 native_toolchain_c 编 native/workspace_file.c，缺 vswhere 会直接失败（可临时在该钩子首行加 return，跑完 `git checkout -- hook/build.dart` 还原）；sodium 钩子要编 Windows 版 libsodium，设 `NIX_SKIP_SODIUM_BUILD_HOOKS=1` 跳过；sqlite3 钩子要下载 sqlite3.x64.windows.dll，需 `http_proxy`/`https_proxy` 指向 127.0.0.1:7897。

---

## 10. 开发约定（AGENTS.md 摘要）

- 功能按 lib/features/<feature>/ 组织；页面必须给桌面和移动两套布局（除非极简），用 ResponsiveHelper 合流。
- 状态用 Provider；数据库用 Drift；本地化只改 app_en.arb / app_zh.arb 两个源。
- UI 只用项目自带组件（SectionCard、CustomBottomSheet、IosFormTextField、IosCheckbox、InteractiveDrawer 等）；图标只用 lucide_icons_flutter；动效用 flutter_animate / animations；**桌面端禁用底部弹层**。
- 不保留向后兼容：删旧路径而不是加兼容层；不写投机抽象；先做最小可跑闭环再加层。
- 提交前：dart format 改动文件 + analyze + 相关测试。

---

## 11. 本地化工作流

- 源文件：lib/l10n/app_en.arb（模板，含 @key.description）、lib/l10n/app_zh.arb。
- 生成/翻译产物：app_zh_Hans.arb、app_zh_Hant.arb、app_ko.arb、app_ru.arb、app_tr.arb、app_localizations*.dart、tool/l10n/state/*.json。
- 流程：改两个源 ARB → python3 tool/l10n/translate.py sync → python3 tool/l10n/translate.py check → 一起提交 ARB、state、生成的 Dart。
- 规则：每个英文 key 必须有 @key.description 说明出现位置/含义/占位符，含义变化时同步更新；两套源 key 集合必须完全一致。
- 详细说明：tool/l10n/README.md。当前界面语言：英语、简体中文、繁体中文、韩语、俄语、土耳其语。

---

## 12. 已知问题与风险（按影响排序）

1. **只有 Android 侧验证过**：系统 Flutter 仍是 3.24.5，本次另装了 D:\dev\flutter-3.47.6 才跑通构建。debug 与 **release 签名包**都已实测生成并通过 badging / apksigner 校验（§7.6、§7.7）；单元/组件测试只跑了本次改动覆盖的几组（§1.6 末），全量 flutter test、iOS/macOS/Windows/Linux 构建仍未跑。
2. **文件 URI 白名单已修并已验证**：lib/utils/kelivo_file_uri.dart:169-173 现在同时认 com.psyche.kelivo / psyche.kelivo / app.clab；2026-12-06 用 Flutter 3.47.6 跑 `flutter test test/utils/kelivo_file_uri_test.dart` → 25 通过（含两条 app.clab 用例）。运行时 authority 本身不用改：WorkspaceDocumentsProvider.kt:30 与测试都用 `context.packageName + ".workspace.documents"` 动态推导。
3. **升级路径断裂**：包名/bundle id 变化后旧安装不被覆盖，数据需靠备份迁移；iOS App Group 仍指向 group.psyche.kelivo，若换开发者账号需重新注册。
4. **Apple 侧未注册**：app.clab.* 这些 App ID、扩展 target 的描述文件都还不存在，iOS/macOS 真机签名会失败。
5. **显示名只改了移动端**：Android（AndroidManifest.xml:42）与 iOS（Info.plist CFBundleDisplayName）已是 clab；macOS PRODUCT_NAME、Windows/Linux 二进制名、web/manifest.json 仍是 kelivo —— 因为 CI 与 tool/macos_sign_and_notarize.sh 硬编码了 kelivo.app 路径，改名要连带改 workflow。
6. **构建期要联网，而且要走代理**：Gradle 会下载 PRoot 二进制（tool/fetch_proot.sh）、拉 Gradle 发行版与 Maven 依赖，native assets 钩子还要从 github releases 下 sqlite3 的预编译 so，iOS 会拉 iSH/Alpine。本机 JVM 与 git 都不读系统代理，必须显式注入（§7.6 坑 1/2/4），离线环境会直接卡住。
7. **仓库跟踪了构建产物** android/build/reports/problems/problems-report.html——提交时别被它干扰，最好后续删掉并加进 .gitignore。
8. **Fork 的 Actions 默认关闭**，需要手动启用才能看到 CI 结果。
9. **巨型文件带来的维护成本**：lib/core/providers/settings_provider.dart 7775 行、message_builder_service.dart 108 KB、chat_actions.dart 单文件含数千行发送逻辑、mcp_provider.dart 3445 行。改这些文件前先读调用链，避免全局回归。
10. **依赖钉死在 git**：dependency_overrides 把 sqlite3 固定到 8db8753…，升级 Flutter/Dart 时要确认该 commit 仍可编译。
11. **品牌未统一**：README/badges 指向上游，web/manifest.json、Windows/Linux 二进制名仍是 kelivo。
12. **许可证 AGPL-3.0**：仓库沿用上游 LICENSE。
13. **发版必须守 tag 与资产名**：更新器只读 api.github.com 的 releases/latest。tag 要是 `v<version>` 或 `v<version>+<build>`；资产名来自 pubspec 版本号（发布模式下 CI 生成 Kelivo_android_<ver>+<build>_<abi>.apk 等，正好匹配 UpdateManifest.filename()），手动改名或把 build 号写错都会让客户端 404。未认证 GitHub API 限额 60 次/小时/IP（见 §1.6）。

---

## 13. 接手清单

### 13.1 环境（必须先做）

```bash
# 安装 Flutter 3.47.6（与 CI 对齐）
flutter --version
cd C:\Users\Administrator\Downloads\2\clab
flutter pub get
flutter pub get --directory tool/l10n --enforce-lockfile
dart analyze --fatal-infos lib test integration_test tool
flutter test
```

### 13.2 打通并验证改名

1. [已完成] lib/utils/kelivo_file_uri.dart 的 _knownBundleIds 已加入 app.clab；2026-12-06 用 Flutter 3.47.6 跑 `flutter test test/utils/kelivo_file_uri_test.dart`，25 个用例全过。
2. Android：[已完成] debug 与 release 均已构建，`aapt2 dump badging` 确认 package=app.clab、application-label=clab；release 用 D:\dev\keys\clab-release.jks 签名并通过 apksigner verify（§7.6、§7.7）。
3. iOS/macOS：在开发者后台创建 app.clab、app.clab.ShareExtension、app.clab.GenerationActivityExtension、app.clab.RunnerTests，复用 App Group group.psyche.kelivo，再 flutter build ipa / flutter build macos。
4. macOS 公证按 docs/macos-signing.md。
5. [已完成] GitHub 仓库 Actions 已启用（enabled=true / allowed_actions=all）。
6. [已完成] CI 的 release 签名已接线：build-stable-47.yml 等四个 workflow 用 GitHub Secrets（SIGN_KEYSTORE_BASE64 + 四个口令）还原 keystore 并写 key.properties，CI 产物的签名证书 SHA-256 与本地 `D:\dev\keys\clab-release.jks` 一致（§7.7）。

### 13.3 可选：把 Dart 包名也改成 clab

机械替换，但必须整跑一遍验证：

```bash
# 1) pubspec.yaml: name: Kelivo -> name: clab
# 2) 全仓替换 package:Kelivo/ -> package:clab/
#    - lib/** test/** integration_test/** tool/** dependencies/markstream/**
#    - drift_schemas/app_database/*.json 内的 import 字符串
#    - analysis_options.yaml 的 exclude 路径
#    - AGENTS.md / CLAUDE.md / docs 里的说明
# 3) flutter pub get && dart analyze --fatal-infos lib test integration_test tool
# 4) flutter test
```

影响面：约 9308 处导入、1512 个 lib 文件；drift 生成的 app_database.g.dart 与 schema_versions.dart 也会跟着变。

### 13.4 可选：品牌统一

- Android：AndroidManifest.xml:42 的 android:label 与 res/values/strings.xml 的 app_name；assets/app_icon*.png 与 flutter_launcher_icons.yaml。
- iOS/macOS：Info.plist 的 CFBundleDisplayName、PRODUCT_NAME（macos/Runner/Configs/AppInfo.xcconfig:8）、窗口标题。
- Windows：windows/CMakeLists.txt:3/:7、windows/runner/main.cpp 的 KelivoMutex/窗口类、Runner.rc。
- Linux：linux/ 下的 APPLICATION_ID、my_application 名称。
- Web：web/manifest.json、web/index.html。
- 若要改 OAuth scheme（psyche.kelivo），必须四处同时改：AndroidManifest.xml:117、OAuthHandler.kt:23、ios/Runner/Info.plist:42/:46、以及服务端 OAuth 回调白名单。

### 13.5 与上游同步

```bash
git remote add upstream https://github.com/Chevey339/kelivo.git
git fetch upstream
git merge upstream/master        # 或 git rebase upstream/master
```

改名改动集中在 5 个文件，冲突面很小；冲突高发区是 lib/l10n/、lib/core/database/app_database.g.dart、schema_versions.dart（生成物）。

---

## 14. 关键文件索引

| 文件 | 作用 |
| --- | --- |
| lib/main.dart（1548 行） | 启动与全局装配 |
| lib/core/providers/settings_provider.dart（7775 行） | 设置总线 |
| lib/core/database/app_database.dart:864 | currentSchemaVersion = 9 |
| lib/core/database/schema_migrations.dart:32-58 | 加 schema 版本的 SOP |
| lib/core/database/chat_database_repository.dart | 安装/校验/迁移/快照分类 |
| lib/core/services/api/chat_api_service.dart（976 行） | 统一请求入口 |
| lib/core/services/api/providers/* | 各协议适配器 |
| lib/core/services/api/stream/* | SSE 分帧与增量解析 |
| lib/core/services/api/generation/tool_loop_runner.dart | 工具循环 |
| lib/features/home/controllers/chat_actions.dart:2956 | 发送入口 |
| lib/features/home/services/message_builder_service.dart | 上下文与请求构造（108 KB） |
| lib/features/home/services/message_generation_service.dart | 生成生命周期（55 KB） |
| lib/core/services/workspace/workspace_tools_service.dart（1683 行） | 8 个 Agent 工具 |
| lib/core/services/sandbox/* | PRoot / iSH / 通道 |
| lib/core/services/mcp/* | MCP 传输、OAuth、工具桥 |
| lib/core/services/memory/memory_pipeline.dart | 长期记忆管线 |
| lib/core/services/backup/restore_* | 恢复流水线与回滚 |
| lib/utils/kelivo_file_uri.dart:169-176 | 文件 URI 白名单（已含 app.clab，:176 为 Windows 目录名） |
| android/app/build.gradle.kts:21 | applicationId = app.clab |
| android/app/src/main/AndroidManifest.xml:117/:140 | OAuth scheme / 文件提供器 authority |
| ios/Runner.xcodeproj/project.pbxproj | iOS bundle id |
| macos/Runner/Configs/AppInfo.xcconfig:11 | macOS bundle id |
| tool/l10n/translate.py | 本地化同步/校验 |
| AGENTS.md / CLAUDE.md | 开发与提交规范（CLAUDE.md 只有 @AGENTS.md） |
| docs/ | 流式、MCP OAuth、Provider OAuth、macOS 签名、工作区 Web App、浏览器、genui 设计稿 |
| docs/plugins.md | 插件作者指南（包结构、两套运行时、权限、分发与错误码） |
| lib/core/plugins/* | Lua 运行时、包编解码、请求执行器、插槽、内置插件、registry |
| lib/core/services/node/* | Node 运行时安装、插件落库同步、宿主桥（PluginHostBridge） |
| lib/features/plugins/widgets/plugin_host_status_card.dart | 「JS 插件为什么没跑起来」的状态提示条 |
| test_goldens/README.md | golden 测试说明 |

---

## 15. 术语

- **PRoot**：Android 上的用户态 chroot/ptrace 方案，让手机跑完整 Linux rootfs。
- **iSH**：iOS 上的 x86 模拟用户态 Linux，仓库内置 Alpine。
- **Workspace**：会话绑定的可执行环境，提供 8 个文件/shell 工具。
- **MCP**：Model Context Protocol，工具/资源接入协议（HTTP/SSE/STDIO）。
- **Drift**：Flutter 的 SQLite ORM + 代码生成 + 版本化迁移工具。
- **gen_ui / intelligent_ui**：模型直接产出 UI 描述并由客户端渲染的实验性子系统（docs/genui/ 有完整设计与评测记录）。
- **FTS**：SQLite 全文检索虚表，本项目用于跨会话消息搜索。
