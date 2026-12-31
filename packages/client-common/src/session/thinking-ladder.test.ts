import { Option } from "effect"
import { describe, expect, it } from "vitest"
import type { InferenceModel } from "@magnitudedev/sdk"
import { thinkingLadder, thinkingLimit } from "./models"

const model = (supported: string[] | null, mandatory = false) => ({
  reasoning: supported === null ? Option.none() : Option.some({ supported_efforts: supported, mandatory, default_effort: "high" }),
}) as unknown as InferenceModel

describe("thinkingLadder", () => {
  it("shows all seven levels and offers only the model's own", () => {
    const rungs = thinkingLadder(model(["none", "high"]))
    expect(rungs.map(rung => rung.label)).toEqual(["Off", "Minimal", "Low", "Medium", "High", "X-high", "Max"])
    expect(rungs.filter(rung => rung.value !== undefined).map(rung => rung.label)).toEqual(["Off", "High"])
    expect(thinkingLimit(model(["none", "high"]))).toBeUndefined()
  })
  it("says which models can't think or can't stop", () => {
    expect(thinkingLimit(model(null))).toBe("This model can’t think.")
    expect(thinkingLimit(model(["high"], true))).toBe("This model can’t stop thinking.")
    expect(thinkingLadder(model(["high"], true))[0]!.reason).toBe("This model can’t stop thinking")
  })
})
