# MT论坛 iOS 原生客户端（BinMTBBS）

把 [MT论坛](https://bbs.binmt.cc/) 做成一个原生的 iOS App：SwiftUI 界面、零第三方依赖、直接对接 Discuz 移动版页面与接口，覆盖浏览、登录、发帖、回复、评论、点赞、收藏、关注、签到、私信、提醒与个人资料等完整流程。

- 目标系统：iOS 16.0+
- 语言：Swift 5（SwiftUI + async/await）
- 依赖：仅系统框架（SwiftUI / UIKit / PhotosUI / Security / Foundation）
- Bundle ID：`cc.binmt.bbs`
- 产物：`BinMTBBS-unsigned.ipa`（未签名，可用 TrollStore / 自签 / Xcode 重签安装）

## 下载最新版

- **未签名 IPA**：[Releases · v1.0.3 · BinMTBBS-unsigned.ipa](https://github.com/004124/BinMTBBS/releases/download/v1.0.3/BinMTBBS-unsigned.ipa)（需自签后安装）
- **校验文件**：[BinMTBBS-unsigned.ipa.sha256](https://github.com/004124/BinMTBBS/releases/download/v1.0.3/BinMTBBS-unsigned.ipa.sha256)
- **源码**：`git clone https://github.com/004124/BinMTBBS.git` 或下载 Releases 页面的 Source code
- 当前版本：`v1.0.3`（新 MT 软件图标、系统开屏图标与开屏动画图标、签到修复、点评受限自动回退楼层回复、系统 Liquid Glass TabView；需 Xcode 26 构建）

## 界面预览

`Screenshots/` 目录保存了 iOS 26 模拟器实机运行截图（CI 每次会抓 20 张，这里精选 13 张）：

| 文件 | 页面 |
| --- | --- |
| `Screenshots/00-app-icon.png` | 模拟器主屏幕：新 MT 软件图标 |
| `Screenshots/19-splash.png` | 开屏动画：新 LaunchIcon 图标 |
| `Screenshots/01-home.png` | 首页（浅色） |
| `Screenshots/18-home-feed.png` | 首页帖子流（冷启动自动加载，无需手动刷新） |
| `Screenshots/11-dark-home.png` | 首页（深色） |
| `Screenshots/02-login.png` | 登录 / Cookie 登录 |
| `Screenshots/03-forums.png` | 版块导航 |
| `Screenshots/04-thread.png` | 帖子详情 |
| `Screenshots/15-rich-thread.png` | 富文本公告帖 |
| `Screenshots/07-rankings.png` | 排行榜 |
| `Screenshots/12-user.png` | 用户主页与留言 |
| `Screenshots/08-profile.png` | 我的（含开源地址与开发者主页入口、系统 Liquid Glass TabBar） |
| `Screenshots/17-developer.png` | 开发者主页（UID 124423） |

## 开源地址与开发者

- 开源仓库：[https://github.com/004124/BinMTBBS](https://github.com/004124/BinMTBBS)
- 开发者主页：[https://bbs.binmt.cc/home.php?mod=space&uid=124423&do=profile](https://bbs.binmt.cc/home.php?mod=space&uid=124423&do=profile)

“我的”页面新增「开源与开发者」卡片：点击「开源地址」跳转 GitHub 仓库；点击「开发者主页」在 App 内跳转 UID 124423 的作者主页（即上方链接）。

## 一、功能清单

| 模块 | 已实现功能 |
| --- | --- |
| 首页 | 热帖 / 最新 / 精华三频道、冷启动自动加载帖子流（先门户建立会话再取热帖 AJAX，失败自动重试）、热版推荐、热帖排行、新帖滚动条、下拉刷新、分页加载、离线缓存 |
| 版块 | 版块分组与今日发帖数、站点统计、版块主题列表、7 种排序（全部 / 最新 / 热门 / 精华 / 发帖时间 / 回复查看 / 查看）、置顶主题 |
| 帖子详情 | 楼主与楼层解析、BBCode 渲染（加粗/斜体/下划线/删除线/颜色/字号/背景/链接/列表/表格/引用/代码块/媒体卡/附件/多图）、正序倒序、翻页加载、直达指定楼层 |
| 发帖 | 选版块、标题、正文、标签、多图（相册选择）、签名开关、本地草稿自动保存与恢复、保存到论坛草稿箱 |
| 回复 / 评论 | 回复主题、回复指定楼层（带服务器引用上下文）、楼层评论、**点击已有评论即可回复对方（自动带 `回复 @对方：`）**；当论坛关闭该楼层/用户组点评权限（提示“不能点评此帖或帖子尚未找到”）时，自动改为引用该楼层的帖子回复，保证回复可用；图片上传（论坛图床 `img.binmt.cc`） |
| 点赞 | 主题点赞 / 取消，楼层回帖点赞 / 取消，状态以帖子页为准复核 |
| 收藏 / 关注 | 收藏 / 取消收藏、收藏列表与按 `favid` 删除、关注 / 取消关注用户 |
| 登录 / 注册 | 账号密码登录、安全提问、Cookie 导入登录（图形验证码兜底）、注册（邀请码）、退出登录 |
| 私信 | 会话列表、会话详情气泡、发私信、用户搜索、图片消息、表情/HTML 渲染、未读角标 |
| 提醒 | 互动 / 我的帖子 / 系统 / 应用四类提醒，点击直达对应楼层或用户 |
| 签到 | `k_misign` 签到状态、今日排名、连续/累计签到、立即签到、结果刷新；修复“未签到时因缺少 `#signresult` 按钮被误判为已签到导致按钮置灰”的问题，进入签到页强制刷新状态 |
| 搜索 | 全站搜索（Discuz `searchid` 翻页）、搜索历史、登录提示 |
| 个人资料 | 我的资料、他人主页、统计/积分/资料字段、签名、最近发表、留言板与发留言 |
| 其他 | 排行榜（积分/发帖/活跃/美女/帅哥）、标签汇、标签主题列表、附件下载（含付费附件两跳握手）、图片全屏查看与缩放、分享帖子链接 |
| 外观与设置 | **MT 新图标（1024×1024 满版）、系统开屏图标（UILaunchScreen `UIImageName`）与开屏动画图标**、**系统 TabView Liquid Glass TabBar（iOS 26+，UITabBarController 渲染）**、主要 / 次要按钮与悬浮按钮系统玻璃效果、浅色 / 深色 / 跟随系统、触感反馈、清除图片与离线缓存、关于页、开源地址与开发者主页入口 |

## 二、体验细节

- **原生内容渲染**：不套 WebView。自研 HTML DOM 解析 + BBCode 结果渲染为 SwiftUI 文本块、图片网格、表格、代码块、引用、附件卡与媒体卡。
- **系统 Liquid Glass TabBar**：底部导航改回系统 `TabView` / `UITabBarController`，使用 Xcode 26（iOS 26 SDK）构建；iOS 26 上由系统自动渲染 Liquid Glass 悬浮胶囊 TabBar、选中玻璃透镜与未读数角标，不自定义 `UITabBarAppearance`（避免覆盖系统玻璃材质）。iOS 16–25 自动回退系统默认 TabBar 外观。
- **系统玻璃按钮**：`PrimaryButtonStyle` 在 iOS 26 使用 `.glassEffect(.regular.tint(.mtAccent).interactive())`；`SecondaryButtonStyle`、发帖悬浮按钮、搜索按钮、帖子底部回复/点赞/收藏玻璃胶囊、分段切换 `PillTabBar` 同样使用系统 `.glassEffect`；iOS 26 以下退回毛玻璃 / 渐变按钮，保持旧系统可用。
- **图片体验**：`RemoteImage` 带内存缓存 + 磁盘 `URLCache`；全屏查看支持左右翻页、双指缩放、双击缩放；相册图片上传前自动转 JPEG、最长边限制 2560。
- **省流与离线**：首页门户与三频道第一页写入磁盘缓存，冷启动先展示缓存再静默刷新；下拉刷新保留已有内容。
- **弱网与反爬**：自动离线求解阿里云 WAF `acw_sc__v2` 挑战并重试；仅将挑战页、403、429 判定为拦截，不再把业务接口正常返回的 `HTTP 200 + 空响应体` 误判为安全校验失败；网络错误保留本地登录态与缓存内容。
- **会话安全**：Cookie 持久化在系统钥匙串（`AfterFirstUnlockThisDeviceOnly`），不保存密码；退出登录同时尽力通知服务端并清理本地 Cookie。
- **输入体验**：发帖 / 回复自动保存本地草稿，图片上传进度可见，失败保留编辑内容；键盘上方「收起」按钮。
- **无障碍与适配**：动态颜色、深浅色适配、iPad 支持、长文本可选择复制、SF Symbols。

## 三、目录结构

```
BinMTBBS/
├── BinMTBBS.xcodeproj/            # 可直接用 Xcode 打开的工程
├── project.yml                    # 可选：XcodeGen 重建工程
├── build.sh                       # macOS 一键构建未签名 IPA
├── BinMTBBS/
│   ├── App/                       # 入口、AppState、RootView、Route
│   ├── Core/                      # 主题色、通用组件、图片缓存、Toast、Haptics
│   ├── Models/                    # 全部数据模型（Codable / Hashable）
│   ├── Networking/
│   │   ├── SessionManager.swift   # Cookie / 钥匙串
│   │   ├── HTTPClient.swift       # URLSession、WAF 求解、multipart
│   │   ├── HTMLParser.swift       # 容错 DOM 解析与实体解码
│   │   ├── ContentParser.swift    # 正文 HTML → ContentBlock
│   │   ├── ForumParsers.swift     # 列表、帖子、用户、表单、签到、排行、标签
│   │   ├── MessageParsers.swift   # 私信、提醒
│   │   ├── ImageHostClient.swift  # img.binmt.cc 图床上传
│   │   └── DiscuzAPI.swift        # 全部接口封装
│   └── Features/                  # Home / Forums / Thread / Compose / Auth / Search / Messages / Profile
├── Fixtures/                      # 真实站点 HTML 样本（解析层回归）
├── tools/
│   ├── ParserSmoke/main.swift     # 解析层冒烟测试（100 项断言）
│   ├── LiveProbe/main.swift       # CI 线上接口探针
│   └── gen_pbxproj.js             # 工程文件生成器
└── .github/workflows/
    ├── build-ios.yml              # 冒烟 + 未签名 IPA
    ├── simulator-smoke.yml        # macOS 26 / iOS 26 模拟器安装、启动、20 张页面截图
    ├── parser-smoke.yml           # 仅解析层回归（macOS 15）
    └── live-probe.yml             # 线上抓取探针（macOS 15）
```

## 四、关键实现说明

### 1. 阿里云 WAF（acw_sc__v2）

`HTTPClient` 遇到 `arg1='…'` 挑战页时，在原生 Swift 里执行与页面 JS 等价的字节置换 + 固定密钥 XOR，写入 `acw_sc__v2` Cookie 后重试最多 3 次。置换数组从挑战脚本的 `var m=[…]` 动态读取，读不到时使用默认置换；密钥为站点当前使用的 `3000176000856006061501533003690027800375`。

### 2. 页面编码容错

`forum.php?mod=guide&view=hot` 等页面混有非法 UTF-8 字节，`String(data:encoding:.utf8)` 会整体失败并回退成 Latin-1，导致整页中文乱码。`HTTPClient` 改用 `String(decoding: data, as: UTF8.self)`：仅替换非法字节，其余中文正常显示。

### 3. 主要接口

| 功能 | 请求 |
| --- | --- |
| 首页门户 | `GET forum.php?mod=guide&view=hot&mobile=2` |
| 热门信息流 | `GET plugin.php?id=comiis_app_portal&pid=1&page=N&comiis_list=yes&inajax=1` |
| 最新 / 精华 | `GET forum.php?mod=guide&view=newthread|digest&mobile=2` |
| 版块分组 | `GET forum.php?forumlist=1&mobile=2` |
| 版块主题 | `GET forum.php?mod=forumdisplay&fid=&page=&filter=&orderby=&mobile=2` |
| 帖子详情 | `GET forum.php?mod=viewthread&tid=&page=&ordertype=&mobile=2` |
| 登录 | `GET member.php?mod=logging&action=login&mobile=2` → `POST <loginhash 表单 action>` |
| 注册 | `GET member.php?mod=register213&mobile=2` → `POST 表单 action` |
| 发帖 | `GET forum.php?mod=post&action=newthread&fid=&mobile=2` → `POST ...&topicsubmit=yes` |
| 回复 | `POST forum.php?mod=post&action=reply&fid=&tid=&replysubmit=yes&mobile=2` |
| 评论 / 回复评论 | `POST forum.php?mod=post&action=reply&comment=yes&tid=&pid=&commentsubmit=yes&infloat=yes&handlekey=comment&mobile=2`，表单字段 `formhash`、`message`、`handlekey=comment`、`commentsubmit=yes`（与 Discuz `post_newreply.php` 的点评分支一致） |
| 主题赞 | `GET forum.php?mod=misc&action=recommend&do=add&tid=&hash=&inajax=1`；取消 `plugin.php?id=comiis_app&comiis=re_recommend&tid=` |
| 回帖赞 | `GET forum.php?mod=misc&action=postreview&do=support&tid=&pid=&hash=&inajax=1`；取消 `plugin.php?id=comiis_app&comiis=re_hotreply&tid=&pid=` |
| 收藏 | `POST home.php?mod=spacecp&ac=favorite&type=thread&id=&favoritesubmit=yes` / `op=delete&deletesubmit=yes` |
| 关注 | `GET home.php?mod=spacecp&ac=follow&op=add|del&hash=&fuid=&from=space` |
| 签到 | `GET plugin.php?id=k_misign:sign&operation=qiandao&format=text&formhash=` |
| 搜索 | `GET/POST search.php?mod=forum&mobile=2` → `GET search.php?...searchid=&kw=&page=` |
| 私信列表 | `GET home.php?mod=space&do=pm&filter=privatepm&mobile=no`（桌面模板） |
| 私信会话 | `GET home.php?mod=space&do=pm&subop=view&touid=&mobile=no` |
| 发私信 | `POST home.php?mod=spacecp&ac=pm&op=send&touid=&pmsubmit=yes&inajax=1&mobile=2` |
| 提醒 | `GET home.php?mod=space&do=notice&view=interactive|mypost|system|app&mobile=2` |
| 图床 | `GET https://img.binmt.cc/` 取 csrf-token → `POST /upload`（字段 `file`） |
| 附件 | 直接请求附件地址；遇到 `attachcredit` 提示页只再跟随一次「点击此链接进行跳转」 |
| 退出 | `GET member.php?mod=logging&action=logout&formhash=&mobile=2` + 确认表单 |

### 4. 编码与状态

- 刷新帖子 / 点赞 / 收藏后通过重新拉取第一页同步真实状态，避免本地误判；已加载的后续页在同步时保留。
- 通知里 `ptid` + `pid` 可直达楼层：先拉第一页，若目标楼层不在第一页则走 `forum.php?mod=redirect&goto=findpost` 跳到对应页并合并。
- 私信列表与会话采用桌面模板（`mobile=no` + 桌面 UA），解析 `dl#pmlist_*` 比移动模板稳定，请求结束后立即删除 `mobile` Cookie。

## 五、构建

### 方式 A：Xcode

1. 用 Xcode 26 或更新版本打开 `BinMTBBS.xcodeproj`（工程使用 iOS 26 SDK 的 `.glassEffect` 系统液态玻璃 API，部署目标仍为 iOS 16.0；Xcode 15/16 无法编译这些 API）。
2. 选择 `BinMTBBS` target → Signing & Capabilities → 选择自己的 Team，必要时改 Bundle ID。
3. 连接 iPhone 运行，或 Archive 导出 IPA。

### 方式 B：命令行生成未签名 IPA（macOS）

```bash
chmod +x build.sh
./build.sh
# 产物：BinMTBBS-unsigned.ipa
```

### 方式 C：XcodeGen（可选）

```bash
xcodegen generate
open BinMTBBS.xcodeproj
```

## 六、验证记录

已在 GitHub Actions `macos-26` + Xcode 26.6（iOS 26.5 SDK）上实际执行：

1. **解析层冒烟测试**（`tools/ParserSmoke/main.swift`）：全部断言通过（`RESULT failures=0`）。
   - WAF 离线求解与浏览器结果一致
   - 首页门户、热帖 15 条、版块 10 条 + 4 置顶、版块分组 3 组 12 版块
   - 帖子 178699：22 页、320 回复、15 楼层、赞 17、隐藏内容提示
   - 富文本主题 156696：2 张表格解析
   - 相册图片列表 4 张、用户资料全部字段、登录/注册动态字段映射
   - 排行榜、标签、留言、私信列表/正文、提醒 `ptid/pid` 跳转
   - 签到状态解析：`立即签到` → 未签、`今日已签到` → 已签、缺少按钮且无已签文案 → 未签（防止按钮被误置灰）
2. **未签名 IPA 构建成功**：v1.0.3 验证构建提交 `ad835513`，`** BUILD SUCCEEDED **`，产物 `2,258,753` 字节，SHA-256 `0b23eb29ffc544a8f2cc1f38784817dabee5b84668a62bd9299d94978e572b09`。
3. **iOS 26 模拟器实机截图**（iPhone，iOS 26.5）：安装、启动并抓取 20 张截图；`00-app-icon.png` 确认主屏幕使用新 MT 图标，`19-splash.png` 确认开屏动画使用 LaunchIcon；底部为系统 `TabView` / `UITabBarController` 自动渲染的 Liquid Glass 胶囊 TabBar，`18-home-feed.png` 证明冷启动后首页帖子流自动加载（无需手动刷新），`04-thread.png` 展示系统玻璃导航按钮与悬浮玻璃底栏，`08-profile.png` 展示开源地址与开发者主页入口，`17-developer.png` 为 UID 124423 作者主页。
4. **首页自动加载修复**：`HomeViewModel.refresh` 改为先请求门户建立 `saltkey/sid` 会话，再请求 Comiis 热帖 AJAX，空列表自动重试一次；`fetchHotFeed` 在无会话时也会先预热门户页。模拟器冷启动截图直接出现帖子流。
5. **评论回复修复**：按 Discuz 官方 `post_newreply.php` 点评分支改为 `action=reply&comment=yes&commentsubmit=yes`，并修复 `HTTPClient` 把成功接口的 `HTTP 200 + 空响应体` 误判为 WAF 拦截的问题；帖子内每条已有评论均可点击，弹出「回复 @对方」并自动预填前缀。若服务端返回“抱歉，您不能点评此帖或帖子尚未找到”（`allowcommentpost` 关闭或楼层不存在），自动回退为引用该楼层的帖子回复（`repquote`），引用被拒时再退化为带 `@对方` 的普通回复。
6. **线上探针**：冷启动直接调用热帖接口返回 15 条；先门户再热帖同样 15 条；游客提交点评返回 `登录状态已失效，请重新登录`，不再误报“站点安全校验未通过（HTTP 200）”。
7. **构建 / 真机验证边界**：模拟器与未签名 IPA 构建均已通过；登录后的真实发帖、回复、点评、私信发送、签到、图片上传依赖真实账号与 Cookie，仓库不含任何凭证，未在 CI 中执行写操作。签到按钮与评论回退逻辑已通过解析层测试和接口级验证，首次真机使用时如服务端返回业务提示，App 会原样显示。
8. **图标与开屏**：`AppIcon.png` 替换为 1024×1024 满版 MT 新图标（无透明通道）；新增 `LaunchIcon.imageset`（128 / 256 / 384 三档）并写入 `Info.plist` 的 `UILaunchScreen.UIImageName`，系统开屏与 `LaunchView` 动画统一使用该图标；模拟器主屏幕与开屏截图均验证通过。

## 七、已知限制与排查

- **登录验证码**：站点在多次失败后可能要求图形验证码；此时请展开「使用 Cookie 登录」，从浏览器复制整段 Cookie 导入。Cookie 导入会清除 App 内旧论坛 Cookie。
- **注册**：站点注册需要邀请码，注册页提供「获取邀请码」按钮打开公告帖；部分账号可能还需要邮箱验证。
- **点评解析**：楼中楼点评在不同模板下 DOM 可能略有差异，解析器兼容 `.cm_item`、`.cm`、`.comiis_comment`、`.commentlist` 与 `comment_<pid>` 容器；若站点改版导致读不到评论，可直接在帖子页重新拉取。
- **点赞取消**：克米模板取消主题赞依赖插件动作，取消后数字可能不回落，App 以重新拉取页面后的图标状态为准。
- **附件下载**：需要登录或金币的附件会在提示页只再跟随一次跳转，避免重复扣金币；下载完成后用系统分享面板保存到「文件」。
- **站点改版**：本项目是页面解析型客户端，不依赖私有 API；若论坛模板改版，只需调整 `Networking/*Parsers.swift` 中对应选择器并补充 `Fixtures/` 样本。
- **深色模式分享面板**：系统 `UIActivityViewController` 由 iOS 控制外观。

## 八、隐私与声明

- 本项目为第三方客户端，与 MT论坛官方无隶属关系。
- 账号密码只用于向 `bbs.binmt.cc` 提交登录表单，不写入本地；Cookie 仅保存在系统钥匙串。
- 图片上传使用论坛官方图床 `img.binmt.cc`，不经过任何第三方服务器。
- 应用不包含统计 SDK、广告 SDK 或远程配置。

## 九、回滚 / 清理

- 删除整个 `BinMTBBS/` 目录即可移除项目源码与构建配置。
- 模拟器 / 真机卸载 App 后，钥匙串中对应条目会随应用卸载失效；App 内「退出登录」会同时清理 Cookie 与偏好。
- 修改类操作均先保留原始文件（`Copy-first`），本目录中有独立的 `project.yml` 与 `tools/gen_pbxproj.js`，可随时重新生成 `.xcodeproj`。
