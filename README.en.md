<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/cover-en-dark.png">
    <img src="docs/media/cover-en.png" width="100%" alt="TypeX · Context-aware dictation for Mac">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/Vita0818/TypeX/releases/download/v1.0.3/TypeX-1.0.3-macOS-arm64.dmg"><strong>Download for Mac</strong></a> · <a href="#get-started">Setup</a> · <a href="#privacy-and-permissions">Privacy</a> · <a href="README.md">简体中文</a>
</p>

**TypeX is a native macOS dictation app for people who switch between Chinese and English.** Dictate in Chinese and use the English names you see in your editor. TypeX can check the spelling against text in the active window and paste the result at your cursor.

## Say the name once

Your notes already say `NovaZephyr-71`. When you mention it again, you can just say the name. The line above gives TypeX a clue about the capital Z and the hyphen.

> Raw　请把诺瓦泽夫71加入项目。<br>
> Edited　请把 **NovaZephyr-71** 加入项目。

Both sentences mean “Please add NovaZephyr-71 to the project.” The first spells the name phonetically in Chinese. The second uses the spelling from the document.

Press <kbd>⌘</kbd> <kbd>.</kbd> to start dictating and press it again to finish. Press <kbd>Esc</kbd> to cancel.

## Stay in the app you're using

The waveform beside the notch follows your voice. When you stop, the indicator shows transcription and editing progress. On displays without a notch, it appears at the top of the screen.

<p align="center">
  <img src="docs/media/notch.gif" width="560" alt="Eight-second preview of recording, transcription, editing and completion with simulated audio levels">
</p>

- **Change your mind mid-sentence.** The default editing prompt turns “Wednesday, sorry, Thursday at three” into “Thursday at three.”
- **Dictate a prompt.** Ask “Why does this function return null?” and review the question in the input field before sending it.
- **Switch windows.** If the active window has changed by the time the text is ready, TypeX skips the paste. Copy the result or the original transcript from [History](docs/media/History.png).

## Get started

You'll need an **Apple Silicon Mac running macOS 14 or later**, an internet connection and your own **OpenRouter API key**. Model usage may incur charges. The app interface is in Simplified Chinese.

1. [Download the TypeX 1.0.3 disk image](https://github.com/Vita0818/TypeX/releases/download/v1.0.3/TypeX-1.0.3-macOS-arm64.dmg). Open it and drag TypeX to Applications. [Release notes and checksum](https://github.com/Vita0818/TypeX/releases/tag/v1.0.3)
2. Open TypeX from Applications. Under **模型与润色** (Models & editing), enter your OpenRouter key and click **保存** (Save). You can change the speech model, text model and editing prompt separately.
3. On **听写** (Dictation), allow microphone and accessibility access. Clicking the microphone starts a trial without window context. To try context-aware dictation, use the shortcut from another app.

**Try it in Notes.** Enter `Project name NovaZephyr-71`. On the next line, press <kbd>⌘</kbd> <kbd>.</kbd> and say “Please add Nova Zephyr seventy-one to the project.” Press the shortcut again. In **历史记录** (History), click **查看转写原文** (Show transcript) to compare the two versions.

<details>
<summary>Build from source with Swift 6</summary>

```bash
git clone https://github.com/Vita0818/TypeX.git
cd TypeX
bash build.sh
open -R "$(cat .build/latest.txt)"
```

Finder selects the locally signed `TypeX.app`. Move it to Applications before opening it.

</details>

<details>
<summary>View the dictation screen</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/Dark.png">
  <img src="docs/media/TypeX.png" width="818" alt="Dictation screen with separate toggles for screen context and automatic editing">
</picture>

</details>

## Voice input for coding

Suppose `fetchUserByID` appears in your editor. When you dictate a prompt for Codex or Claude Code, you might say “fetch user by ID.” If the active window exposes the identifier, TypeX can use its capitalization. Review the prompt and send it when you're ready.

In **偏好设置 → 口述语言** (Preferences → Spoken language), the default **自动 · 中英混说** accepts Chinese and English together. Some apps expose only their window title and buttons. In that case, TypeX may have no code or document text to reference.

## Privacy and permissions

**Screen context and automatic editing are on by default.** On the Dictation screen, turn off **屏幕上下文** to edit the transcript without window text. Turn off **自动润色** for transcription alone.

| Data | How TypeX uses it |
| --- | --- |
| Audio | Sent to the OpenRouter speech-to-text endpoint. TypeX does not save recordings in history. |
| Text | Editing sends the transcript to the text model via OpenRouter. With screen context on, the request can include accessible text from the active window, including selected text, text around the cursor and content scrolled out of view. |
| Screenshots | Optional local OCR needs Screen Recording permission. If direct reading fails, TypeX can recognize text in a window image on your Mac. Only the recognized text can go to the editing model. TypeX neither saves nor uploads the image. |
| Key and history | TypeX stores the API key in macOS Keychain and uses it to authenticate requests to OpenRouter. Transcripts, edited text and session details are stored locally for 30 days by default. You can search, copy or delete entries. History excludes window snapshots. |

## Development and credits

Built with Swift and SwiftUI, TypeX uses system frameworks and SQLite. See the [developer guide in Chinese](docs/DEVELOPMENT.md) for the build, tests, motion settings, code structure and storage details.

The window reader adapts read-only components of [KWWKComputerUseCore](https://github.com/EYHN/kwwk-computer-use-core/tree/5201e300ceb58f2aaf501b20477aff5a912efb9a). The [MIT notices for these components](Assets/KWWK-LICENSE.txt) are included.
