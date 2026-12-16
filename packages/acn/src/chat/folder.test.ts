import { mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { Effect, Option, Stream } from "effect"
import { afterEach, beforeEach, describe, expect, it } from "vitest"
import type { ChatMessage, ChatUserMessage, SessionId } from "@magnitudedev/acn-protocol"
import { done, measured, newChat, payload, serviceFixture, text } from "./chat.test-support"
import { ChatService } from "./service"

// A chat message sent with a folder: what is recorded on it, and what the model is given.

let folder: string
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), "edge-chat-folder-"))
  writeFileSync(join(folder, "trip.md"), "The flight to Lisbon leaves at nine.")
  writeFileSync(join(folder, "food.md"), "Buy rice and lentils.")
})
afterEach(() => rmSync(folder, { recursive: true, force: true }))

const reply = () => Stream.fromIterable([measured(), text("At nine [1]."), done()])

const ask = (chatId: SessionId, value: string, chosen: string | undefined = folder) =>
  ({ ...payload(chatId, value), folder: Option.fromNullable(chosen) })

const userMessages = (chatId: SessionId, responses: number) => Effect.gen(function* () {
  const service = yield* ChatService
  const messages = yield* service.watch(chatId).pipe(
    Stream.scan([] as ReadonlyArray<ChatMessage>, (current, update) =>
      update._tag === "snapshot"
        ? update.messages
        : update._tag === "changed"
        ? update.messages.reduce((all, { index, message }) =>
            index < all.length ? all.map((existing, at) => at === index ? message : existing) : [...all, message], current)
        : current),
    Stream.filter((all) => all.filter((m) => m._tag === "assistant" && Option.isSome(m.end)).length >= responses),
    Stream.runHead,
    Effect.map(Option.getOrThrow),
    Effect.timeout("5 seconds"),
  )
  return messages.filter((message): message is ChatUserMessage => message._tag === "user")
})

describe("a message sent with a folder", () => {
  it("records the passages found and gives them to the model, each text once", async () => {
    const fixture = await Effect.runPromise(serviceFixture(reply))
    const chatId = newChat()
    await fixture.run(Effect.gen(function* () {
      const service = yield* ChatService
      yield* service.start(ask(chatId, "When is the flight?"))
      yield* userMessages(chatId, 1)
      yield* service.send(ask(chatId, "Which flight, and what about rice?"))
      const [first, second] = yield* userMessages(chatId, 2)
      const found = (message: ChatUserMessage) => Option.getOrThrow(message.sources).passages.map((p) => [p.number, p.path])
      expect(found(first!)).toEqual([[1, "trip.md"]])
      expect(found(second!).sort()).toEqual([[1, "trip.md"], [2, "food.md"]])
    }))
    const sent = JSON.stringify(fixture.requests.at(-1)!.messages)
    expect(sent.split("The flight to Lisbon").length - 1).toBe(1)
    expect(sent).toContain("[1] trip.md, lines 1-1")
    expect(sent).toContain("Buy rice and lentils.")
    expect(sent).toContain("shown above: [1]")
  })

  it("keeps a citation's text after the file is gone", async () => {
    const fixture = await Effect.runPromise(serviceFixture(reply))
    const chatId = newChat()
    await fixture.run(Effect.gen(function* () {
      const service = yield* ChatService
      yield* service.start(ask(chatId, "When is the flight?"))
      yield* userMessages(chatId, 1)
      rmSync(join(folder, "trip.md"))
      yield* service.send(ask(chatId, "And the rice?"))
      const [first] = yield* userMessages(chatId, 2)
      expect(Option.getOrThrow(first!.sources).passages[0]!.text).toBe("The flight to Lisbon leaves at nine.")
    }))
  })

  it("is refused, creating no chat, when the folder cannot be opened", async () => {
    const fixture = await Effect.runPromise(serviceFixture(reply))
    const chatId = newChat()
    const error = await fixture.run(Effect.flatMap(ChatService, (service) =>
      Effect.flip(service.start(ask(chatId, "Hello", join(folder, "missing"))))))
    expect(error._tag).toBe("ChatAttachmentRejected")
    expect(Option.isNone(fixture.memory.record(chatId))).toBe(true)
  })
})
