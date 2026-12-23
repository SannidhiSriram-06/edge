<p align="center">
  <img alt="Edge" src="docs/edge/logo.svg" width="120">
</p>

<h1 align="center">Edge</h1>

<p align="center"><strong>Run open AI models on your own computer, in an app that shows you what it is doing.</strong></p>

<p align="center">
  <a href="https://github.com/SannidhiSriram-06/edge/releases/latest"><img src="https://img.shields.io/badge/-Download-ef6f2e?style=flat-square" alt="Download Edge"></a>
  <a href="https://edge-local.vercel.app"><img src="https://img.shields.io/badge/website-edge--local.vercel.app-050505?style=flat-square" alt="Website"></a>
  <img src="https://img.shields.io/badge/macOS%2015%2B-Apple%20silicon-050505?style=flat-square" alt="macOS 15 or later, Apple silicon">
  <img src="https://img.shields.io/badge/license-Apache%202.0-gray?style=flat-square" alt="Apache 2.0">
</p>

<p align="center">
  <img alt="The Models page with Mistral 7B serving, its share of memory, and the downloaded models below" src="site/img/models-light.jpg" width="900">
</p>

> **Do not run Edge and Magnitude at the same time.** They share the folder `~/.magnitude` and the local port 10100. Quit Magnitude (and any `magnitude serve`) before opening Edge.

Edge is an independent, personal fork of [Magnitude](https://github.com/magnitudedev/magnitude), built largely with Claude Code and still a work in progress. It is not made by, endorsed by, or supported by the Magnitude team.

## Contents

- [Requirements](#requirements)
- [Install on a Mac](#install-on-a-mac)
- [Install on Linux](#install-on-linux-experimental)
- [First run](#first-run)
- [What you can do](#what-you-can-do)
- [Updating](#updating)
- [Your data](#your-data)
- [Troubleshooting](#troubleshooting)
- [What changed from Magnitude](#what-changed-from-magnitude)
- [Build from source](#build-from-source)

## Requirements

| | |
|---|---|
| Mac | **macOS 15 or later**, Apple silicon (M1 or later) |
| Linux (experimental) | x64 or arm64; Ubuntu, Debian or Fedora |
| Internet | To download models |
| Disk and memory | Models take gigabytes of both. Edge shows what fits before you download |

Intel Macs and Windows are not supported.

## Install on a Mac

1. Download `Edge-<version>-arm64.dmg` from the [latest release](https://github.com/SannidhiSriram-06/edge/releases/latest).
2. Open it and drag **Edge** into **Applications**.
3. Edge is not notarized by Apple, so macOS blocks a downloaded copy. Run this once in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/Edge.app
```

4. Open Edge from Applications.

The command removes the "downloaded from the internet" mark from Edge only. You may instead see an **Open Anyway** button under System Settings → Privacy & Security, but it does not always appear. If you would rather not trust a downloaded binary, [build it yourself](#build-from-source).

## Install on Linux (experimental)

```sh
curl -fsSL https://raw.githubusercontent.com/SannidhiSriram-06/edge/main/linux/install.sh | sh
```

The packages are built and started on test machines without a GPU. **No model has been run on Linux and no real GPU has been tried**, and there is no web search. The installer refuses to install beside Magnitude's own package.

## First run

1. Edge starts its local service and suggests models that suit your computer.
2. Pick one to download, or choose **Skip for now** and browse **Models → Explore**.
3. After a download, and on a model's first load, Edge tunes itself to your machine. This can take a few minutes and uses extra memory. Later loads are faster.
4. Open **Chat**.

## What you can do

- **Chat** with speed shown under every reply, thinking levels, two models side by side, a chat over a folder, and a sandboxed panel for code.
- **See memory before you load.** The Models page shows what is serving, what it takes and what else is using your memory.
- **Use your own GGUF files.** Edge finds models in Hugging Face, LM Studio, llama.cpp and Ollama folders.
- **Connect other apps** to the local OpenAI-compatible API at `http://127.0.0.1:10100/inference/v1`.
- **Search the web or fact check** (Mac only), if you add a Tavily or Exa key. Those requests leave your computer; chats otherwise stay on it.

Press **⌘K** for the command palette.

## Updating

Edge does not update itself. On a Mac:

```sh
curl -fsSL https://raw.githubusercontent.com/SannidhiSriram-06/edge/main/mac/update.sh | sh
```

On Linux, run the [install command](#install-on-linux-experimental) again. Both check the download against the release's checksum and keep your models and chats.

## Your data

| Place | What is there |
|---|---|
| `~/.magnitude` | Models, chats, settings and logs |
| `~/Library/Application Support/Edge Swift` | Your Tavily key, if you added one (Mac) |

Edge creates both itself. Deleting the app leaves them; delete the folders to remove your data. `~/.magnitude` is Magnitude's folder too, so Edge sees models Magnitude downloaded.

## Troubleshooting

| Problem | What to do |
|---|---|
| macOS says Edge is damaged or can't be opened | Run the `xattr` command under [Install on a Mac](#install-on-a-mac) |
| "The Edge service did not start" | Quit Magnitude and anything else using port 10100, reopen Edge, then check `~/.magnitude/logs/service.log` |
| A warning that Magnitude is running | Quit both apps and open only Edge |
| A download failed | The Models page says why. Fix that and press **Retry** |

Still stuck? [Open an issue](https://github.com/SannidhiSriram-06/edge/issues) and attach `~/.magnitude/logs/service.log` (check it for anything private first).

## What changed from Magnitude

Edge is based on Magnitude 0.3.19, with upstream changes merged through 0.3.39 and a few later commits.

- A native SwiftUI Mac app, with its own design, instead of an Electron one.
- A Models page built around memory, and Hugging Face search with size, speed and fit.
- A command palette, side-by-side model comparison and optional web search.
- Linux packages under Edge's name.

The engine that spreads models across GPU, memory and disk is Magnitude's; its [README](https://github.com/magnitudedev/magnitude#readme) and [docs](https://docs.magnitude.dev) cover how it works and what it supports. Every change is in this repository's history.

## Build from source

On a Mac with Apple silicon, you need [Bun](https://bun.sh), the Rust toolchain from `rust-toolchain.toml`, and an installed Edge app for the build to take its service from. See [mac/README.md](mac/README.md).

```sh
bun install
bun packages/version/scripts/generate-version.ts --dev
bun run icn:build:release        # the engine
cd mac && ./build.sh && ./package.sh
```

`inference/` is the Rust engine and its Metal, CUDA, Vulkan and CPU kernels, `packages/` the service and shared code, `mac/` the Mac app, `desktop/` and `web/` the Linux app and browser interface, and `site/` the website.

## License

[Apache License 2.0](LICENSE), the same as Magnitude. Keep the [LICENSE](LICENSE) and [NOTICE](NOTICE) files and say what you changed. The software comes "as is", with no warranty. Edge's changes are copyright SannidhiSriram-06; Magnitude's original code is copyright Magnitude AI Inc. "Magnitude" and its marks belong to their owners.
