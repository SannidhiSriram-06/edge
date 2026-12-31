import { Option } from "effect"
import { type InferenceModel, type ReasoningEffort, ReasoningEffortSchema, type ResponseReasoningEffort } from "@magnitudedev/sdk"

const label = (effort: string) =>
  effort === "none" || effort === "off" ? "Off" : effort.charAt(0).toUpperCase() + effort.slice(1)

/** The reasoning levels a model offers. Display labels never change the engine's declared wire values. */
export const reasoningLevels = (
  model: InferenceModel | undefined
): readonly { readonly value: ReasoningEffort; readonly label: string }[] => {
  const reasoning = model ? Option.getOrNull(model.reasoning) : null
  return (
    reasoning?.supported_efforts
      .filter((effort) => !reasoning.mandatory || (effort !== "none" && effort !== "off"))
      .map((value) => ({ value: ReasoningEffortSchema.make(value), label: label(value) })) ?? []
  )
}

const LADDER = [
  ["none", "Off"], ["minimal", "Minimal"], ["low", "Low"], ["medium", "Medium"],
  ["high", "High"], ["xhigh", "X-high"], ["max", "Max"],
] as const

export interface ThinkingRung {
  readonly label: string
  /** The level the model offers on this rung; absent when it has none. */
  readonly value: ReasoningEffort | undefined
  /** Why the rung is unavailable. */
  readonly reason: string | undefined
}

/** Every thinking level from Off to Max, marking the ones this model doesn't have. */
export const thinkingLadder = (model: InferenceModel | undefined): readonly ThinkingRung[] => {
  const levels = reasoningLevels(model)
  return LADDER.map(([name, label]) => {
    const value = levels.find(level => level.value === name || (name === "none" && level.value === "off"))?.value
    return {
      label,
      value,
      reason: value !== undefined ? undefined
        : levels.length === 0 ? "This model can’t think"
        : name === "none" ? "This model can’t stop thinking"
        : `This model has no ${label} level`,
    }
  })
}

/** What a model's thinking cannot do, in a sentence; nothing when it can be switched off and on. */
export const thinkingLimit = (model: InferenceModel | undefined): string | undefined => {
  const levels = reasoningLevels(model)
  if (levels.length === 0) return "This model can’t think."
  if (!levels.some(level => level.value === "none" || level.value === "off")) return "This model can’t stop thinking."
  return undefined
}

/** The level a request to this model asks for: the selection when the model offers it, else its default. */
export const reasoningEffortFor = (
  model: InferenceModel | undefined,
  selected: Option.Option<ResponseReasoningEffort>
): Option.Option<ResponseReasoningEffort> => {
  const levels = reasoningLevels(model)
  if (!levels.length) return Option.none()
  if (Option.exists(selected, (value) => levels.some((level) => level.value === value))) return selected
  const reasoning = model ? Option.getOrNull(model.reasoning) : null
  return Option.some(levels.find((level) => level.value === reasoning?.default_effort)?.value ?? levels[0]!.value)
}

/**
 * The model a new chat starts on: the one a chat last sent with, while it is still usable; else the one onboarding
 * downloaded, when it is installed and can use tools; else the installed tool-capable model the recommendations rank
 * highest for this machine; else the first that can use tools. `usable` lists servable model ids that can use tools;
 * `servableOf` maps an installed model's id to its servable id.
 */
export const defaultChatModel = (input: {
  readonly usable: ReadonlyArray<string>
  readonly servableOf: (installedModelId: string) => Option.Option<string>
  readonly lastUsed: Option.Option<string>
  readonly onboardingChoice: Option.Option<string>
  readonly recommended: ReadonlyArray<ReadonlyArray<string>>
}): Option.Option<string> => {
  const usableOf = (installedModelId: string) =>
    Option.filter(input.servableOf(installedModelId), (servable) => input.usable.includes(servable))
  return Option.filter(input.lastUsed, (model) => input.usable.includes(model)).pipe(
    Option.orElse(() => Option.flatMap(input.onboardingChoice, usableOf)),
    Option.orElse(() => Option.firstSomeOf(input.recommended.flat().map(usableOf))),
    Option.orElse(() => Option.fromNullable(input.usable[0])),
  )
}
