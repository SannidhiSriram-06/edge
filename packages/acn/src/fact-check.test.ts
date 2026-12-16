import { Option } from "effect"
import { describe, expect, it } from "vitest"
import { factCheckQuery, factCheckReport } from "./fact-check"

const sources = [{ title: "Heron", url: "https://example.org/heron" }]

describe("fact check", () => {
  it("keeps a claim's source only when the search returned that page", () => {
    const report = factCheckReport({ claims: [
      { claim: "A", verdict: "correct", explanation: "yes", source: "https://example.org/heron" },
      { claim: "B", verdict: "wrong", explanation: "no", source: "https://invented.example" },
    ] }, sources)
    expect(Option.getOrThrow(report).claims.map((claim) => claim.source?.url ?? null)).toEqual(["https://example.org/heron", null])
  })

  it("refuses a synthesis that isn't the asked shape", () => {
    expect(Option.isNone(factCheckReport("text", sources))).toBe(true)
    expect(Option.isNone(factCheckReport({ claims: [{ claim: "A", verdict: "maybe", explanation: "" }] }, sources))).toBe(true)
  })

  it("bounds what is sent", () => {
    expect(factCheckQuery("q".repeat(10_000), "a".repeat(100_000)).length).toBeLessThan(5_000)
  })
})
