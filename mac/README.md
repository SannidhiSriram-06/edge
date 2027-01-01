# Edge for Mac, in Swift

The interface in SwiftUI, on the same service and engine as the Electron app.

```sh
bun run build:edge        # the service and engine, in release/Edge.app
mac/build.sh              # release/Edge Native.app
```

## Why Swift

One screen of the design, built three ways on an M3 Pro, idle for 30 seconds:

|                | Memory | Program size |
|----------------|--------|--------------|
| SwiftUI        | 54 MB  | 126 KB       |
| Blood `pkg/ui` | 64 MB  | 1.5 MB       |
| Rune           | 101 MB | 29 MB        |

## Not yet ported from the Electron app

- Agent chat: tools, files, permissions per chat, saved history. Chat here is a plain
  conversation with the model, kept until the app quits.
- Attachments and document previews.
- Hugging Face search, sign-in and adding models by link. Search covers the catalog.
- Per-model settings, memory limits, GPU choice, network access, skills, onboarding, tray icon.
