<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/cover-dark.png">
    <img src="docs/media/cover.png" width="100%" alt="TypeX · 会看上下文的 Mac 听写">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/Vita0818/TypeX/releases/download/v1.0.3/TypeX-1.0.3-macOS-arm64.dmg"><strong>下载 Mac 版</strong></a> · <a href="#开始使用">安装与设置</a> · <a href="#数据与权限">数据与权限</a> · <a href="README.en.md">English</a>
</p>

**TypeX 是一款为 Mac 设计的 AI 语音输入工具。** 中文里夹着英文项目名、文件名或变量名，照常说就好。语音转文字后，TypeX 会参考当前窗口校对拼写，把润色好的句子填回光标处。

## 名字就在上一行，何必再拼？

笔记里写着 `NovaZephyr-71`。再提到它，你大概只想念出名字，省得停下来交代「Z 要大写，71 前面有个短横线」。

> 转写原文　请把诺瓦泽夫71加入项目。<br>
> 校对结果　请把 **NovaZephyr-71** 加入项目。

按一次 <kbd>⌘</kbd> <kbd>.</kbd> 开始说话，再按一次结束。文字会填进你刚才的输入框。中途想取消，按 <kbd>Esc</kbd>。

## 不用切到听写窗口

录音时，刘海旁的波形跟着声音跳动。说完后，抬眼就能看到转写和润色进度。没有刘海时，提示会出现在屏幕上沿。

<p align="center">
  <img src="docs/media/notch.gif" width="560" alt="8 秒动效预览，使用模拟音量，依次展示录音计时、转写、润色和完成状态">
</p>

- **临时改口**，说「周三，哦不，周四见」，默认润色会整理成「周四见」。
- **给 AI 编程助手口述需求**，说「这个函数为什么返回空值」，TypeX 会把问题写进输入框，等你发送。
- **等结果时切了窗口**，TypeX 检测到窗口变化就会跳过这次粘贴。你可以从[历史记录](docs/media/History.png)复制结果，也能找回转写原文。

## 开始使用

适用于 **Apple Silicon Mac（M 系列），macOS 14 及以上**。需要网络和你自己的 **OpenRouter API 密钥**，模型调用可能产生费用。应用界面为简体中文。

1. [下载 TypeX 1.0.3 的 DMG](https://github.com/Vita0818/TypeX/releases/download/v1.0.3/TypeX-1.0.3-macOS-arm64.dmg)，打开后把 TypeX 拖入「应用程序」。[版本说明与校验文件](https://github.com/Vita0818/TypeX/releases/tag/v1.0.3)
2. 从「应用程序」打开 TypeX，在「模型与润色」中填入 OpenRouter 密钥，点「保存」。语音转写和文本润色可以分别指定模型，润色提示词也可以自行修改。
3. 在「听写」页允许使用麦克风和辅助功能。点击麦克风可以试录，试录时不会读取其他窗口。要体验上下文纠错，请在目标应用里用快捷键听写。

**试一次中英文混合听写。** 新建一条备忘录，第一行写下 `项目代号 NovaZephyr-71`。另起一行，按 <kbd>⌘</kbd> <kbd>.</kbd> 说「请把诺瓦泽夫七十一加入项目」，再按一次结束。去「历史记录」点「查看转写原文」，对比前后变化。

<details>
<summary>从源码构建（Swift 6）</summary>

在终端运行以下命令，从源码构建本地签名的应用。

```bash
git clone https://github.com/Vita0818/TypeX.git
cd TypeX
bash build.sh
open -R "$(cat .build/latest.txt)"
```

最后一条命令会在 Finder 里选中 `TypeX.app`。把它拖到「应用程序」后打开。

</details>

<details>
<summary>查看听写界面</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/Dark.png">
  <img src="docs/media/TypeX.png" width="818" alt="TypeX 听写首页，可分别开关屏幕上下文和自动润色">
</picture>

</details>

## 中英混说和 AI 编程

在 macOS 上写代码时，光标附近可能已经有 `fetchUserByID`。想给 Codex 或 Claude Code 口述一段提示词，可以在同一窗口里问「帮我检查一下 fetch user by ID 为什么返回空值」。如果编辑器向辅助功能提供了函数名，TypeX 就能参考它的大小写。写好后，你可以先检查再发送。

「偏好设置 → 口述语言」默认使用「自动 · 中英混说」。如果某次没识别对，先在历史记录里对照原文和结果。部分应用只提供界面上的按钮和标题，TypeX 也可能读不到文档正文。

## 数据与权限

**默认开启「屏幕上下文」和「自动润色」。** 在「听写」页关闭「屏幕上下文」，仍可润色口述内容。关闭「自动润色」，就只做语音转写。

| 数据 | 去向 |
| --- | --- |
| 录音 | 发送到 OpenRouter 语音转写接口。TypeX 不把录音写入历史。 |
| 文字 | 润色时，原文通过 OpenRouter 发给文本模型。开启上下文时，还会附上当前窗口能读到的文字，可能包括光标前后、选区和已加载的屏外内容。 |
| 窗口截图 | 读不到文字时，可选用本机 OCR。只有这一步需要屏幕录制权限。图片不上传、不保存，识别出的文字可随润色请求发送。 |
| 密钥与历史 | 密钥保存在 macOS 钥匙串。原文、结果及听写记录保存在本机，默认保留 30 天，可搜索、复制或删除。历史不含窗口快照。 |

## 开发与致谢

TypeX 是原生 macOS 应用，使用 Swift 和 SwiftUI 构建，运行时只依赖系统框架与 SQLite。详见[开发指南](docs/DEVELOPMENT.md)，包括构建与测试、刘海动效、代码结构和数据存储。

窗口文字读取改编自 [KWWKComputerUseCore](https://github.com/EYHN/kwwk-computer-use-core/tree/5201e300ceb58f2aaf501b20477aff5a912efb9a) 的只读组件，相关 [MIT 许可](Assets/KWWK-LICENSE.txt) 随仓库提供。
