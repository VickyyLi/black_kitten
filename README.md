# 小黑桌宠

小黑会跟着本机任务写字、敲键盘，完工时盖爪印。可以用 Mac 桌宠，也可以在浏览器里打开「小黑值班室」。两种方式都可以在没有 TRAE 和网易云客户端的情况下使用。

![浏览器工作台](docs/preview.png)

## 先在浏览器里体验

直接打开根目录的 `index.html` 就能模拟开工、完工、抓现行，逐帧看动作或切换日间和夜间主题。自动示范会提前模拟完工，方便看盖章。点「开工」接管后，持续工作约 1～3 分钟才会换纸或换电脑。模拟模式不需要 Python，不读真实任务。直接打开文件时歌签有 3 首示例曲目。

要用完整的 48 首内置歌单和本机任务，请在仓库根目录运行以下命令。只需 Python 3.9+ 标准库，Windows 可把 `python3` 换成 `py -3`。

```sh
python3 desktop/preview.py
```

打开终端输出的地址，在任务簿中选择「本机」。端口被占用时加 `--port 8010`。本机模式只读，完成数从连接或更换筛选条件时开始统计。切回「模拟」可以继续点播表情。网页和 Mac 桌宠各自保存音乐偏好和红心，网页没有原生浮窗、旅行和会话跳转。

## 接入本机任务

在同一台机器、同一个用户下运行桌宠或网页和任务工具。以下两种接法选一种即可，避免同一个任务被计数两次。

### 跟踪一次命令

在另一个终端运行。第一行不需要安装 AI 工具，可以用来验证开工和完工。

```sh
python3 desktop/desk_event.py --source custom --label "试运行" --run python3 -c "import time; time.sleep(6)"
python3 desktop/desk_event.py --source agy --run agy
python3 desktop/desk_event.py --source codex --run codex exec "概括这个项目"
```

`--run` 后面是原命令及其参数，应当放在最后。任何可执行程序都能用 `custom` 接入，包装器保留子进程退出码。正常退出算完工，非零退出算停止。以 agy 为例，交互模式会一直显示工作中，直到整个进程退出。若 CLI 只负责启动另一个窗口，状态也只对应启动进程。远程 Codex 云任务不会自动同步到本机。

### 跟踪每轮对话

支持命令 Hook 的客户端可使用以下命令生成带绝对路径的配置片段。命令只打印 JSON，不会改动已有设置。

```sh
python3 desktop/desk_event.py --source codex --print-hooks
python3 desktop/desk_event.py --source claude --print-hooks
python3 desktop/desk_event.py --source gemini --print-hooks
```

将对应的 `hooks` 合并到 Codex CLI 的 `~/.codex/hooks.json`、Claude Code 的 `~/.claude/settings.json` 或 Gemini CLI 的 `~/.gemini/settings.json`，保留已有事件和命令。仅启用当前版本支持的事件，重启客户端并按提示审核脚本。仓库或 Python 路径变化后需重新生成。

| 事件 | 小黑的状态 |
| --- | --- |
| `UserPromptSubmit` / `BeforeAgent` | 开工 |
| `Stop` / `AfterAgent` | 本轮结束 |
| `Interrupt` / `StopFailure` | 停止 |
| `SessionEnd` | 收起仍在进行的会话 |
| `SubagentStart` / `SubagentStop` | 通过 `agent_id` 关联子任务，需客户端支持并另行绑定 |

其他事件源可把一行 JSON 送入 `python3 desktop/desk_event.py --source custom` 的标准输入，例如 `{"session_id":"work-1","hook_event_name":"UserPromptSubmit"}`。结束时发送相同 ID 和 `Stop`。各来源的会话 ID 独立。强制终止或缺少结束事件时，可以用相同来源和 ID 发送 `Interrupt` 纠正状态。

![小黑歪头张望](stickers/look.gif)

## 在 Mac 上使用

要体验本次修改，请按下方说明从源码构建。使用已有版本可以下载 Release 里的 `xiaohei-macos-arm64.zip`，解压，把「值班小猫.app」拖到「应用程序」后打开。这个包面向 Apple 芯片、macOS 26 或更新版本，使用本地签名，未经过 Apple 公证。也可以在自己的 Mac 上从源码构建。

- **桌面互动：** 点点小黑，或把它拖到喜欢的位置。右键可以设置登录时启动，也可以选「让小黑下班」退出。
- **任务球：** 右键「任务来源」可分别开关各来源。TRAE 在检测到日志目录时使用原来的 `/usr/bin/python3` 日志读取器，关闭 TRAE 后停止读取。点击 TRAE 球仍能跳转到对话。Codex 和 Claude 的 Hook 若提供有效会话 UUID，可以点击任务球复制恢复命令，在原项目目录里运行。命令包装器跟踪的任务请回原终端查看。
- **旅行来信：** 点书包读新信，点树洞看书架。未读信不计时；第一次翻到背面后，未收藏的信保留 72 小时，点 ★ 收藏后永久保留。书架上还有某个地点的信时，小黑不会从同一地点再寄。
- **耳机歌签：** 右键「耳机歌签」选择平台。Apple Music 和哔哩哔哩使用内置推荐，点击后按歌名和歌手搜索。网易云保留在线推荐与单曲直达。点 ♡ 可记录喜欢。戴耳机动作不会自动切歌。Mac 的 Apple Music 菜单可以手动播放、暂停、上一首和下一首，首次控制可能需要授权自动化。网页不会控制播放器，也不读取 B 站账号或播放记录。

未选择平台时，有旧音乐日记或安装了网易云客户端的 Mac 默认保留网易云，其他 Mac 默认使用 Apple Music。选择其他平台后不再启动新的网易云推荐刷新。

## 从源码构建

在 macOS 26 上安装 Xcode Command Line Tools，然后在仓库根目录运行：

```sh
./scripts/build-macos.sh
```

脚本用当前 Mac 的架构编译 Swift，将仓库里的资源装入应用，校验签名，最后输出 `dist/xiaohei-macos-<架构>.zip`。构建不需要第三方 Swift 包，也不读取本机的桌宠存档。

## 验证

```sh
python3 -m unittest discover -s tests -v
# 可选，需要 Playwright 和 Chromium
python3 tests/smoke_browser.py
```

测试在临时用户目录中写入模拟事件，覆盖并发、来源隔离、命令退出、网页联动、偏好和不同屏幕宽度。Mac 上另需实测原生构建、权限、播放器和会话跳转。

## 数据和素材

指定 `--source` 的事件默认只保存任务标签、会话标识、来源、状态和时间等信息。若希望在 Mac 任务菜单显示提问前 20 个字符，可加 `--show-prompt`。不带来源的旧事件脚本保留原摘要行为。其他系统也使用用户主目录下相同的相对路径。网页服务只绑定回环地址，本机接口会返回任务编号、来源、状态和结束信息，不返回提示词、账号或会话 ID。

开启 TRAE 后，Mac 任务球会读取本机的 TRAE 日志，并把任务摘要（提问前 20 个字符）、会话标题和可用的账号、会话标识写到 `~/Library/Application Support/DutyCat/desk.json`。明信片、收藏、音乐红心和「盯一下」记录保存在本机应用偏好中。这些文件都不在源码或应用压缩包里。网易云推荐和旅行地点查询会联网。

表情素材的原始出处和处理说明见[表情来源](表情原图/来源.md)。其中的 GIF 合集注明原图来自 **@罗小黑CAT**；素材署名不代表对第三方角色或原图另行授权。
