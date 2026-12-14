<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/cover-dark.png">
    <img src="docs/media/cover.png" width="100%" alt="TypeX · 会看上下文的 Mac 听写">
  </picture>
</p>

<p align="center">
  <a href="#开始使用"><strong>开始使用</strong></a>　·　<a href="#数据与权限">数据与权限</a>　·　<a href="docs/DEVELOPMENT.md">开发指南</a>
</p>

## 名字就在上一行，何必再拼？

笔记里写着 `NovaZephyr-71`。再提到它，你大概只想念出名字，省得停下来交代「Z 要大写，71 前面有个短横线」。

**TypeX 是一款原生 macOS 听写工具。** 它会参考当前窗口里的文字，帮你校对人名、项目名和代码标识符。

> 转写原文　请把诺瓦泽夫71加入项目。<br>
> 校对结果　请把 **NovaZephyr-71** 加入项目。

按一次 <kbd>⌘</kbd> <kbd>.</kbd> 开始说话，再按一次结束。文字会填进你刚才的输入框。中途想取消，按 <kbd>Esc</kbd>。

## 不用切到听写窗口

录音时，刘海旁的波形跟着声音跳动。说完后，抬眼就能看到转写和润色进度。没有刘海时，提示会出现在屏幕上沿。

<p align="center">
  <img src="docs/media/notch.gif" width="560" alt="8 秒动效预览，使用模拟音量，依次展示录音计时、转写、润色和完成状态">
</p>

- **临时改口**，说「周三，哦不，周四见」，默认润色会整理成「周四见」。
- **给 AI 提问**，说「这个函数为什么返回空值」，问题会写进输入框，等你发送。
- **等结果时切了窗口**，TypeX 检测到窗口变化就会跳过这次粘贴。你可以从[历史记录](docs/media/History.png)复制结果，也能找回转写原文。

## 开始使用

需要 **Apple Silicon Mac**、macOS 14 或更高版本、Swift 6 工具链，以及你自己的 **OpenRouter API 密钥**。转写和润色需要联网，模型调用可能产生费用。

在终端运行以下命令，从源码构建本地签名的应用。

```bash
git clone https://github.com/Vita0818/TypeX.git
cd TypeX
bash build.sh
open -R "$(cat .build/latest.txt)"
```

最后一条命令会在 Finder 里选中 `TypeX.app`。把它拖到「应用程序」后打开。

1. 在「模型与润色」中填入 OpenRouter 密钥，点「保存」。这里也能分别更换转写和润色模型，自定义润色提示词。
2. 在「听写」页允许使用麦克风和辅助功能。点击麦克风可以试录，试录时不会读取其他窗口。
3. 新建一条备忘录，第一行写下 `项目代号 NovaZephyr-71`。另起一行，按 <kbd>⌘</kbd> <kbd>.</kbd> 听写上面的项目名例句。再按一次结束，去「历史记录」点「查看转写原文」，对比前后变化。

<details>
<summary>查看听写界面</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/Dark.png">
  <img src="docs/media/TypeX.png" width="818" alt="TypeX 听写首页，可分别开关屏幕上下文和自动润色">
</picture>

</details>

## 数据与权限

**默认开启「屏幕上下文」和「自动润色」。** 在「听写」页关闭「屏幕上下文」，仍可润色口述内容。关闭「自动润色」，就只做语音转写。

| 数据 | 去向 |
| --- | --- |
| 录音 | 发送到 OpenRouter 语音转写接口。TypeX 不把录音写入历史。 |
| 文字 | 润色时，原文通过 OpenRouter 发给文本模型。开启上下文时，还会附上当前窗口能读到的文字，可能包括光标前后、选区和已加载的屏外内容。 |
| 窗口截图 | 读不到文字时，可选用本机 OCR。只有这一步需要屏幕录制权限。图片不上传、不保存，识别出的文字可随润色请求发送。 |
| 密钥与历史 | 密钥保存在 macOS 钥匙串。原文、结果及听写记录保存在本机，默认保留 30 天，可搜索、复制或删除。历史不含窗口快照。 |

## 开发与致谢

TypeX 使用 Swift 和 SwiftUI 构建，运行时只依赖系统框架与 SQLite。详见[开发指南](docs/DEVELOPMENT.md)，包括构建与测试、刘海动效、代码结构和数据存储。

窗口文字读取改编自 [KWWKComputerUseCore](https://github.com/EYHN/kwwk-computer-use-core/tree/5201e300ceb58f2aaf501b20477aff5a912efb9a) 的只读组件，相关 [MIT 许可](Assets/KWWK-LICENSE.txt) 随仓库提供。
