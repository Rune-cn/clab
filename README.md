<div align="center">

<img src="assets/app_icon.png" alt="clab" width="112" />

# clab

**An open-source LLM client for mobile and desktop — a fork of [Kelivo](https://github.com/Chevey339/kelivo).**

Use every major model in one app, give it a workspace to get real work done, and keep your data on your own device.

<p>
  <a href="https://github.com/Rune-cn/clab/releases/latest"><img src="https://img.shields.io/github/v/release/Rune-cn/clab?style=flat-square&amp;label=release" alt="Latest release" /></a>
  <a href="https://github.com/Rune-cn/clab/releases"><img src="https://img.shields.io/github/downloads/Rune-cn/clab/total?style=flat-square" alt="Downloads" /></a>
  <a href="https://github.com/Rune-cn/clab/stargazers"><img src="https://img.shields.io/github/stars/Rune-cn/clab?style=flat-square" alt="Stars" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Rune-cn/clab?style=flat-square" alt="License" /></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/built%20with-Flutter-02569B?style=flat-square&amp;logo=flutter&amp;logoColor=white" alt="Built with Flutter" /></a>
</p>

Package `app.clab` · [Download](#-download) · [Report an Issue](https://github.com/Rune-cn/clab/issues)

**English** · [简体中文](README_ZH_CN.md)

</div>

## 💡 Overview

clab is a cross-platform LLM client built with Flutter for Android, iOS, macOS, Windows and Linux, forked from Kelivo. Connect your own API keys or sign in with a supported subscription, and switch between OpenAI, Gemini, Claude, DeepSeek, OpenRouter and any OpenAI-compatible service without switching apps.

clab goes beyond chat. Models can search the web, call MCP servers, follow skills and remember what matters to you. Bind a conversation to a **workspace** and the model can read and edit files and run commands: inside a Linux sandbox on your phone, or in a native shell on your computer.

Conversations, settings and files are stored locally. clab has no account system of its own; back up to WebDAV or S3-compatible storage whenever you choose.

## 🍴 What this fork changes

clab tracks [Chevey339/kelivo](https://github.com/Chevey339/kelivo) and keeps the upstream feature set. The differences are branding and distribution:

| Area | In this fork |
| --- | --- |
| Android package / Apple bundle id | `app.clab` (`app.clab.ShareExtension`, `app.clab.GenerationActivityExtension`, `app.clab.RunnerTests`) |
| Display name | clab |
| Sponsors | the sponsor cards on the provider page, the Sponsor page and its settings entry are removed |
| Links | upstream website, user guide, QQ group and Discord entries are removed; GitHub links point at this repository |
| Update check | reads `https://api.github.com/repos/Rune-cn/clab/releases/latest` and downloads from this repository's releases |
| Signing | Android release builds are signed with this fork's own keystore |

Upstream-only distribution channels (App Store, TestFlight, HarmonyOS build) are not republished here.

## 📸 Screenshots

<p align="center">
  <img src="docx/screenshot_1.png" alt="Chat with Markdown, tables and math" width="200" />
  <img src="docx/screenshot_2.png" alt="Agent working in a workspace" width="200" />
  <img src="docx/screenshot_3.png" alt="Terminal in the Linux sandbox" width="200" />
  <img src="docx/screenshot_4.png" alt="Web search with citations" width="200" />
</p>

## 🚀 Download

| Platform | Get clab | Package | Requirements |
| --- | --- | --- | --- |
| Android | [Releases](https://github.com/Rune-cn/clab/releases) | APK (`arm64-v8a` only) | Android 7.0 or later |
| iOS / iPadOS | build from source | unsigned IPA from Xcode, signed with your own certificate | iOS 15.0 or later |
| macOS | build from source | DMG from Xcode, signed with your own certificate | macOS 12.0 or later, Apple silicon or Intel |
| Windows | build from source | `flutter build windows` | Windows 10 or 11 |
| Linux | build from source | `flutter build linux` | x86_64 |

Only the Android build is produced by this fork today; the other platforms build from source with the toolchain below.

Linux uses the system player for video playback. Install `ffmpeg` for video covers with AppImage or tar.gz builds.

## 🧭 Getting Started

1. **Add a model provider.** Open **Settings → Providers**, enter an API key for a preset provider or add your own endpoint, then fetch its model list. To use a ChatGPT, Grok or Kimi Code account instead, sign in from the **Accounts** tab under **Add Provider**.
2. **Start a conversation.** Select a model from the input bar. Turn on web search, MCP servers, tools or reasoning for the current chat from the same bar.
3. **Let the model work with files (optional).** Open **Settings → Workspace & environment** and create a workspace, then bind it to a conversation from the chat. On Android and iOS, install the Linux environment on the same page first; the iOS environment is bundled with the app, so nothing is downloaded.

## ✨ Features

### 🧠 Models and Providers

- **Native protocols**: OpenAI Chat Completions and Responses API, Google Gemini and Vertex AI, and Anthropic Claude, plus any OpenAI-compatible endpoint, including self-hosted models.
- **Built-in presets** for OpenAI, Gemini, Claude, DeepSeek, OpenRouter, SiliconFlow, Alibaba Cloud, Zhipu AI, xAI, ByteDance and more.
- **Account sign-in**: use a ChatGPT (Codex), Grok or Kimi Code account directly. clab syncs the available models and shows your usage limits.
- **Model capabilities**: set input and output modalities, tool use and reasoning per model. Choose a reasoning level from off to maximum, or set a custom token budget.
- **Provider-side tools**, where supported: native web search, URL context, code execution, code interpreter and image generation.
- **Multiple API keys** per provider, with round-robin, priority, least-used or random load balancing and automatic error tracking.
- **Request control**: custom headers and request body at the provider, model or assistant level; HTTP, HTTPS or SOCKS5 proxy per provider; Claude prompt caching; balance lookup; automatic retry with exponential backoff.
- **Organization and sharing**: group providers, and share or import provider configurations as a QR code or text.

### 🤖 Agent and Workspaces

- **Workspaces**: bind a conversation to a workspace to give the model eight tools: `shell`, `read_file`, `view_image`, `write_file`, `edit_file`, `list_dir`, `glob` and `grep`. Command output streams live, file edits appear as diffs, and file access outside authorized folders and desktop commands ask for approval. A conversation can explicitly enable Full access to skip ordinary tool approvals, including MCP and supported local actions.
- **A Linux sandbox on your phone**: Android runs Ubuntu, Debian or Alpine Linux through PRoot, or a rootfs image you import. iOS includes Alpine Linux based on iSH, so nothing needs to be downloaded. Install Python, Node.js, Git, SSH and other common tools from the app, and choose the fastest apt/apk, pip and npm mirrors after a speed test.
- **Native on desktop**: on macOS, Windows and Linux, tools run in your system shell, in an app-managed folder or a folder you link from your computer.
- **Files and terminal**: browse workspace files with previews for Markdown, HTML, CSV, images and text. Mobile has an in-app terminal; on desktop, open the workspace in your system terminal. On mobile, you can also mount up to 10 external folders into the sandbox, read-only or read-write.
- **Environment variables** shared by all workspaces, with controls that keep their values out of command output.
- **Skills**: import skills (a folder with a `SKILL.md`) from pasted Markdown, a `.md` or `.zip` file, or a GitHub URL. Enable them per assistant or per conversation. The bundled *skill-creator* skill helps the model write new ones.
- **MCP**: connect Model Context Protocol servers over Streamable HTTP, SSE or STDIO, with OAuth sign-in, JSON import, per-tool approval and a built-in fetch server. STDIO servers run natively on desktop and inside the Linux sandbox on mobile.
- **Ask user**: the model can pause to ask you multiple-choice or open questions, then continue with your answers.
- **Device tools**: time, clipboard, calculator and text-to-speech on every platform; calendar and location on Android and iOS; screen time on Android; weather, reminders and Apple Health data on iOS.
- **Scheduled tasks**: run a prompt with a chosen assistant on a schedule, such as a morning briefing. Results are saved as conversations. Available on Android and desktop.

### 🧩 Assistants, Memory and Context

- **Assistants**: each assistant has its own model, system prompt with template variables, preset messages, sampling parameters, context limit, custom request, tools, MCP servers, skills, default workspace, quick phrases, regex replacement rules, avatar and chat background. Organize assistants with tags.
- **Long-term memory**: with auto-organize turned on, a background pipeline decides after each conversation what is worth remembering, then extracts, deduplicates and merges it into four types: identity, workflow, voice and instructions. Memories can be global or limited to one assistant. You can browse, edit and archive every memory, maintain a structured user profile, and inspect each background run step by step. Injected memories stay stable so prompt caching keeps working.
- **World books**: entries triggered by keywords or regular expressions, injected at a configurable position, role and depth.
- **Instruction injection**: reusable prompt cards, such as the built-in Learning Mode, applied before you send a message.
- **Plugins**: installable packages that add prompt fragments, host I/O, MCP tools and UI slots to the assistants you enable them for. Lua packages run in a sandbox, JavaScript packages run in the workspace Node host; [docs/plugins.md](docs/plugins.md) explains how to write one.
- **Conversation tools**: context compression into a new chat, branches, response versions, temporary chats that are never saved, follow-up suggestions, and a per-chat model and system prompt. The descriptions of built-in tools can also be edited.

### 🔍 Search, Voice and Vision

- **Web search** with 24 services: Bing, DuckDuckGo, SearXNG, Brave, Exa, Tavily, Jina, Perplexity, Serper, Firecrawl, You.com, LinkUp, Parallel, Querit, TinyFish, AnySearch, Grok, Ollama, Bocha, Metaso, Zhipu, Doubao, StepFun and Kelivo. Multiple API keys are rotated automatically, and answers show their cited sources.
- **Text-to-speech**: the system voice, or OpenAI, Gemini, Azure, ElevenLabs, MiniMax, Qwen, Groq, xAI, MiMo, StepFun and Fish Audio.
- **Speech recognition**: the system recognizer, offline on-device models, or cloud services from OpenAI (Realtime), DashScope, Volcengine, MiMo and StepFun.
- **Multimodal input**: images, PDF and Word documents, text and code files, and audio for models that accept it. OCR with a dedicated vision model, and configurable image compression.
- **Image generation** with image-output models and provider tools, and an image mode in the input bar.
- **Translation**: translate a message in place, or use the dedicated translation page.

### 📝 Reading and Organizing

- **Rendering**: Markdown, syntax-highlighted code, LaTeX math, tables, Mermaid diagrams with PNG export, and HTML preview.
- **Export**: save a message or a selection as Markdown, plain text or a rendered image.
- **Navigation**: a minimap for long conversations, search across all conversations, pinning, and moving conversations between assistants.
- **Statistics**: an activity heatmap, token usage (input, output and cached), and rankings by model and assistant.

### 🎨 Appearance

- Light and dark mode, Android 12+ dynamic color, built-in palettes, and custom themes that can be shared as JSON.
- Chat wallpapers and gradient backgrounds. Message bubbles can use the theme default, frosted glass or a solid fill, with adjustable colors, borders, corner radius and blur.
- System fonts, imported font files, or Google Fonts downloaded on demand, set separately for the interface and for code.
- Interface in English, Simplified Chinese and Traditional Chinese.

### 🔒 Data and Privacy

- **Local storage**: conversations, settings and attachments stay on your device.
- **Backup and restore**: WebDAV, S3-compatible storage, or a local file. Restore by overwriting or merging.
- **Local copies**: automatic on-device snapshots with weekly and monthly retention. A copy is always saved before a restore.
- **Import** from Cherry Studio and Chatbox.
- **Diagnostics**: request logs, context logs that show exactly what was sent to the model, and a storage usage breakdown.

### 🔗 System Integration

- **Mobile**: generation continues in the background with completion notifications, Live Activities on iOS, and Live Updates or a floating status capsule on Android. Share text and files to clab from other apps, or send selected text to it from the Android text selection menu.
- **Desktop**: a multi-pane layout, customizable keyboard shortcuts including a global shortcut to show or hide clab, system tray, drag-and-drop attachments, and window size and position restored between launches.

## 📊 Platform Differences

Most features work on every platform. These depend on the operating system:

| Capability | Android | iOS | macOS / Windows / Linux |
| --- | --- | --- | --- |
| Workspace runtime | Linux sandbox (PRoot) | Linux sandbox (iSH) | Native shell |
| Linux distributions | Ubuntu, Debian, Alpine or imported rootfs | Alpine (included) | — |
| Terminal | In-app | In-app | System terminal |
| Access to outside folders | Up to 10 mounted folders | Up to 10 mounted folders | Link any local folder |
| MCP over STDIO | In sandbox | In sandbox | Native |
| Scheduled tasks | ✓ | — | ✓ |
| Background generation | Notification, Live Updates, floating capsule | Extra background time, Live Activities | While clab is running |
| Platform-specific device tools | Calendar, location, screen time | Calendar, location, weather, reminders, Health | — |
| Global shortcut and system tray | — | — | ✓ |

On desktop, workspace commands run with your user account's permissions and are not sandboxed. Keep command approval turned on for workspaces that contain important files.

## 🔧 Building from Source

**Requirements**

- Flutter 3.47.6 (Dart 3.13, matching CI)
- The toolchain for your target platform: Android SDK, Xcode, or Visual Studio with the "Desktop development with C++" workload
- Linux only (Debian/Ubuntu package names): `clang cmake ninja-build pkg-config libgtk-3-dev libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libkeybinder-3.0-dev libayatana-appindicator3-dev`
- iOS only: `brew install meson ninja llvm lld`. The Xcode build compiles the iSH sandbox and prepares the Alpine Linux image automatically.
- Android only: `python3`, `curl` and `tar`. The Gradle build downloads the PRoot binaries automatically.

```bash
git clone https://github.com/Rune-cn/clab.git
cd clab
flutter pub get
flutter run
```

Several packages are vendored under [`dependencies/`](dependencies) and referenced by path, so no extra setup is needed for them. See [AGENTS.md](AGENTS.md) for the project structure and code conventions.

## 🤝 Contributing

Issues and pull requests are welcome. Before opening a pull request, run the same checks as CI:

```bash
dart format lib test
dart analyze --fatal-infos lib test
flutter test
```

- **Bug reports and feature requests**: use the [issue templates](https://github.com/Rune-cn/clab/issues/new/choose).
- **UI changes**: follow the UI guidelines in [AGENTS.md](AGENTS.md), including separate mobile and desktop layouts for new pages.
- **Localization**: strings live in [`lib/l10n`](lib/l10n), with `app_en.arb` as the template. Run `flutter gen-l10n` after editing and commit the generated files.

## 🙏 Acknowledgements

- [RikkaHub](https://github.com/re-ovo/rikkahub), whose beautiful and practical design inspired Kelivo's interface.
- [Minis](https://github.com/OpenMinis/OpenMinis): Kelivo's iOS Linux sandbox is built on its [iSH-ARM64](https://github.com/OpenMinis/ish-arm64) port, and much of the workspace feature draws on its design.
- [iSH](https://github.com/ish-app/ish), the upstream Linux shell for iOS behind the iOS sandbox.
- [PRoot](https://github.com/termux/proot) and [Termux](https://termux.dev), which power the Android Linux sandbox.
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx), which provides offline speech recognition.
- Every open-source package Kelivo depends on, listed in [`pubspec.yaml`](pubspec.yaml).

Full third-party notices for the sandbox components are in [`ios/sandbox/NOTICE`](ios/sandbox/NOTICE) and [`android/app/src/main/jniLibs/NOTICE`](android/app/src/main/jniLibs/NOTICE).

## 📄 License

clab is a fork of Kelivo and is licensed under the [GNU Affero General Public License v3.0](LICENSE).
