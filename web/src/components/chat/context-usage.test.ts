import { DateTime, Option } from "effect"
import { describe, expect, it } from "vitest"
import type { ChatMessage } from "@magnitudedev/sdk"
import { contextUsage } from "./context-usage"

const time = DateTime.unsafeMake(0)
const user = (text: string) => ({ _tag: "user", id: "u", text, attachments: [], sources: Option.none(), time }) as unknown as ChatMessage
const reply = (text: string, usage: Option.Option<{ promptTokens: number; completionTokens: number; cachedTokens: number }>) =>
  ({ _tag: "assistant", id: "a", model: "m", started: time, settings: { systemPrompt: "x".repeat(40), stop: [] }, content: [{ _tag: "text", text, time: { started: time, ended: time } }], end: Option.some({ time, outcome: { _tag: "completed" }, usage, timings: Option.none() }), previous: Option.none() }) as unknown as ChatMessage

describe("context usage", () => {
  it("is unknown until a reply has been measured", () => {
    expect(Option.isNone(contextUsage([user("hi")]))).toBe(true)
    expect(Option.isNone(contextUsage([user("hi"), reply("yo", Option.none())]))).toBe(true)
  })

  it("divides the engine's total, putting what text doesn't explain under other", () => {
    const usage = Option.getOrThrow(contextUsage([user("y".repeat(80)), reply("r".repeat(120), Option.some({ promptTokens: 100, completionTokens: 30, cachedTokens: 0 }))]))
    expect(usage.used).toBe(130)
    expect(Object.fromEntries(usage.parts.map(({ part, tokens }) => [part, tokens]))).toEqual({ system: 10, yours: 20, replies: 30, other: 70 })
  })

  it("never claims more than the engine counted", () => {
    const usage = Option.getOrThrow(contextUsage([user("y".repeat(4000)), reply("r".repeat(4000), Option.some({ promptTokens: 90, completionTokens: 10, cachedTokens: 0 }))]))
    expect(usage.parts.reduce((sum, { tokens }) => sum + tokens, 0)).toBeLessThanOrEqual(101)
  })
})
