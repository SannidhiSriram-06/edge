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

## Agent chat

The service owns the agent and its history; the app sends commands and draws what it is told.
Full access or Read only and a working folder per chat, saved conversations, Stop and queued
messages. Measured on an M3 Pro: 63 MB idle, 52-60 MB while a reply streams (peak 231 MB at start).

```sh
swift test --package-path mac
```

`mac/record-fixtures.py` records real agent runs as the tests' data, and removes the chats it makes.

## Not yet ported from the Electron app

- Attachments, `@` mentions, skills and the file side panel. Unread dots.
- Hugging Face search, sign-in and adding models by link. Search covers the catalog.
- Most per-model settings, memory limits, GPU choice, network access, onboarding, tray icon.
