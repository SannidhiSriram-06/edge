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
  <img alt="Edge's Models page with a model serving: its memory split into weights, context and overhead, and the list of downloaded models" src="docs/edge/models.png" width="900">
</p>

Edge is a **fork of [Magnitude](https://github.com/magnitudedev/magnitude)**, the open source inference engine that spreads models across your GPU, RAM and SSD so they run on everyday Macs and PCs. Everything that makes Magnitude fast is still here. Edge changes what you look at and adds a few things on top.

> Edge is an independent, personal fork, built largely with Claude Code and still a work in progress. It is not made by, endorsed by, or supported by the Magnitude team. Magnitude and its marks belong to their owners. For the upstream project, docs and community, go to [magnitude.dev](https://magnitude.dev).

## What Edge adds

- **A new look, in light and dark.** Ink and paper with one orange signal, square corners and hairline borders, readouts in a mono face. Follows your system, or pick one in Settings.
- **A command palette.** ⌘K goes anywhere, loads a model or stops it. ⌘1, ⌘2 and ⌘3 jump between pages.
- **A status strip and a serving card.** A line at the bottom of every page says what is serving, loading or idle and how much memory is in use. The model in memory leads the Models page with its memory broken into weights, context and overhead.
- **A side panel for code.** Code blocks in a finished reply get an **Open** button. HTML runs in a sandboxed preview with no network access, SVG and markdown render, and every block can be read as highlighted code, copied or saved as a file. The chat column stays centred when the panel is closed.
- **A real thinking-level picker.** Models that only have thinking *off* or *on* now get **Off / Light / Medium / High / Max**. Light, Medium and High cap the model's reasoning at 1,024, 4,096 and 16,384 tokens, so a small model can't think forever. Max leaves it uncapped.
- **An example request that follows the loaded model.** Connections shows a ready-to-copy `curl` for the local OpenAI-compatible endpoint, with the exact id of the model that is in memory right now, and says whether it is loaded, loading or not loaded.
- **Reveal in Finder.** One button on every downloaded model (and in its menu) that opens the model's folder.
- **A Metal compiler fix.** Newer macOS Metal compilers reject some of Magnitude's kernels (`decltype` of an address-space-qualified local), which made models fail on load. Edge includes the fix.
- **Standalone app.** Edge carries its own service and inference engine, so it launches like any other app with nothing else to start.
- **No surprise updates.** Edge does not use Magnitude's in-app updater, which trusts Magnitude's servers and would replace Edge. New versions come from this repository's releases.
- **Its own identity.** A new name, icon and app identifier, so macOS treats Edge and Magnitude as separate apps.

## Screenshots

<p align="center">
  <img alt="A chat reply with its speed shown underneath: prefill and decode tokens per second and time to first token" src="docs/edge/chat.png" width="900">
</p>
<p align="center"><sub>Every reply shows its speed: prefill, decode and time to first token.</sub></p>

<p align="center">
  <img alt="The side panel previewing an SVG that the model wrote, beside the chat" src="docs/edge/panel.png" width="900">
</p>
<p align="center"><sub>The side panel previews what a model writes (here an SVG) and shows the code, with copy and save.</sub></p>

<p align="center">
  <img alt="The command palette over the Models page" src="docs/edge/palette.png" width="900">
</p>
<p align="center"><sub>⌘K: go anywhere, load a model, stop it.</sub></p>

<p align="center">
  <img alt="The Models page in the light theme" src="docs/edge/light.png" width="900">
</p>
<p align="center"><sub>The light theme.</sub></p>

## Download

Get the latest installer from the [Releases page](https://github.com/SannidhiSriram-06/edge/releases/latest), or see the [website](https://edge-local.vercel.app).

| Platform | File | Requirements |
|---|---|---|
| macOS | `Edge-<version>-arm64.dmg` | Apple silicon (M1 or later) |

Windows, Linux and Intel Macs are not built for Edge yet (a Windows build is on hold until it can be tested on a real Windows machine). The upstream [Magnitude](https://github.com/magnitudedev/magnitude) installers cover those.

### macOS

1. Open the `.dmg` and drag **Edge** into **Applications**.
2. Open Edge from Applications.

**If macOS says the app "can't be opened":** Edge is signed ad hoc, not with a paid Apple Developer ID, and it is not notarized, so Gatekeeper warns the first time. Right-click (or Control-click) **Edge** in Applications, choose **Open**, then **Open** again. Or remove the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/Edge.app
```

If you would rather not trust a binary from the internet, [build it yourself](#build-from-source).

**The first time a model loads,** Edge measures your machine and tunes its kernels. That takes a few minutes and uses extra memory while it runs. Later loads skip it.

### Your data

Edge keeps models, chats and settings in `~/.magnitude`, the same folder Magnitude uses. That means Edge picks up models you already downloaded, and it also means you should not run Edge and Magnitude at the same time.

### What Edge cannot do

Edge runs text models. It does not generate images, and the chat does not accept image or document attachments.

## Build from source

The steps below are for macOS on Apple silicon. You need [Bun](https://bun.sh) (the version in `package.json`), and the Rust toolchain from `rust-toolchain.toml`.

```sh
bun install

# 1. Build the inference engine (see inference/AGENTS.md for options)
bun run icn:build:release

# 2. Give the build a development identity, so the app runs the engine you just built
bun packages/version/scripts/generate-version.ts --dev

# 3. Build the desktop UI
cd desktop && bun run build && cd ..

# 4. Package, brand and ad hoc sign Edge.app
bun scripts/build-local-app.ts
```

`scripts/build-local-app.ts` writes the app to `dist-app/` (set `MAGNITUDE_APP_OUT` to change that), bundles the engine into the app, applies the Edge name and icon from `assets/brand/edge/`, and signs it ad hoc. It refuses to package without the development identity from step 2: under a release identity the service would download and run the published engine instead of yours. Point `MAGNITUDE_ENGINE` at a different engine installation to bundle that one instead.

To limit how much memory the first-run tuning search can use, set `MAGNITUDE_TUNING_COMPILE_THREADS` to a positive number: it caps how many kernel compiles run at once, which lowers the peak and makes that first search take longer. Unset, the search uses as many as the free memory allows.

## What's under the hood

Edge keeps Magnitude's architecture:

- `inference/` is the Rust engine, the Seismic kernel language and compiler, and native kernels for Metal, CUDA, Vulkan and CPU.
- `packages/` holds the service, the client libraries and shared code.
- `web/` is the React 19 and Tailwind 4 interface, which is where most of Edge's changes live.
- `desktop/` is the Electron shell.

The redesign follows the repo's own rules: one CSS entry (`web/src/styles/tailwind.css`), colors defined once in `packages/client-common/src/utils/palette.ts`, and no hex colors in components.

Why Magnitude is fast, which models and hardware it supports, and how it streams models larger than your memory are all covered in the [Magnitude README](https://github.com/magnitudedev/magnitude#readme) and [docs](https://docs.magnitude.dev).

## What changed from Magnitude

The Edge changes are kept small. Most are in `web/`: the redesign, the command palette and status strip, the side panel (`web/src/components/chat/canvas.tsx` and `artifacts.ts`) and the example request (`web/src/components/other-apps.tsx`). Outside `web/`:

- thinking budgets: `packages/utils/src/reasoning-budget.ts` and `packages/acn/src/chat/`
- which model counts as loaded: `activeLocalModel` in `packages/client-common/src/application/session.ts`
- Reveal in Finder: the desktop RPC chain
- the Metal fix: `inference/engine/kernels/kernels/metal/lib/projection/`
- the opt-in tuning cap: `inference/engine/executor/src/native/tuning/mod.rs`
- the local packaging guard: `scripts/build-local-app.ts`

Edge is based on Magnitude 0.3.19.

## License

[Apache License 2.0](LICENSE), the same as Magnitude. You can use Edge, fork it, change it and ship it, including in commercial work, as long as you keep the [LICENSE](LICENSE) and [NOTICE](NOTICE) files and say what you changed. The software is provided "as is", with no warranty and no liability for the author. Edge's changes are copyright SannidhiSriram-06; Magnitude's original code is copyright Magnitude AI Inc. Edge is a modified version of Magnitude, and the changes are visible in this repository's history.
