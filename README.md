# Edge

A Mac app (Apple silicon) for running open AI models on your own machine.

Edge is a fork of [Magnitude](https://github.com/magnitudedev/magnitude) and is built on its engine and app. Licensed under [Apache 2.0](LICENSE).

It differs from Magnitude in that the engine ships inside the app, it does not check for updates, and it keeps its data in `~/.edge`.

## Build

```sh
bun install
bun run build:edge
open release/Edge.app
```
