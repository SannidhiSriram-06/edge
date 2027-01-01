# Agent chat in the native Mac app

Date: 2027-01-01. Branch: `feat/native-agent-chat`, on top of `feat/native-mac`.

## Intent

The Swift app in `mac/` replaces Electron to save memory and disk and to carry the new design.
Its chat is a plain conversation with the model, so it can't replace the old app yet. This brings
the agent over: tools, permissions and saved history.

## Goals

- The agent uses its tools, and each call and its result show in the conversation.
- Full access or Read only, per chat.
- A working folder per chat.
- Saved conversations: list, reopen, rename, delete. Ones made in the Electron app appear too.
- Stop, and sending a follow-up while a turn runs.
- Readable replies, including code blocks.

## Non-goals

Attachments, `@` mentions, skills, the file side panel, unread dots, rich diffs with syntax
colouring. Messages that already carry attachments show their names only.

## Anti-goals

- A second agent, history store or settings store in Swift.
- Asking before each tool call. The service has no such step; it would be a separate change.
- Noticeably more memory than the current native app (61 MB settled).

## Approaches considered

1. **Native SwiftUI client of the service (chosen).** Small, matches the design, no service
   change. Each feature has to be built.
2. Web chat inside a web view. Near-full features at once, but adds a browser process and needs
   the web interface shipped again and restyled.
3. Native plus approval prompts. Changes the service and agent; not asked for.

## How it works

The service at `127.0.0.1:10200` already owns the agent and its history. The app sends commands
and draws the view it is given. Contracts: `packages/acn-protocol/src/boundary/session.ts` and
`schemas/{session,transcript}.ts`.

| Need | Call |
|------|------|
| Saved conversations | `ListSessions`, reread when `StreamChanges` names it |
| Open one | `WatchSession` (stream: `state`, then `patch` batches, or `removed`) |
| Send | `SendMessage` (the app makes the session and message ids) |
| While running | `StopTurn`, `SendNow`, `WithdrawMessage` |
| Chat settings | `SetSessionConfig` |
| List actions | `RenameSession`, `RemoveSession` |
| Long tool output | `ReadToolOutput` |
| New chat folder | `NSOpenPanel`, plus folders of recent chats |

### Parts

- **Streaming** (`Service.swift`): a call that yields every value, skips keepalives, and
  resubscribes after 15 s of silence or a dropped connection. A new subscription starts with
  `state`, so nothing is replayed by hand.
- **Patches**: `add`, `replace`, `remove`, `move` applied to the JSON tree of the view, then
  decoded into Swift types. Tagged unions are enums.
- **Transcript**: the grouping of `timeline()` in `client-common/src/session/presentation.ts`:
  user message, reply text, one collapsible activity row for consecutive thoughts and tool calls,
  notices, dividers, turn footer. Tool rows follow `toolLine()` for labels.
- **Markdown**: a small block splitter (headings, lists, quotes, fenced code with a Copy button);
  inline styles by `AttributedString`. Tables show as monospaced text. No new dependency.

### Screens

    | Edge            |  ~/Projects/app            Full access v    |
    | + New chat      |                                             |
    | 01 Chat         |                       Fix the failing test  |
    | 02 Models       |  > Worked for 14s  (3 tool calls)           |
    | 03 Connections  |  I changed one line in `sum.ts` ...         |
    |                 |  Worked for 21s . 38 tok/s . Copy           |
    | RECENT          |                                             |
    |  app            |  [queued: also update the readme  send edit]|
    |   Fix the test *|  [ Ask Edge to do something...          ]   |
    |  Home           |  [ model v   thinking      12k/32k    ^ ]   |
    | Dark   Settings |                                             |

The list scrolls, shows 30 with "Show more", marks running chats, and has Rename and Delete in a
context menu. Delete asks first. A new chat keeps today's welcome screen, where the folder name
in the question opens the folder menu.

### One owner for settings

The app's own `thinking`, `temperature` and `maxTokens` preferences are removed. Thinking and max
output tokens are the model's defaults (`ListModelDefaults`, `SaveModelDefaults`); temperature is
its sampling (`GetModelSampling`, `SetModelSampling`). The Settings rows therefore apply to the
selected model and name it. Custom instructions and the tool-call limit are already the
service's. The plain `/inference/v1/chat/completions` path is removed.

## Failures

- Command errors show the service's message. A failed send puts the text back in the composer.
- A model without tool support is refused by the service; the app shows why.
- The app checks the service's `rpcVersion` on connecting and says so if it differs. After that,
  a value or patch that doesn't decode is a bug and stops the app.
- Until the default permission has been read, a new chat is Read only.

## Checks

- Tests for patch application and view decoding, using events recorded from the real service.
  `Testing.framework` is in the Command Line Tools; confirm `swift test` runs first.
- By hand, in a scratch folder: a read, a write, a command, Read only refusing a write, Stop,
  a queued message, quit and reopen, rename and delete of a test chat only.
- Memory measured idle and during a turn, against 61 MB.

## Left to the builder

File layout inside `mac/Sources`, spacing and animation within the design's existing styles.
