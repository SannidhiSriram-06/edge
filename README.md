<p align="center">
  <img alt="Edge" src="docs/edge/logo.svg" width="120">
</p>

<h1 align="center">Edge</h1>

<p align="center"><strong>Run open AI models on your own computer, in an app that shows you exactly what it is doing.</strong></p>

<p align="center">
  <a href="https://github.com/SannidhiSriram-06/edge/releases/latest"><img src="https://img.shields.io/badge/-Download%20for%20macOS-ef6f2e?style=flat-square&logo=apple&logoColor=050505" alt="Download Edge for macOS"></a>
  <a href="https://edge-local.vercel.app"><img src="https://img.shields.io/badge/website-edge--local.vercel.app-050505?style=flat-square" alt="Website"></a>
  <img src="https://img.shields.io/badge/Apple%20silicon-arm64-050505?style=flat-square" alt="Apple silicon">
  <img src="https://img.shields.io/badge/license-Apache%202.0-gray?style=flat-square" alt="Apache 2.0">
</p>

<p align="center">
  <img alt="The Models page with Mistral 7B serving, its share of memory, and the downloaded models below" src="site/img/models-light.jpg" width="900">
</p>

Edge is a **fork of [Magnitude](https://github.com/magnitudedev/magnitude)**, the open source inference engine that spreads models across your GPU, RAM and SSD. Since 0.2.0 Edge is a native SwiftUI Mac app over that engine.

> Edge is an independent, personal fork, built largely with Claude Code and still a work in progress. It is not made by, endorsed by, or supported by the Magnitude team. Magnitude and its marks belong to their owners. For the upstream project, docs and community, go to [magnitude.dev](https://magnitude.dev).

## What Edge adds

- **A native Mac app.** Warm paper in light, warm charcoal in dark, with a clay, olive or fig accent.
- **Chat that shows its work.** Speed under every reply, thinking levels, two models side by side, chat with a folder, and a sandboxed panel for code.
- **A Models page that shows memory.** What is serving, what it takes, and what else your Mac is using. Explore Hugging Face with size, speed and fit for each version.
- **A command palette.** ⌘K goes anywhere, loads a model or stops it. ⌘1, ⌘2 and ⌘3 jump between pages.
- **A local API** that other apps on your Mac can use.
- **Web search and fact check, only if you add a key** (Tavily, Exa). Those requests leave your Mac.

<p align="center">
  <img alt="A chat answered by Mistral 7B running on the Mac" src="site/img/chat-dark.jpg" width="900">
</p>

## Download

Get the latest installer from the [Releases page](https://github.com/SannidhiSriram-06/edge/releases/latest), or see the [website](https://edge-local.vercel.app).

| Platform | File | Requirements |
|---|---|---|
| macOS | `Edge-<version>-arm64.dmg` | Apple silicon (M1 or later) |

Windows and Intel Macs are not built for Edge yet (a Windows build is on hold until it can be tested on a real Windows machine). The upstream [Magnitude](https://github.com/magnitudedev/magnitude) installers cover those.

### Linux (experimental)

For x64 and arm64, on Ubuntu, Debian and Fedora. The same command installs and updates:

```sh
curl -fsSL https://raw.githubusercontent.com/SannidhiSriram-06/edge/main/linux/install.sh | sh
```

It is built and started on test machines without a GPU, so model speed and GPU support on Linux are untested. Web search is in the Mac app only. Remove Magnitude's own package first if you have it.

### macOS

1. Open the `.dmg` and drag **Edge** into **Applications**.
2. Open Edge from Applications.

**If macOS says the app "can't be opened":** Edge is signed ad hoc, not with a paid Apple Developer ID, and it is not notarized, so Gatekeeper warns the first time. Right-click (or Control-click) **Edge** in Applications, choose **Open**, then **Open** again. Or remove the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/Edge.app
```

If you would rather not trust a binary from the internet, [build it yourself](#build-from-source).

**The first time a model loads,** Edge measures your machine and tunes its kernels. That takes a few minutes and uses extra memory while it runs. Later loads skip it.

### Updating

Run this to install the latest release over your current one. It checks the download against the release's checksum, and your models and chats are kept.

```sh
curl -fsSL https://raw.githubusercontent.com/SannidhiSriram-06/edge/main/mac/update.sh | sh
```

### Your data

Edge keeps models, chats and settings in `~/.magnitude`, the same folder Magnitude uses. That means Edge picks up models you already downloaded, and it also means you should not run Edge and Magnitude at the same time.

### What Edge cannot do

Edge runs GGUF language models on Apple silicon. It does not generate images, and it does not update itself; run the command under [Updating](#updating).

## Build from source

macOS on Apple silicon, with [Bun](https://bun.sh) and the Rust toolchain from `rust-toolchain.toml`. The Mac app takes the service and engine from an existing Edge app; see [mac/README.md](mac/README.md).

```sh
bun install
bun packages/version/scripts/generate-version.ts --dev
bun run icn:build:release        # the engine
cd mac && ./build.sh && ./package.sh
```

## What's under the hood

- `inference/` is the Rust engine, the Seismic kernel language and compiler, and native kernels for Metal, CUDA, Vulkan and CPU.
- `packages/` holds the service, the client libraries and shared code.
- `mac/` is the SwiftUI app.
- `web/` and `desktop/` are the browser interface and the earlier Electron shell.
- `site/` is the website.

Edge is based on Magnitude 0.3.38. Why Magnitude is fast and which models and hardware it supports are covered in the [Magnitude README](https://github.com/magnitudedev/magnitude#readme) and [docs](https://docs.magnitude.dev).

## License

[Apache License 2.0](LICENSE), the same as Magnitude. You can use Edge, fork it, change it and ship it, including in commercial work, as long as you keep the [LICENSE](LICENSE) and [NOTICE](NOTICE) files and say what you changed. The software is provided "as is", with no warranty and no liability for the author. Edge's changes are copyright SannidhiSriram-06; Magnitude's original code is copyright Magnitude AI Inc. Edge is a modified version of Magnitude, and the changes are visible in this repository's history.
