import { Option } from "effect"
import { THINKING_BUDGETS, hasThinkingBudgets } from "@magnitudedev/utils/reasoning-budget"
import { type InferenceModel, type ReasoningEffort, ReasoningEffortSchema, type ResponseReasoningEffort } from "@magnitudedev/sdk"

const label = (effort: string) =>
  effort === "none" || effort === "off" ? "Off" : effort.charAt(0).toUpperCase() + effort.slice(1)

/**
 * The reasoning levels a model offers. Display labels never change the engine's declared wire values. A model whose
 * only thinking control is a switch also offers the capped levels between Off and its uncapped thinking, which is
 * then the highest, Max.
 */
export const reasoningLevels = (
  model: InferenceModel | undefined
): readonly { readonly value: ReasoningEffort; readonly label: string }[] => {
  const reasoning = model ? Option.getOrNull(model.reasoning) : null
  if (reasoning === null) return []
  const declared = reasoning.supported_efforts.filter((effort) => !reasoning.mandatory || (effort !== "none" && effort !== "off"))
  const level = (value: string, name: string = label(value)) => ({ value: ReasoningEffortSchema.make(value), label: name })
  if (!hasThinkingBudgets(reasoning.supported_efforts)) return declared.map((value) => level(value))
  return [
    ...declared.filter((effort) => effort === "none" || effort === "off").map((value) => level(value)),
    ...THINKING_BUDGETS.map((budget) => level(budget.effort, budget.label)),
    level("high", "Max"),
  ]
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
