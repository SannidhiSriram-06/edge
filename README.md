<p align="center">
  <img alt="Edge" src="docs/edge/logo.svg" width="140">
</p>

<h1 align="center">Edge</h1>

<p align="center"><strong>Run powerful open models on the hardware you already own, in an app that looks like it means it.</strong></p>

<p align="center">
  <a href="https://github.com/SannidhiSriram-06/edge/releases/latest"><img src="https://img.shields.io/badge/-Download%20for%20macOS-2B6BFF?style=flat-square&logo=apple&logoColor=white" alt="Download Edge for macOS"></a>
  <img src="https://img.shields.io/badge/Apple%20silicon-arm64-05070B?style=flat-square" alt="Apple silicon">
  <img src="https://img.shields.io/badge/license-Apache%202.0-gray?style=flat-square" alt="Apache 2.0">
</p>

<p align="center">
  <img alt="Edge: idle chat screen" src="docs/edge/idle.jpg" width="900">
</p>

Edge is a **fork of [Magnitude](https://github.com/magnitudedev/magnitude)**, the open source inference engine that spreads models across your GPU, RAM and SSD so they run on everyday Macs and PCs. Everything that makes Magnitude fast is still here. Edge changes what you look at and adds a few things on top.

> Edge is an independent, personal fork. It is not made by, endorsed by, or supported by the Magnitude team. Magnitude and its marks belong to their owners. For the upstream project, docs and community, go to [magnitude.dev](https://magnitude.dev).

## What Edge adds

- **A full reskin.** An editorial, ink-on-paper interface: huge page titles, numbered navigation (`01/ MODELS`), mono-caps labels, square corners, hairline rules and a navy accent. Dark and light themes.
- **A real thinking-level picker.** Models that only have thinking *off* or *on* now get **Off / Light / Medium / High / Max**. Light, Medium and High cap the model's reasoning at 1,024, 4,096 and 16,384 tokens, so a small model can't think forever. Max leaves it uncapped.
- **Reveal in Finder.** One button on every downloaded model (and in its menu) that opens the model's folder.
- **A Metal compiler fix.** Newer macOS Metal compilers reject some of Magnitude's kernels (`decltype` of an address-space-qualified local), which made models fail on load. Edge includes the fix.
- **Standalone app bundle.** The Edge app carries its own service and inference engine, so it launches like any other Mac app with nothing else to start.
- **New brand.** New name, icon and illustrated empty states.

## Screenshots

<p align="center">
  <img alt="Models page" src="docs/edge/models.jpg" width="900">
</p>
<p align="center">
  <img alt="Chat with Light thinking" src="docs/edge/chat.jpg" width="900">
</p>

## Download

Get the latest `.dmg` from the [Releases page](https://github.com/SannidhiSriram-06/edge/releases/latest).

**Requirements:** a Mac with Apple silicon (M1 or later). Intel Macs, Windows and Linux are not built for Edge yet. The upstream [Magnitude](https://github.com/magnitudedev/magnitude) installers cover those.

1. Open the `.dmg` and drag **Edge** into **Applications**.
2. Open Edge from Applications.

### macOS says the app "can't be opened"

Edge is signed ad hoc, not with a paid Apple Developer ID, and it is not notarized. macOS Gatekeeper will warn the first time. Pick one:

- Right-click (or Control-click) **Edge** in Applications, choose **Open**, then **Open** again.
- Or remove the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/Edge.app
```

If you would rather not trust a binary from the internet, [build it yourself](#build-from-source).

### Your data

Edge keeps models, chats and settings in `~/.magnitude`, the same folder Magnitude uses. That means Edge picks up models you already downloaded, and it also means you should not run Edge and Magnitude at the same time.

## Build from source

You need macOS on Apple silicon, [Bun](https://bun.sh) (the version in `package.json`), and the Rust toolchain from `rust-toolchain.toml`.

```sh
bun install

# 1. Build the inference engine (see inference/AGENTS.md for options)
bun run icn:build:release

# 2. Build the desktop UI
cd desktop && bun run build && cd ..

# 3. Package, brand and ad hoc sign Edge.app
bun scripts/build-local-app.ts
```

`scripts/build-local-app.ts` writes the app to `dist-app/` (set `MAGNITUDE_APP_OUT` to change that), bundles the engine into the app, applies the Edge name and icon from `assets/brand/edge/`, and signs it ad hoc. Point `MAGNITUDE_ENGINE` at a different engine installation to bundle that one instead.

## What's under the hood

Edge keeps Magnitude's architecture:

- `inference/` is the Rust engine, the Seismic kernel language and compiler, and native kernels for Metal, CUDA, Vulkan and CPU.
- `packages/` holds the service, the client libraries and shared code.
- `web/` is the React 19 and Tailwind 4 interface, which is where most of Edge's changes live.
- `desktop/` is the Electron shell.

The reskin follows the repo's own rules: one CSS entry (`web/src/styles/tailwind.css`), colors defined once in `packages/client-common/src/utils/palette.ts`, and no hex colors in components.

Why Magnitude is fast, which models and hardware it supports, and how it streams models larger than your memory are all covered in the [Magnitude README](https://github.com/magnitudedev/magnitude#readme) and [docs](https://docs.magnitude.dev).

## What changed from Magnitude

The Edge changes are kept small. Most are in `web/`, plus a handful of files for the thinking budgets (`packages/utils/src/reasoning-budget.ts`, `packages/acn/src/chat/`), Reveal in Finder (the desktop RPC chain) and the Metal fix (`inference/engine/kernels/kernels/metal/lib/projection/`). Edge is based on Magnitude 0.3.19.

## License

Apache License 2.0, the same as Magnitude. See [LICENSE](LICENSE). Edge is a modified version of Magnitude; the changes are visible in this repository's history.
