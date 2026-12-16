# Compare two models

## Intent

Send one prompt to two models, read the replies side by side, keep the one you like.

## Constraint

The service holds one model at a time (`inference/service/server/src/residency/mod.rs`): a request for another
model queues until the running reply ends, then loads. The second reply therefore starts after the first
finishes. The two models are never resident together, so a "both will not fit" warning has nothing to warn
about.

## Behaviour

- **From the composer:** turn on Compare, pick a second model, send. The first reply streams; when it completes,
  the second starts.
- **From a reply:** Compare on the latest reply asks a second model the same prompt.
- While Compare is on, one line says: "Edge loads one model at a time, so the second reply starts after a model
  switch." Each model shows its fit label (`fitVerdict`). The line shows only when both models run on this
  computer.
- The two replies sit side by side (stacked on narrow windows), each with its model's name and Keep this one.
- Keep removes the other reply from the chat. Sending the next message without choosing keeps the newer reply.
- Only the kept reply is context for later messages.
- Stopping or failing the first reply cancels the second.
- At most two replies; no comparing on older turns.

## Approaches

1. **Inside the chat (chosen).** Works on any turn; needs a small service change.
2. **Two new chats.** Web only, but only for a chat's first message.
3. **Both models loaded at once.** Truly parallel, but reworks the residency actor. Out of scope.

## Design

A comparison is a retry with another model that keeps the reply it replaced.

- **Transcript fold:** an assistant message carries `previous`, the reply its retry replaced (always ended).
  A retry sets it; `message_sent` drops it. Request building reads only the current reply.
- **Keep:** one new event, `response_kept { responseId }`, and command `KeepResponse { chatId, responseId }`.
  The fold makes that reply current and drops the other. Keeping a reply that is already the only one does
  nothing, so replays are safe. It is rejected while a response runs.
- **No change** to how responses start, to the engine, or to stored events already written.
- **Web:** side by side whenever the latest reply has a completed `previous` from a different model. So Try
  again after switching models compares too; Try again on the same model behaves as it does today.
- **Sequencing:** the web client holds the chosen second model per chat and issues the retry when the first
  reply completes. If you are in another chat then, it runs when you return. A reload forgets it, and the
  reply's Compare button remains.

## Verification

Fold and command unit tests in `packages/acn/src/chat`; component tests for the compare view in `web`; one
real comparison in the running app with two installed models.
