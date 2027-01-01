# Native Agent Chat Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Swift app runs the service's agent: tools, permissions, working folders and saved conversations.

**Architecture:** The service owns the agent and history. The app sends commands, keeps a JSON copy of the watched session's view, applies the service's patches to it, decodes it into Swift types and draws it. Pure logic lives in a new `EdgeKit` library target so it can be tested.

**Tech Stack:** Swift 6.4 toolchain in Swift 5 language mode, SwiftUI, Swift Testing, macOS 14. No new dependencies.

**Spec:** `docs/superpowers/specs/2027-01-01-native-agent-chat-design.md`

## Global Constraints

- No change to `inference/`, `packages/` or `web/`. All app code is under `mac/`.
- No new dependencies. Command Line Tools only: no `@State`, `@Observable` or other SwiftUI macros; screen state lives in `ObservableObject`s.
- Expected `rpcVersion` is `35` (`packages/acn-protocol/src/rpc-version.ts`).
- Until `GetDefaultChatMode` has answered, a new chat is `read_only`.
- The app stores no conversation or model setting of its own. `appearance` and the last chosen model and folder are the only `UserDefaults` keys.
- Memory is compared with 61 MB settled.
- User-facing strings are copied from `web/src/components/chat/` and `packages/client-common/src/session/presentation.ts`, with "Edge" for the product name.
- Commits go on `feat/native-agent-chat`. Nothing is merged or pushed.

## Wire facts

- One call: `POST /rpc`, ndjson, header `x-magnitude-acn-id`; request `{"_tag":"Request","id":"1","tag":T,"payload":P,"headers":[]}`.
- Streams answer `{"_tag":"Chunk","values":[…]}`. `WatchSession` and `StreamChanges` values are `{"_tag":"payload","payload":V}`, `{"_tag":"keepalive"}` (every 5 s) or `{"_tag":"terminated"}`.
- Inside a payload, unions are tagged by `type` (`{"type":"state","view":…}`, `{"type":"patch","ops":[…]}`, `{"type":"removed"}`). Absent keys mean no value. Times are epoch milliseconds.
- Patch ops are `{"op":"add|replace|remove","path":[String|Int],"value":…}` and `{"op":"move","from":[…],"path":[…]}`. `replace` on a missing key adds it. A union changing case arrives as a replace of the whole object.
- Model ids from `ListServableModels` (`{"data":[…]}`) and `GetModelCatalog` are the same strings.
- Session and message ids: 12 lowercase letters and digits, starting with a letter, made by the app.

The fixtures recorded in Task 2 are the authority if any of these disagree.

## Review Focus

1. A long conversation (hundreds of entries): applying and decoding a patch stays under 50 ms. (Task 2)
2. Switching chats while one is still streaming: the old watch never writes into the new view. (Task 6)
3. Tool output with ANSI codes, `\r` progress lines or megabytes of text: readable, and the window stays responsive. (Task 7)
4. A reply whose code fence is not closed yet, as it is while streaming: shows as code, no flicker or lost text. (Task 5)
5. The service restarting mid-turn: the chat resubscribes and shows the saved state. (Task 3)

## File structure

    mac/Sources/EdgeKit/    JSON.swift  Patch.swift  SessionView.swift  Timeline.swift
                            Markdown.swift  Requests.swift  Stream.swift
    mac/Sources/EdgeMac/    existing files, plus ChatStore.swift  Transcript.swift
                            Composer.swift  Recents.swift
    mac/Tests/EdgeKitTests/ one test file per EdgeKit file, plus Fixtures/
    mac/record-fixtures.py

Every test step runs `swift test --package-path mac`; every build step runs `swift build --package-path mac`. Linker warnings about missing Command Line Tools search paths are harmless.

---

### Task 1: JSON tree and patches

**Files:** Modify `mac/Package.swift` (add library `EdgeKit`, test target `EdgeKitTests` with `resources: [.copy("Fixtures")]`; `EdgeMac` depends on `EdgeKit`). Create `Sources/EdgeKit/{JSON,Patch}.swift`, `Tests/EdgeKitTests/PatchTests.swift`.

**Interfaces — Produces:**
- `public enum JSON: Codable, Equatable, Sendable { case null, bool(Bool), number(Double), string(String), array([JSON]), object([String: JSON]) }` with `subscript(String) -> JSON?`
- `public struct PatchOp: Decodable, Equatable { op: String; path: [PathKey]; value: JSON?; from: [PathKey]? }`, `public enum PathKey: Decodable, Equatable { case key(String), index(Int) }`
- `public struct PatchError: Error`; `public func apply(_ ops: [PatchOp], to tree: inout JSON) throws`

- [ ] **Step 1: Write the failing tests.** `apply` then `#expect` equality for: replace a nested string; `replace` on a missing key adds it; `add` at index 1 of `["a","c"]` gives `["a","b","c"]`; `add` at index == count appends; `remove` of an object key and of an array element; `move` between two keys; path `["entries",3]` on a 1-element array throws `PatchError`; a path through a string throws; the empty path with `replace` replaces the root.
- [ ] **Step 2: Run tests.** Expected: fail to compile, `JSON` undefined.
- [ ] **Step 3: Implement** `JSON` and `apply`. Mutate in place by recursion; never copy the whole tree per op.
- [ ] **Step 4: Run tests.** Expected: pass.
- [ ] **Step 5: Commit** `feat(mac): apply session patches`.

### Task 2: Session view types, from real events

**Files:** Create `mac/record-fixtures.py`, `Sources/EdgeKit/SessionView.swift`, `Tests/EdgeKitTests/{SessionViewTests.swift,Fixtures/}`.

**Interfaces — Consumes:** Task 1. **Produces:** `public struct SessionView: Decodable` mirroring `schemas/transcript.ts`: `config {model?, reasoningEffort?, mode: Mode, cwd?}`, `session {id, title, cwd, running, time{created,updated}, messageCount}`, `activeTurnId?`, `model?`, `context {used, limit?}`, `transcript {entries: [Entry], pending: [Pending]}`, `live {stepId?, phase?, text, reasoning, reasoningStarted?, toolInput?, toolOutput?, retryAt?, compacting, usage?, timings?}`.
`public enum Mode: String, Codable { case full, readOnly = "read_only" }`
`public enum Entry { case user(UserEntry), step(StepEntry), compaction(CompactionEntry), modelSwitched(ModelSwitched), notice(Notice) }`
`public enum Part { case text(String), file(name: String), fileMention(path: String), directoryMention(path: String), skill(name: String) }`
`ToolCall {id, name, input, started?, end?{time, outcome}}`, `enum Outcome { case completed(content,details?), failed(message,content?,details?), interrupted(content?,details?) }`, `enum ToolDetails { case fileRead, fileChange, search, command }` with the fields of `tool-display.ts`.
`public enum WatchEvent: Decodable { case state(JSON), patch([PatchOp]), removed }`
`public struct SessionMirror { public mutating func receive(_ event: WatchEvent) throws -> SessionView? }` (nil after `removed`; a patch before a state throws).

- [ ] **Step 1: Write `record-fixtures.py`** (standard library only). In a new temporary folder holding `sum.ts`, it sends `SendMessage` with the installed LFM3 model asking to read the file, change one line and run `ls`; saves every `WatchSession` payload, one per line, to `Fixtures/turn.ndjson`; a second session in `read_only` asking for a write goes to `Fixtures/readonly.ndjson`; one `StopTurn` mid-reply goes to `Fixtures/stopped.ndjson`. It ends by calling `RemoveSession` for exactly the ids it created and nothing else.
- [ ] **Step 2: Run** `python3 mac/record-fixtures.py`. Expected: three non-empty files; `ListSessions` shows the same sessions as before. The script writes the home folder as `/Users/me`; `grep -c "$HOME" mac/Tests/EdgeKitTests/Fixtures/*` prints `0` for each.
- [ ] **Step 3: Write the failing tests:** replaying each fixture through `SessionMirror` never throws; `turn` ends with `running == false`, a user entry, and tool calls named `read` and (`edit` or `write`) and `shell` that have an `end`; `readonly` ends with no completed `write`/`edit` call; `stopped` has a notice of kind `stopped`; `removed` returns nil; a view built with 500 step entries applies one patch and decodes in under 50 ms (`ContinuousClock`). If the model does not produce a wanted call, reword the prompt in the script and record again.
- [ ] **Step 4: Run tests.** Expected: fail to compile.
- [ ] **Step 5: Implement** the types and mirror (`SessionMirror` holds the `JSON` tree; decode through `JSONEncoder` → `JSONDecoder`). If the 50 ms test fails, cache decoded entries by index and decode only those a patch touched.
- [ ] **Step 6: Run tests** (pass). **Commit** `feat(mac): session view types`.

### Task 3: Streaming calls

**Files:** Create `Sources/EdgeKit/Stream.swift`, `Tests/EdgeKitTests/StreamTests.swift`; modify `Sources/EdgeMac/Service.swift`.

**Interfaces — Produces:**
- `public enum Frame: Equatable { case value(JSON), keepalive, terminated, success(JSON), failure(String) }`, `public func frames(_ line: String) throws -> [Frame]`
- On `Service`: `nonisolated func stream(_ tag: String, _ payload: [String: Any]) -> AsyncThrowingStream<JSON, Error>`: yields payload values; on 15 s of silence, dropped connection, `terminated` or 409 it reconnects and calls again; it finishes only on cancel or a service `failure`.
- `connect()` throws `ServiceError("This Edge service speaks a different version (rpc N, expected 35). Quit other copies of Edge and reopen.")` when `/health` reports another `rpcVersion`.

- [ ] **Step 1: Write the failing tests** for `frames`: a chunk of keepalive + two payloads; `terminated`; `Exit` success; `Exit` failure yields the error's `message`; a non-JSON line throws.
- [ ] **Step 2: Run** (fail). **Step 3: Implement** `frames` and `stream`; `call` uses `frames` too. **Step 4: Run** (pass).
- [ ] **Step 5: Verify by hand:** a temporary `--stream-check` print of `StreamChanges` while `kill`ing a service *this app started* shows values again after restart. Remove the flag.
- [ ] **Step 6: Commit** `feat(mac): streaming service calls`.

### Task 4: Timeline and tool labels

**Files:** Create `Sources/EdgeKit/Timeline.swift`, `Tests/EdgeKitTests/TimelineTests.swift`.

**Interfaces — Consumes:** Task 2. **Produces:** ports of `presentation.ts`, same rules and strings: `timeline(_ entries: [Entry], live: Live, running: Bool) -> [Item]` (`Identifiable`; cases `user, text, activity, turnEnd, notice, compaction, modelSwitched, failure`), `toolLine(_ call: ToolCall) -> ToolLine {label, target?, path?, detail?, tone}`, `activitySummary`, `blockSummary`, `duration(_ ms:)`, `editDiff(_:_:)`, `printedOutput(_:)`, `turnMetrics(_ steps:)`, `noticeText(_:)`, `failureHeadline(_:)`.

- [ ] **Step 1: Write the failing tests:** `duration` gives `45s`, `1m 15s`, `2h 5m`; `toolLine` for a done `read` is `Read sum.ts`, a running `shell` is `Running ls`, a never-started interrupted call is `Not run`, exit code 2 has detail `exit code 2`; two thoughts and two calls across two steps form one activity item; a failed step followed by a retry shows no failure item; a user message between a turn's steps does not add a turn end; replaying `turn.ndjson` gives item kinds starting `user`, ending `turnEnd`.
- [ ] **Step 2: Run** (fail). **Step 3: Implement** by porting function for function. **Step 4: Run** (pass). **Step 5: Commit** `feat(mac): transcript timeline`.

### Task 5: Markdown blocks

**Files:** Create `Sources/EdgeKit/Markdown.swift`, `Tests/EdgeKitTests/MarkdownTests.swift`.

**Interfaces — Produces:** `public enum Block: Equatable { case paragraph(String), heading(Int, String), item(depth: Int, marker: String, text: String), quote(String), code(language: String, text: String), table(String), rule }`, `public func blocks(_ markdown: String) -> [Block]`.

- [ ] **Step 1: Write the failing tests:** each case once; an unclosed ```` ``` ```` fence yields `code` with everything after it; `#` inside a fence stays code; `<think>` and `</think>` are removed; empty input yields `[]`.
- [ ] **Step 2: Run** (fail). **Step 3: Implement** a line scanner. **Step 4: Run** (pass). **Step 5: Commit** `feat(mac): markdown blocks`.

### Task 6: Requests and the chat store

**Files:** Create `Sources/EdgeKit/Requests.swift`, `Tests/EdgeKitTests/RequestsTests.swift`, `Sources/EdgeMac/ChatStore.swift`.

**Interfaces — Consumes:** Tasks 2–3. **Produces:**
- `public func newID() -> String`
- `public func sendPayload(session: String, message: String, text: String, mode: Mode, cwd: String, model: String, reasoningEffort: String?, maxOutputTokens: Int?) -> [String: Any]` (`uploads`, `savedBlobs`, `mentions` empty; `settings: {stop: []}` plus `maxOutputTokens` when set; absent keys for nil)
- `public func effort(offered: [String], mandatory: Bool, selected: String?, fallback: String?) -> String?` (the rule of `reasoningEffortFor`)
- `@MainActor final class ChatStore: ObservableObject` with `@Published sessionID: String?`, `view: SessionView?`, `draft`, `mode: Mode`, `folder: String`, `sending: Bool`, `error: String?`; `open(_ id: String)`, `new()`, `send()`, `stop()`, `sendNow(_ id:)`, `edit(_ id:)`, `setMode(_:)`, `setModel(_:)`, `setEffort(_:)`.

- [ ] **Step 1: Write the failing tests:** `newID` is 12 characters, starts with a letter, 1000 calls are distinct; `sendPayload` has no `reasoningEffort` key when nil and `settings.stop == []`; `effort` returns nil with no levels, the selection when offered, else the fallback, else the first; `mandatory` drops `none` and `off`.
- [ ] **Step 2: Run** (fail). **Step 3: Implement** both files. `open`/`new` cancel the previous watch task and every received event checks it still belongs to `sessionID`. A failed `send` restores the draft and shows the service's message. A patch or view that does not decode ends in `preconditionFailure` with the error: it is a bug, not a state to hide. `stop` and `edit` put withdrawn text back in the draft, before what is typed, joined by a blank line. A new chat's `mode` is `GetDefaultChatMode`, `read_only` until known; `folder` is the last used if it still exists, else Home.
- [ ] **Step 4: Run** (pass). **Step 5: Commit** `feat(mac): chat store`.

### Task 7: Transcript and composer

**Files:** Create `Sources/EdgeMac/{Transcript,Composer}.swift`; modify `Chat.swift`, `Store.swift`, `App.swift`.

**Interfaces — Consumes:** Tasks 4–6. **Removes:** `Message`, `Store.messages/replying/send/stopReply`, the `/inference/v1/chat/completions` request.

- [ ] **Step 1: Build `Transcript`:** one view per `Item` kind. Activity rows collapse and expand; a tool row shows `toolLine`, and expanded shows the command or input, live `toolOutput.tail`, result text, and for edits `editDiff` lines with `+`/`−`. Truncated saved output has "Show full output", paging `ReadToolOutput` 500 lines at a time. Displayed output passes `printedOutput`, has ANSI escapes removed and is capped at 2000 lines per view. Reply text draws `blocks` with a Copy button on code. Turn footer: `Worked for …`, tok/s, Copy. An open turn shows what it is waiting on from `live` (model loading, reading the prompt, retrying), with the words in `components/chat/activity.tsx`.
- [ ] **Step 2: Build `Composer`:** text field (Return sends, Shift-Return newline), model menu, effort menu when levels exist, Full access / Read only menu with the descriptions from `permissions-picker.tsx`, context `used/limit`, send or stop button, queued rows with "Send now" and "Edit". The header shows the folder; the welcome screen keeps its layout and memory figure.
- [ ] **Step 3: Scrolling:** follow the end while within 32 points of it; stop following when the user scrolls up or opens a row.
- [ ] **Step 4: Build.** Expected: success, and `grep -rn "chat/completions" mac/Sources` prints nothing.
- [ ] **Step 5: Verify** with `mac/build.sh` and the app, in a scratch folder (set `folder` by the last-folder default until Task 8): read, edit, command, Stop, a queued message, Read only refusing a write, and a 5000-line command output. Screenshot light and dark.
- [ ] **Step 6: Commit** `feat(mac): agent chat`.

### Task 8: Recent chats and folders

**Files:** Create `Sources/EdgeMac/Recents.swift`; modify `App.swift`, `Chat.swift`, `ChatStore.swift`, `Sources/EdgeKit/Requests.swift` and its tests.

**Interfaces — Produces:** `public struct Recent: Decodable {id, title, cwd, running, time}`, `public func grouped(_ sessions: [Recent], home: String) -> [(folder: String, label: String, sessions: [Recent])]` (newest group first, Home labelled `Home`).

- [ ] **Step 1: Write the failing test** for `grouped`: two folders, order by newest `updated`, trailing slash ignored, Home label. **Step 2: Run** (fail). **Step 3: Implement.** **Step 4: Run** (pass).
- [ ] **Step 5: Build the list:** "Recent" under the nav, 30 rows then "Show more" (raise `limit`, at most 100 per call, page by `offset`), running mark, context menu Rename (inline, at most 200 characters, `RenameSession {sessionId, from, title}`) and Delete (confirm, `RemoveSession`). Reread when `StreamChanges` names `ListSessions`; if the running mark does not clear that way, also reread on the existing 5 s tick. Deleting or `removed` on the open chat returns to the welcome screen.
- [ ] **Step 6: Folder menu** on the welcome screen's folder name: recent folders and "Choose folder…" (`NSOpenPanel`, directories only). Fixed once the chat exists.
- [ ] **Step 7: Verify** by hand: reopen after quit; rename and delete a test chat only. **Commit** `feat(mac): saved conversations and folders`.

### Task 9: Settings come from the service

**Files:** Modify `Sources/EdgeMac/{Settings,Store}.swift`, `ChatStore.swift`, `Sources/EdgeKit/Requests.swift` and its tests.

**Interfaces — Produces:** `public func modelDefaults(_ current: JSON?, reasoningEffort: String?, maxOutputTokens: Int?) -> JSON` (keeps every other saved setting), `public func sampling(_ current: JSON, temperature: Double?) -> JSON` (nil removes the key, keeps the rest).

- [ ] **Step 1: Write the failing tests** for both: other keys such as `seed` and `topP` survive; nil removes. **Step 2: Run** (fail). **Step 3: Implement.** **Step 4: Run** (pass).
- [ ] **Step 5: Wire Settings:** rows titled for the selected model, read with `ListModelDefaults` and `GetModelSampling`, written with `SaveModelDefaults` and `SetModelSampling` when the control is released, not while it moves. Temperature has a "Model default" reset. Thinking shows the model's own levels. Remove the `thinking`, `temperature` and `maxTokens` `AppStorage` keys.
- [ ] **Step 6: Verify:** `grep -rnE '"(thinking|temperature|maxTokens)"\)' mac/Sources/EdgeMac` shows no `AppStorage`; change each on a model, read it back with the same calls, then restore the old values. **Commit** `feat(mac): model settings owned by the service`.

### Task 10: Whole check and README

**Files:** Modify `mac/README.md`.

- [ ] **Step 1: Run tests and `mac/build.sh`.** Expected: all pass, app built.
- [ ] **Step 2: Repeat** Task 7 step 5 and Task 8 step 7 on the built app, and open the conversation that existed before this work.
- [ ] **Step 3: Measure** with `footprint -p Edge` settled and during a turn; record both next to 61 MB.
- [ ] **Step 4: Update** the README's "Not yet ported" list: drop agent chat; keep attachments, mentions, skills, file panel, unread dots. Add `swift test --package-path mac`.
- [ ] **Step 5: Commit** `docs(mac): agent chat status`.
