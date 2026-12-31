import type { ReactNode } from "react"
import { thinkingLadder } from "@magnitudedev/client-common"
import type { InferenceModel, ReasoningEffort } from "@magnitudedev/sdk"

/** Off to Max as one radio group; the levels this model lacks stay visible and say why. */
export function ThinkingLevels({ model, effort, disabled, label, onPick }: {
  readonly model: InferenceModel | undefined
  readonly effort: string | undefined
  readonly disabled?: boolean
  readonly label: string
  readonly onPick: (value: ReasoningEffort) => void
}): ReactNode {
  return <div role="radiogroup" aria-label={label} className="model-picker-levels flex-wrap">
    {thinkingLadder(model).map(rung => <button key={rung.label} type="button" role="radio" title={rung.reason}
      disabled={disabled || rung.value === undefined} aria-checked={rung.value !== undefined && rung.value === effort}
      className="disabled:opacity-35" onClick={() => { if (rung.value !== undefined && rung.value !== effort) onPick(rung.value) }}>{rung.label}</button>)}
  </div>
}
