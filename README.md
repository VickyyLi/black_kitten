# 小黑值班室

一只会陪你写代码、听歌，偶尔从远方寄来明信片的桌面小猫。

Codex 开工时，小黑会摊开纸笔、敲起键盘。任务完成，它就盖个爪印。桌面上只留六个常用按钮，想看任务进度时，点一下 **工作台** 就能回到值班室。

[下载源码 ZIP](https://github.com/VickyyLi/black_kitten/archive/refs/heads/main.zip) · [快速开始](#快速开始) · [构建 Mac 桌宠](#构建-mac-桌宠) · [接入 Codex](#接入-codex) · [选歌与播放](#选歌与播放) · [旅行与来信](#旅行与来信)

![小黑值班室的模拟模式，左侧是窗边的小黑，右侧是任务簿和小黑电台，下方是动作放映室](docs/preview.png)

## 快速开始

下载源码并完整解压。第一次见面，可以先双击根目录的 `index.html`，点「开工」再点「完工一项」，看看小黑怎么收工。

| 想做什么 | 打开方式 | 需要什么 |
| --- | --- | --- |
| 看动作、模拟任务、听内置音乐 | 双击 `index.html` | 浏览器，无需账号 |
| 在浏览器里跟随本机任务 | Mac 双击 [启动值班室.command](启动值班室.command) | Python 3.9 或更高版本 |
| 让小黑常驻桌面、出游寄信、播放 Apple Music 资料库 | 打开构建后的 `值班小猫.app` | macOS 26 或更高版本 |

**源码 ZIP 不含已编译的 App。** [v3.0 发布页](https://github.com/VickyyLi/black_kitten/releases/tag/v3.0) 提供 Apple 芯片版 `xiaohei-macos-arm64.zip`。解压后可将「值班小猫.app」移到「应用程序」打开。要使用下文介绍的 3.3.0 桌宠功能，可按以下步骤从源码构建。

### 构建 Mac 桌宠

当前版本为 **3.3.0**。构建需要 Xcode Command Line Tools 和系统 Python 3。在解压后的仓库根目录运行以下命令。

```sh
bash scripts/build-macos.sh
ditto -x -k "dist/xiaohei-macos-$(uname -m).zip" dist
open "dist/值班小猫.app"
```

[构建脚本](scripts/build-macos.sh) 按当前 Mac 的架构编译 Swift，打包资源并校验签名。产物为 `dist/xiaohei-macos-<架构>.zip`，使用本地签名，未经 Apple 公证。右键小黑可设置「登录时让小黑上班」，也可以选「让小黑下班」退出。

### 启动网页版

双击启动脚本后，浏览器会自动进入「联动」。关闭启动脚本的终端窗口即可停止服务。也可以在仓库根目录手动启动，Windows 上将 `python3` 换成 `py -3`。

```sh
python3 desktop/preview.py --open --port 0
```

服务只监听本机的 `127.0.0.1`，`--port 0` 会选择空闲端口。直接双击 `index.html` 打开的是模拟模式，不会读取或更改真实任务。

## 接入 Codex

**使用 Codex 桌面版时，无需输入接入代码或配置 Hook。** 保持 Codex 桌面版打开，启动 Mac 桌宠或网页联动服务，发起一次新任务即可观察变化。

- **桌面任务**　小黑每秒读取本机的会话索引和最近一轮的状态。在 Mac 桌宠里点「工作台」，再点进行中的任务，可以尝试跳回对应会话。
- **云端任务**　依赖这台 Mac 上的 Codex 桌面版收到的云端活动、完成和中断事件。其他设备上尚未同步过来的任务不会显示。连续 3 分钟没有活动时，小黑会暂时撤下忙碌标记，等有新活动再显示。缺少结束事件时不会计为完工。
- **来源和提醒**　右键小黑，在「任务来源」分别开关各来源，在「任务簿」查看任务、设置完成提醒。只使用桌面版和云端时，可以关闭「Codex 命令与 Hook」。

如果任务簿一直为空，先确认当前在「联动」模式，查看工作台里的来源状态，再检查 Codex 和小黑是否运行在同一个系统用户下。自动识别依赖本地数据库与日志格式，客户端升级可能影响兼容性。

## 选歌与播放

点桌宠的「音乐」或工作台的「选歌」。想先听一首，可以直接点 **《窗边小憩》《檐下听雨》《橘子汽水》**。三首内置曲都能离线循环，也可以用「打开文件」播放自己的音频。

### 使用 Apple Music 订阅

1. 在 Mac 的「音乐」App 登录订阅所用的账号，确认想听的歌曲已加入资料库并同步到这台 Mac。
2. 在小黑里打开「音乐 → Apple Music → 我的资料库」，首次连接时允许小黑控制「音乐」。
3. 输入歌名、歌手或专辑名，点选结果。小黑里可以暂停、继续、切换上一首和下一首，实际播放由 Mac 的「音乐」App 完成。

资料库每次最多显示 30 首。想找还没加入的歌曲，可以点「在『音乐』中搜索 ↗」前往完整曲库。若之前拒绝过授权，可在「系统设置 → 隐私与安全性 → 自动化」中开启对「音乐」的控制。

| 其他入口 | 怎么选歌 |
| --- | --- |
| Apple Music 网页试听 | 桌宠的「网页试听」和本地网页服务可以搜索香港区曲库。直接打开 HTML 时只能筛选精选曲目。 |
| 网易云音乐 | 按歌名或歌手筛选精选曲目，也可粘贴 `music.163.com` 单曲链接。 |
| 哔哩哔哩 | 从 6 个音乐视频中选择，也可粘贴 BV 号或含 BV 号的视频链接。 |

**选好歌却没声音？** 网页歌曲需要再点一次官方播放器里的播放键。网页试听受地区、版权、登录和平台授权限制，Mac 上的订阅不会自动让网页播放器获得完整播放权限。点「去平台」可打开原页面。

收起选歌窗口后，点「播放器」可以返回，点「停止」可以移除网页播放器。关闭 Mac 工作台时，网页播放会停止，桌宠播放的本地音乐和系统「音乐」里的歌曲可以继续听。

## 旅行与来信

> 雨点落在石灯笼上，嗒，嗒嗒。好像你想事情的时候，手指在桌上轻轻敲的那几下。
>
> —— 小黑，寄自京都

Mac 桌宠里有 [12 座城市和 24 段旅行短笺](desktop/Postcards/places.json)。点「出游」，小黑就会出门 **30 秒**，工作中也能去。回来后点「新信」，翻到明信片背面就能读到它写的话。

- **移动和召回**　出游时按住倒计时、书包、底栏或小黑离开后的空位，都可以拖动整个桌宠。轻点倒计时或「召回」会提前结束旅行，取消这次寄信。
- **收信和收藏**　书包最多放 3 封未读信。读过的信会留在「足迹」里，首次翻到背面后保留 72 小时。点 ★ 收藏可长期保留。短途旅行会跳过书包和足迹中已有的城市。
- **自己出去玩**　连续空闲 90 秒到 7 分钟后，小黑可能自己出门，联网探索新的地方。空闲满 10 分钟且找到地点后，才会寄出第一张明信片。

## 和小黑玩一会儿

点「互动」可以摸摸头、伸个懒腰、扑叶子、捂脸偷看、抱尾打滚、翻身窝好、戴耳机或趴着打盹。「戴耳机」只触发动作，不会自动切歌。

桌宠和工作台共用一套矢量骨架，画布按屏幕像素密度绘制。扑叶子时能看到小黑先蹲下蓄力，落地时再屈腿缓冲。戴耳机回头时，头梁和耳罩会一起转。想看清这些细节，可以在「动作放映室」点播动作，用慢放或每次 1/60 秒的单步播放观察。

## 其他任务来源

Mac 桌宠检测到 TRAE 日志目录后可以跟踪 TRAE 任务。对命令行工具，可以选择按进程或按每轮对话跟踪。同一个任务只用一种接法，避免重复计数。

<details>
<summary>按进程跟踪任意命令</summary>

在运行桌宠或网页联动服务的同一台电脑上，另开终端进入仓库目录。第一条命令可以模拟一个持续 6 秒的任务，无需安装 AI 客户端。

```sh
python3 desktop/desk_event.py --source custom --label "试运行" --run python3 -c "import time; time.sleep(6)"
python3 desktop/desk_event.py --source agy --run agy
python3 desktop/desk_event.py --source codex --run codex exec "概括这个项目"
```

`--run` 放在最后，后面跟原命令及其参数。包装器保留子进程的退出码，正常退出算完工，非零退出算停止。交互式程序会一直显示工作中，直到进程退出。如果命令只负责启动另一个窗口，状态只对应启动进程。

</details>

<details>
<summary>用 Hook 跟踪 Codex CLI、Claude Code、Gemini CLI 或自定义事件</summary>

以下命令只打印带绝对路径的 JSON 配置片段，不会改写已有设置。按客户端选择一条。

```sh
python3 desktop/desk_event.py --source codex --print-hooks
python3 desktop/desk_event.py --source claude --print-hooks
python3 desktop/desk_event.py --source gemini --print-hooks
```

将生成的 `hooks` 合并到对应文件，保留原有事件与命令。仅启用客户端当前支持的事件，重启后按提示审核脚本。仓库或 Python 路径变化后需要重新生成。

| 客户端 | 配置文件 |
| --- | --- |
| Codex CLI | `~/.codex/hooks.json` |
| Claude Code | `~/.claude/settings.json` |
| Gemini CLI | `~/.gemini/settings.json` |

自定义工具可以将一行 JSON 送入 `python3 desktop/desk_event.py --source custom` 的标准输入。以下两行分别表示开工和完工，每次调用发送其中一行。

```json
{"session_id":"work-1","hook_event_name":"UserPromptSubmit"}
```

```json
{"session_id":"work-1","hook_event_name":"Stop"}
```

各来源的会话 ID 相互独立。缺少结束事件时，可用相同来源和 ID 发送 `Interrupt`。接收器还支持 `BeforeAgent`、`AfterAgent`、`StopFailure` 和 `SessionEnd`。若客户端支持子任务，可另行绑定 `SubagentStart` 和 `SubagentStop`，通过 `agent_id` 关联。

</details>

## 数据与隐私

| 功能 | 读取或保存的内容 |
| --- | --- |
| Codex 自动识别 | 只读访问 `~/.codex`（或 `CODEX_HOME`）下的会话元数据和 `~/Library/Logs/com.openai.codex` 下的桌面事件。提取任务标识、时间和状态，日志原文不会传给网页或写入任务簿。 |
| 命令与 Hook | 任务记录保存在 `~/Library/Application Support/DutyCat/desk.json`。指定 `--source` 时默认不记录提问内容。加 `--show-prompt` 或沿用未指定来源的旧接法时，会保留提问前 20 个字符。 |
| TRAE | 启用后读取本机日志，任务簿会保存提问前 20 个字符、会话标题以及可用的账号和会话标识。 |
| 网页联动 | 本机接口只返回任务编号、来源、状态和结束信息等，不返回提问、账号或会话 ID。网页与桌宠各自保存偏好和音乐红心。 |
| 旅行与音乐 | 明信片和收藏保存在本机。自动探索地点、刷新网易云推荐、在线搜歌和加载平台播放器会联网。Apple Music 网页搜索会将搜索词发送给 Apple。 |

## 开发与验证

[桌宠入口](desktop/DutyCat.swift) 和 [工作台](desktop/Workbench.swift) 负责 Mac 窗口与交互。[任务读取器](desktop/codex_feed.py) 由桌宠和 [网页服务](desktop/preview.py) 共用。动画的绘制、动作和播放逻辑分别在 [rig.js](rig.js)、[motion.js](motion.js) 和 [pose-player.js](pose-player.js)。

```sh
python3 -m unittest discover -s tests -v

# 另需 Playwright 和 Chromium
python3 tests/smoke_browser.py
```

单元测试使用临时目录和模拟任务，覆盖桌面与云端事件、并发、来源隔离和命令退出。浏览器测试覆盖联动、播放控件、偏好与不同屏幕宽度。原生权限、真实账号播放和会话跳转仍需在 Mac 上实测。

## 素材来源

当前版本用矢量骨架连续绘制小黑，原动图用作姿势和节奏参考。原始出处与旧版 GIF 处理记录见 [表情来源](表情原图/来源.md)。其中的 GIF 合集注明原图来自 **@罗小黑CAT**。素材署名不代表对第三方角色或原图另行授权。
