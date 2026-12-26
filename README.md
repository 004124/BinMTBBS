# MT论坛 iOS 原生客户端（BinMTBBS）

把 [MT论坛](https://bbs.binmt.cc/) 做成一个原生的 iOS App：SwiftUI 界面、零第三方依赖、直接对接 Discuz 移动版页面与接口，覆盖浏览、登录、发帖、回复、评论、点赞、收藏、关注、签到、私信、提醒与个人资料等完整流程。

- 目标系统：iOS 16.0+
- 语言：Swift 5（SwiftUI + async/await）
- 依赖：仅系统框架（SwiftUI / UIKit / PhotosUI / Security / Foundation）
- Bundle ID：`cc.binmt.bbs`
- 产物：`BinMTBBS-unsigned.ipa`（未签名，可用 TrollStore / 自签 / Xcode 重签安装）

## 下载最新版

- **未签名 IPA**：[Releases · v1.0.0 · BinMTBBS-unsigned.ipa](https://github.com/004124/BinMTBBS/releases/download/v1.0.0/BinMTBBS-unsigned.ipa)（需自签后安装）
- **校验文件**：[BinMTBBS-unsigned.ipa.sha256](https://github.com/004124/BinMTBBS/releases/download/v1.0.0/BinMTBBS-unsigned.ipa.sha256)
- **源码**：`git clone https://github.com/004124/BinMTBBS.git` 或下载 Releases 页面的 Source code
- 当前版本：`v1.0.0`（含液态玻璃 Dock、开源地址与开发者主页入口）

## 界面预览

`Screenshots/` 目录保存了模拟器实机运行截图（CI 每次会抓 17 张，这里精选 10 张）：

| 文件 | 页面 |
| --- | --- |
| `Screenshots/01-home.png` | 首页（浅色） |
| `Screenshots/11-dark-home.png` | 首页（深色） |
| `Screenshots/02-login.png` | 登录 / Cookie 登录 |
| `Screenshots/03-forums.png` | 版块导航 |
| `Screenshots/04-thread.png` | 帖子详情 |
| `Screenshots/15-rich-thread.png` | 富文本公告帖 |
| `Screenshots/07-rankings.png` | 排行榜 |
| `Screenshots/12-user.png` | 用户主页与留言 |
| `Screenshots/08-profile.png` | 我的（含开源地址与开发者主页入口、液态玻璃 Dock） |
| `Screenshots/17-developer.png` | 开发者主页（UID 124423） |

## 开源地址与开发者

- 开源仓库：[https://github.com/004124/BinMTBBS](https://github.com/004124/BinMTBBS)
- 开发者主页：[https://bbs.binmt.cc/home.php?mod=space&uid=124423&do=profile](https://bbs.binmt.cc/home.php?mod=space&uid=124423&do=profile)

“我的”页面新增「开源与开发者」卡片：点击「开源地址」跳转 GitHub 仓库；点击「开发者主页」在 App 内跳转 UID 124423 的作者主页（即上方链接）。

## 一、功能清单

| 模块 | 已实现功能 |
| --- | --- |
| 首页 | 热帖 / 最新 / 精华三频道、热版推荐、热帖排行、新帖滚动条、下拉刷新、分页加载、离线缓存 |
| 版块 | 版块分组与今日发帖数、站点统计、版块主题列表、7 种排序（全部 / 最新 / 热门 / 精华 / 发帖时间 / 回复查看 / 查看）、置顶主题 |
| 帖子详情 | 楼主与楼层解析、BBCode 渲染（加粗/斜体/下划线/删除线/颜色/字号/背景/链接/列表/表格/引用/代码块/媒体卡/附件/多图）、正序倒序、翻页加载、直达指定楼层 |
| 发帖 | 选版块、标题、正文、标签、多图（相册选择）、签名开关、本地草稿自动保存与恢复、保存到论坛草稿箱 |
| 回复 / 评论 | 回复主题、回复指定楼层（带服务器引用上下文）、楼层评论、图片上传（论坛图床 `img.binmt.cc`） |
| 点赞 | 主题点赞 / 取消，楼层回帖点赞 / 取消，状态以帖子页为准复核 |
| 收藏 / 关注 | 收藏 / 取消收藏、收藏列表与按 `favid` 删除、关注 / 取消关注用户 |
| 登录 / 注册 | 账号密码登录、安全提问、Cookie 导入登录（图形验证码兜底）、注册（邀请码）、退出登录 |
| 私信 | 会话列表、会话详情气泡、发私信、用户搜索、图片消息、表情/HTML 渲染、未读角标 |
| 提醒 | 互动 / 我的帖子 / 系统 / 应用四类提醒，点击直达对应楼层或用户 |
| 签到 | `k_misign` 签到状态、今日排名、连续/累计签到、立即签到、结果刷新 |
| 搜索 | 全站搜索（Discuz `searchid` 翻页）、搜索历史、登录提示 |
| 个人资料 | 我的资料、他人主页、统计/积分/资料字段、签名、最近发表、留言板与发留言 |
| 其他 | 排行榜（积分/发帖/活跃/美女/帅哥）、标签汇、标签主题列表、附件下载（含付费附件两跳握手）、图片全屏查看与缩放、分享帖子链接 |
| 外观与设置 | 液态玻璃悬浮 Dock、浅色 / 深色 / 跟随系统、触感反馈、清除图片与离线缓存、关于页、开源地址与开发者主页入口 |

## 二、体验细节

- **原生内容渲染**：不套 WebView。自研 HTML DOM 解析 + BBCode 结果渲染为 SwiftUI 文本块、图片网格、表格、代码块、引用、附件卡与媒体卡。
- **液态玻璃 Dock**：底部悬浮胶囊导航，使用 `.ultraThinMaterial` 模糊、流动光斑（TimelineView 驱动）、顶部镜面高光、双层折射描边、选中玻璃透镜（`matchedGeometryEffect` 弹性切换）以及消息未读角标；开启「减弱动态效果」时自动停止光斑流动。
- **图片体验**：`RemoteImage` 带内存缓存 + 磁盘 `URLCache`；全屏查看支持左右翻页、双指缩放、双击缩放；相册图片上传前自动转 JPEG、最长边限制 2560。
- **省流与离线**：首页门户与三频道第一页写入磁盘缓存，冷启动先展示缓存再静默刷新；下拉刷新保留已有内容。
- **弱网与反爬**：自动离线求解阿里云 WAF `acw_sc__v2` 挑战并重试；403/429/空响应给出明确错误；网络错误保留本地登录态与缓存内容。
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
    ├── simulator-smoke.yml        # 模拟器安装、启动、17 张页面截图
    ├── parser-smoke.yml           # 仅解析层回归
    └── live-probe.yml             # 线上抓取探针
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
| 评论 | `POST forum.php?mod=post&action=comment&tid=&pid=&commentsubmit=yes&mobile=2`（失败回退 `action=reply&comment=yes`） |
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

1. 用 Xcode 15 或更新版本打开 `BinMTBBS.xcodeproj`。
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

已在 GitHub Actions `macos-15` + Xcode 16.4 上实际执行：

1. **解析层冒烟测试**（`tools/ParserSmoke/main.swift`）：全部断言通过（`RESULT failures=0`）。
   - WAF 离线求解与浏览器结果一致
   - 首页门户、热帖 15 条、版块 10 条 + 4 置顶、版块分组 3 组 12 版块
   - 帖子 178699：22 页、320 回复、15 楼层、赞 17、隐藏内容提示
   - 富文本主题 156696：2 张表格解析
   - 相册图片列表 4 张、用户资料全部字段、登录/注册动态字段映射
   - 排行榜、标签、留言、私信列表/正文、提醒 `ptid/pid` 跳转
2. **未签名 IPA 构建成功**：`** BUILD SUCCEEDED **`。液态玻璃 Dock 与「开源与开发者」入口的验证构建为提交 `e0f57ed3`，产物 `2,172,367` 字节，SHA-256 `ff33fb05381d3581931fe9921c7892b627891cda6ced7058c39a3d7e644d9248`。
3. **iOS 模拟器运行截图**（iPhone 16，iOS 18）：安装、启动、渲染 17 个页面并上传截图；包括浅色/深色首页（含液态玻璃 Dock）、登录、注册入口、版块、版块主题列表、帖子详情、富文本帖子、搜索、排行榜、我的（含开源地址 / 开发者主页 / 液态玻璃 Dock）、签到、消息、他人主页、开发者主页（UID 124423）、标签、关于。
4. **线上探针**（`tools/LiveProbe/main.swift`）：实际请求站点，验证首页中文、热帖 AJAX、版块、帖子正文、排行榜、标签与用户资料解析正常。
5. **未在真机执行的部分**：登录后的写操作（发帖 / 回复 / 评论 / 点赞 / 收藏 / 私信发送 / 签到 / 图片上传）依赖真实账号，仓库不含任何账号或 Cookie，未在 CI 中执行；对应实现依据站点实际表单与公开客户端抓包整理，首次在真机使用时如遇站点提示，会原样显示服务端文案而不静默失败。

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
