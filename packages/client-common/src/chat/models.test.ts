import { Option, Schema } from "effect"
import { InferenceModelsResponseSchema, ReasoningEffortSchema } from "@magnitudedev/sdk"
import { describe, expect, it } from "vitest"
import { reasoningEffortFor, reasoningLevels } from "./models"

const model = (reasoning: unknown) =>
  Schema.decodeUnknownSync(InferenceModelsResponseSchema)({
    object: "list",
    data: [
      {
        id: "test",
        name: "Test",
        description: "",
        created: 0,
        object: "model",
        owned_by: "local",
        context_length: 32768,
        architecture: {
          input_modalities: ["text"],
          output_modalities: ["text"],
        },
        top_provider: { context_length: 32768, max_completion_tokens: 32768 },
        supported_parameters: [],
        reasoning,
      },
    ],
  }).data[0]!
const profile = {
  mandatory: false,
  default_enabled: true,
  default_effort: "medium",
  supported_efforts: ["none", "low", "medium", "high"],
}
const effort = ReasoningEffortSchema.make
describe("Reasoning capabilities", () => {
  it("shows supported levels with Off mapped to the engine's none wire value", () => {
    expect(reasoningLevels(model(profile))).toEqual([
      { value: "none", label: "Off" },
      { value: "low", label: "Low" },
      { value: "medium", label: "Medium" },
      { value: "high", label: "High" },
    ])
  })
  it("never exposes Off for mandatory reasoning", () => {
    expect(reasoningLevels(model({ ...profile, mandatory: true })).map((level) => level.value)).toEqual([
      "low",
      "medium",
      "high",
    ])
  })
  it("uses the declared default and retains valid selections across models", () => {
    const m = model(profile)
    expect(reasoningEffortFor(m, Option.none())).toEqual(Option.some("medium"))
    expect(reasoningEffortFor(m, Option.some(effort("high")))).toEqual(Option.some("high"))
    expect(reasoningEffortFor(m, Option.some(effort("maximum")))).toEqual(Option.some("medium"))
  })
  it("omits the request value for models without reasoning", () => {
    expect(reasoningLevels(model(null))).toEqual([])
    expect(reasoningEffortFor(model(null), Option.some(effort("high")))).toEqual(Option.none())
    expect(reasoningLevels(undefined)).toEqual([])
  })
  it("adds capped levels between Off and Max for a model whose thinking is only a switch", () => {
    const switchOnly = { mandatory: false, default_enabled: true, default_effort: "high", supported_efforts: ["none", "high"] }
    expect(reasoningLevels(model(switchOnly))).toEqual([
      { value: "none", label: "Off" },
      { value: "budget-1024", label: "Light" },
      { value: "budget-4096", label: "Medium" },
      { value: "budget-16384", label: "High" },
      { value: "high", label: "Max" },
    ])
    expect(reasoningLevels(model({ ...switchOnly, mandatory: true })).map((level) => level.label)).toEqual(["Light", "Medium", "High", "Max"])
    expect(reasoningEffortFor(model(switchOnly), Option.some(effort("budget-4096")))).toEqual(Option.some("budget-4096"))
    expect(reasoningEffortFor(model(switchOnly), Option.none())).toEqual(Option.some("high"))
  })
})
