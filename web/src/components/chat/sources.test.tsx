import { DateTime, Option } from "effect"
import { describe, expect, it } from "vitest"
import type { ChatMessage, MessageSources } from "@magnitudedev/sdk"
import { MessageId } from "@magnitudedev/sdk"
import { citedNumbers, citedParts } from "./citations"
import { responseSources } from "./sources"
import { renderToStaticMarkup } from "react-dom/server"
import type { ChatAssistantMessage } from "@magnitudedev/sdk"
import { ChatResponse } from "./response"

const known = new Set([1, 2])
const shown = (value: string) => citedParts(value, known).map((part) =>
  part.type === "element" ? `<${String(part.properties.href)}>` : part.type === "text" ? part.value : "")

const sources = (folder: string, number: number): MessageSources => ({
  folder,
  passages: [{ number, path: "a.md", locator: { _tag: "lines", start: 1, end: 1 }, text: "x" }],
  files: 1,
  skippedCount: 0,
  skipped: [],
})

const user = (id: string, found: Option.Option<MessageSources>): ChatMessage =>
  ({ _tag: "user", id: MessageId.make(id), text: "q", attachments: [], sources: found, time: DateTime.unsafeMake(0) })

const assistant = { _tag: "assistant" } as ChatMessage

describe("citations", () => {
  it("links the numbers of known passages, alone or listed", () => {
    expect(shown("It leaves at nine [1], see [1, 2].")).toEqual(
      ["It leaves at nine ", "<#source-1>", ", see ", "<#source-1>", "<#source-2>", "."])
  })

  it("leaves other brackets as written", () => {
    expect(shown("array[0] and [7] and [1, 7]")).toEqual(["array[0] and [7] and [1, 7]"])
    expect([...citedNumbers("a [2] b [1, 3]")]).toEqual([2, 1, 3])
  })
})

describe("responseSources", () => {
  it("lets a response cite its message's passages and every earlier one", () => {
    const found = responseSources([
      user("a", Option.some(sources("/n", 1))), assistant,
      user("b", Option.none()), assistant,
      user("c", Option.some(sources("/m", 2))), assistant,
    ])
    expect([...found.get(1)!.known.keys()]).toEqual([1])
    expect(Option.isNone(found.get(3)!.asked)).toBe(true)
    expect([...found.get(3)!.known.keys()]).toEqual([1])
    expect([...found.get(5)!.known.keys()]).toEqual([1, 2])
    expect(found.get(5)!.known.get(2)!.folder).toBe("/m")
  })

  it("is empty for a chat that never searched", () => {
    expect(responseSources([user("a", Option.none()), assistant]).size).toBe(0)
  })
})

describe("an answer given passages", () => {
  const at = DateTime.unsafeMake(0)
  const response = {
    _tag: "assistant", id: MessageId.make("r"), model: "m", reasoningEffort: Option.none(), previous: Option.none(),
    content: [{ _tag: "text", text: "At nine [1], not `array[1]`.", time: { started: at, ended: at } }],
    end: Option.some({ time: at, outcome: { _tag: "finished", finishReason: "stop" }, usage: Option.none(), timings: Option.none() }),
    started: at,
  } as unknown as ChatAssistantMessage

  it("links its citations, leaves code alone, and lists the sources and what was skipped", () => {
    const given = sources("/home/me/Notes", 1)
    const found = responseSources([
      user("a", Option.some({ ...given, skippedCount: 1, skipped: [{ path: "scan.pdf", reason: "no_text_layer" }] })),
      response,
    ])
    const html = renderToStaticMarkup(<ChatResponse response={response} notify={() => {}} sources={found.get(1)!} />)
    expect(html.match(/aria-label="Open source 1"/g)).toHaveLength(1)
    expect(html).toContain("<code>array[1]</code>")
    expect(html).toContain('aria-label="Sources"')
    expect(html).toContain("a.md, line 1")
    expect(html).toContain("scan.pdf")
  })
})
