import { renderToStaticMarkup } from "react-dom/server"
import { Option, Schema } from "effect"
import { describe, expect, it } from "vitest"
import { ChatAssistantMessage, ChatMessage, MessageId } from "@magnitudedev/sdk"
import { CompareResponses, comparedReply, nextComparisonStep } from "./compare"

const end = (finishReason = "stop") => ({ time: 2, outcome: { type: "finished", finishReason } })
const reply = (id: string, model: string, extra: object = { end: end() }) => ({
  type: "assistant",
  id,
  model,
  settings: { systemPrompt: "", stop: [] },
  started: 0,
  content: [{ type: "text", text: `${model} says hi`, time: { started: 0, ended: 1 } }],
  ...extra,
})
const { type: _type, ...replaced } = reply("first", "alpha")
const decode = Schema.decodeUnknownSync(ChatAssistantMessage)
const messages = (...encoded: ReadonlyArray<object>) => Schema.decodeUnknownSync(Schema.Array(ChatMessage))(encoded)
const first = MessageId.make("first")

describe("comparedReply", () => {
  it("is the replaced reply only when another model wrote it", () => {
    expect(Option.map(comparedReply(decode(reply("second", "beta", { end: end(), previous: replaced }))), (r) => r.id))
      .toEqual(Option.some(first))
    expect(comparedReply(decode(reply("second", "alpha", { end: end(), previous: replaced })))).toEqual(Option.none())
    expect(comparedReply(decode(reply("second", "beta")))).toEqual(Option.none())
  })
})

describe("nextComparisonStep", () => {
  it("waits until the first reply has arrived and finished", () => {
    expect(nextComparisonStep(first, messages())).toBe("wait")
    expect(nextComparisonStep(first, messages(reply("first", "alpha", {})))).toBe("wait")
    expect(nextComparisonStep(first, messages(reply("first", "alpha")))).toBe("retry")
  })

  it("is dropped when the first reply fails or the chat has moved on", () => {
    expect(nextComparisonStep(first, messages(reply("first", "alpha", { end: end("tool_calls") })))).toBe("drop")
    expect(nextComparisonStep(first, messages(reply("first", "alpha"), reply("later", "alpha")))).toBe("drop")
    expect(nextComparisonStep(first, messages(reply("second", "beta", { previous: replaced })))).toBe("drop")
  })
})

describe("CompareResponses", () => {
  const render = (current: object) =>
    renderToStaticMarkup(
      <CompareResponses
        current={decode(reply("second", "beta", { ...current, previous: replaced }))}
        previous={Option.getOrThrow(comparedReply(decode(reply("second", "beta", { previous: replaced }))))}
        nameOf={(model) => model.toUpperCase()}
        keep={() => {}}
        notify={() => {}}
      />
    )

  it("shows both replies under their models' names, the first on the left", () => {
    const html = render({ end: end() })
    expect(html.indexOf("ALPHA")).toBeLessThan(html.indexOf("BETA"))
    expect(html).toContain("alpha says hi")
    expect(html).toContain("beta says hi")
    expect(html.match(/Keep this one/g)).toHaveLength(2)
    expect(html).not.toContain(' disabled=""')
  })

  it("keeps neither while the second reply runs", () => {
    expect(render({}).match(/ disabled=""/g)).toHaveLength(2)
  })
})
