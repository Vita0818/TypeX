# TypeX 开发指南

[返回 TypeX 首页](../README.md)

TypeX 1.0.3 是面向 Apple Silicon 的原生 Swift 应用。应用标识为 `app.vita.typex`，最低部署版本为 macOS 14。已在 macOS 27.2.1、Xcode 27.2、Swift 6.4.2 验证。运行仅需系统框架和 SQLite，无第三方常驻程序、插件宿主或本地模型。

## 构建和测试

在仓库根目录中运行以下命令。每次构建都会在独立目录生成本地签名的 TypeX.app，并在最后打印位置，不会覆盖已安装的版本。

```bash
bash build.sh
bash test.sh
bash window-tests.sh
```

- `build.sh` 使用 Swift 编译器、iconutil 和 codesign 生成 Apple Silicon 应用。
- `test.sh` 在临时目录和独立剪贴板中运行 76 项离线检查（包含 41 项刘海动效检查）。使用内存中的模拟服务响应，不访问实际钥匙串或麦克风。
- `window-tests.sh` 依赖上一步的测试可执行文件及 Python 3。它短暂启动自己生成的 AppKit 与 WebKit 测试窗口，读取合成内容。终端运行环境需要辅助功能权限。窗口会在结束时关闭。
- `bash test.sh --preview ./previews` 用无个人数据的样例渲染界面。测试和预览不会写入用户历史。

修改代码后先重新运行 `bash test.sh`，再运行窗口测试。脚本默认写入 .build，也可通过 TYPEX_BUILD_ROOT 指定其他目录。

## 1.0.3 刘海动效

打开「偏好设置 → 刘海计时」，在「节奏」下拉菜单换一档，空闲时会自动预览，点旁边的圆形播放按钮可重播。预览使用模拟音量，不录音、不采集窗口、不联网，也不写入听写历史。开始真实听写时，预览会立即让出刘海。

| 节奏 | 展开至目标宽度的 95% | 状态图标过渡 |
|---|---:|---:|
| 轻快 | 约 167 毫秒 | 220 毫秒 |
| 适中（默认） | 约 225 毫秒 | 299 毫秒 |
| 舒缓 | 约 275 毫秒 | 370 毫秒 |

展开用时来自 120 Hz 模拟时钟测试，图标过渡为设计时长。节奏仅影响显示，计时、听写和请求流程按真实时间运行。旧配置未保存节奏时自动采用「适中」。

录音波形使用两级平滑。转写时，系统符号 `progress.indicator` 的高亮在相邻辐条之间连续移动。润色时使用静止的 `wand.and.sparkles`，过渡结束即暂停刷新。收起时先淡出文字，随后收回轮廓。沿用 1.0.2 的应用图标。

- 在「偏好设置」中可关闭刘海计时。启用 macOS「减弱动态效果」后使用短淡入淡出，关闭平移动效和旋转。没有刘海时使用屏幕顶部胶囊。
- `bash test.sh --notch-live` 使用模拟音量在真实桌面运行 12 项刘海检查，涵盖预览、视图复用、暂停刷新、快速重启和退出。无需麦克风。
- `bash notch-cadence.sh` 在前台桌面以优化编译的测试程序运行一轮刘海动画，输出各阶段的绘制间隔和绘制耗时（毫秒）。这是应用绘制回调的统计，不能代表显示器实际呈现的每一帧。
- `bash notch-preview.sh --movie` 用相同绘制代码导出 8 秒、60 帧每秒的无声预览，需要 ffmpeg。背景与音量均为合成数据。将 `--quick` 或 `--relaxed` 放在 `--movie` 后可切换节奏。只导出关键帧可用 `bash notch-preview.sh`，附加 `--flat` 或 `--reduced` 可预览外接屏幕布局或减弱动效。
- 升级时只需替换应用。现有设置、钥匙串和历史会保留，无需重新导入。

### 应用图标

`Assets/TypeX.svg` 是适配后的矢量源文件，保留五条薄荷色声纹和玻璃底板，去掉贯穿中心的细线。日常构建直接使用预先渲染的 `Assets/TypeX-1024.png`，不要求安装额外的 SVG 库。修改矢量稿后，用 librsvg 重新生成母版，再执行构建。

```bash
rsvg-convert -w 1024 Assets/TypeX.svg -o Assets/TypeX-1024.png
bash build.sh
```

构建脚本会同时生成 TypeXMint.icns 和侧栏标志。16 与 32 像素图标采用独立的声纹像素对齐布局。所有刘海状态符号在应用运行时从系统读取。

## 代码结构

| 文件 | 职责 |
|---|---|
| Sources/TypeXApp.swift | 原生窗口、菜单栏、快捷键冲突处理和启动入口 |
| Sources/Session.swift | 每次录音的状态、取消、模型请求、历史与上屏 |
| Sources/Audio.swift | AVAudioEngine 录音、音量测量和单声道重采样 |
| Sources/Router.swift | OpenRouter 语音转写和文本润色，长录音按低音量点分段 |
| Sources/WindowCapture.swift | 锁定焦点窗口、OCR 兜底、输入前校验及剪贴板恢复 |
| Sources/Accessibility | 窗口编号和 AX 树读取、选区与光标标记 |
| Sources/Library.swift | 独立配置、钥匙串和 SQLite 历史 |
| Sources/Bootstrap.swift | 仅在显式调用本地一次性导入时执行，不加载原历史库 |
| Sources/Design.swift、Pages.swift、Window.swift | 听写、历史、模型及偏好 |
| Sources/NotchPanel.swift、NotchMotion.swift、NotchPainter.swift | 单个刘海面板、显示器刷新同步、弹簧动效、计时与状态符号 |

## 数据和网络

在「模型与润色」里可以分别填写两个 OpenRouter 模型 ID。1.0.3 默认使用 `microsoft/mai-transcribe-2.5` 转写语音，使用 `deepseek/deepseek-v4.1-flash-1017` 润色文本。替换语音模型时，需选择支持语音转写接口和 WAV 输入的模型。润色请求失败时，TypeX 会保留转写原文。

本机数据位于 `~/Library/Application Support/TypeX/` 的 preferences.json 与 history.sqlite 中。OpenRouter 凭据单独保存在 macOS 钥匙串。程序只用自身条目处理日常请求，正常启动无需 TypeWhisper。为避免冲突，默认快捷键会在检测到原版进程时暂时让出。

音频只送到 OpenRouter 的 [语音转写接口](https://openrouter.ai/docs/guides/overview/multimodal/audio)。润色时，原文及用户开启的可访问窗口文字发送到 OpenRouter 的文本接口。截图仅用于本地 Vision 识别。快照和录音不写入历史。历史包含原文、最终文字、应用名、时间、时长及上下文来源标记。应用无法读取已被目标程序隐藏或从未加载的文档内容。

窗口读取使用 [KWWKComputerUseCore 只读部分的改编代码](https://github.com/EYHN/kwwk-computer-use-core/tree/5201e300ceb58f2aaf501b20477aff5a912efb9a)，其 [MIT 许可](../Assets/KWWK-LICENSE.txt) 随应用提供。窗口编号解析依赖 macOS 的非公开符号，可用性可能随系统变化。

`bash build.sh` 生成本地签名构建。1.0.3 发行版的应用和磁盘映像使用 Developer ID 签名。切换签名、重新编译或变更位置后，macOS 可能重新请求权限。
