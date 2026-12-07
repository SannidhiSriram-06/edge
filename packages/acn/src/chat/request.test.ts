import { Option } from "effect"
import { describe, expect, it } from "vitest"
import { reasoningFields } from "./request"

describe("reasoningFields", () => {
  it("sends an engine effort as it is", () => {
    expect(reasoningFields(Option.some("none"))).toEqual({ reasoning_effort: "none" })
    expect(reasoningFields(Option.some("high"))).toEqual({ reasoning_effort: "high" })
  })
  it("sends a capped level as the engine's thinking under a token cap", () => {
    expect(reasoningFields(Option.some("budget-1024"))).toEqual({ reasoning_effort: "high", thinking_budget_tokens: 1024 })
    expect(reasoningFields(Option.some("budget-16384"))).toEqual({ reasoning_effort: "high", thinking_budget_tokens: 16384 })
  })
  it("sends nothing without an effort", () => {
    expect(reasoningFields(Option.none())).toEqual({})
  })
})
