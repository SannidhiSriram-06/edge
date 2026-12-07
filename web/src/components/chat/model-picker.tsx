import { useRef, useState, type KeyboardEvent } from "react"
import { Option } from "effect"
import { Popover } from "@base-ui/react/popover"
import type { InferenceModel, ReasoningEffort, ResponseReasoningEffort } from "@magnitudedev/sdk"
import { reasoningEffortFor, reasoningLevels } from "@magnitudedev/client-common"
import { thinkingBudgetOf } from "@magnitudedev/utils/reasoning-budget"
import { CheckIcon } from "@phosphor-icons/react"
import { NamedLogo, labForName } from "../model-logo"

/** One model the picker offers: what it is called, the context it is served at here, and what else to know about it. */
export interface PickerModel {
  readonly model: InferenceModel
  readonly name: string
  readonly context: number
  readonly note: string | null
}

const contextLabel = (tokens: number) => tokens >= 1024 ? `${Math.round(tokens / 1024)}K` : `${tokens}`

/** What the trigger says after the model's name: its thinking level, or nothing for a model without thinking. */
export const thinkingSuffix = (model: InferenceModel | undefined, selected: Option.Option<ResponseReasoningEffort>) => {
  const levels = reasoningLevels(model)
  if (levels.length === 0) return null
  const effort = Option.getOrUndefined(reasoningEffortFor(model, selected))
  const label = levels.find(level => level.value === effort)?.label ?? levels[0]!.label
  return label === "Off" ? "Thinking off" : label
}


type Level = { readonly value: ReasoningEffort; readonly label: string }

/** What a level means for a reply, in a line under the levels. */
const levelCaption = (level: Level | undefined) => {
  if (!level) return null
  const budget = thinkingBudgetOf(level.value)
  if (budget !== null) return `Thinks for up to ${budget.toLocaleString("en-US")} tokens before it answers.`
  if (level.value === "none" || level.value === "off") return "No thinking: the reply starts at once."
  if (level.label === "Max") return "No cap: it thinks for as long as the model needs."
  return null
}

/**
 * The thinking levels as a meter: a segment for each level, filled up to the chosen one, with the level's name under
 * it and what it means under them all. Arrow keys step it, as they do anywhere in the picker.
 */
export function ThinkingLevels({ levels, effort, onEffort, label, className }: {
  levels: readonly Level[]
  effort: string | undefined
  onEffort: (effort: ReasoningEffort) => void
  label: string
  className?: string
}) {
  const index = levels.findIndex(level => level.value === effort)
  const caption = levelCaption(levels[index])
  return <div className={className}>
    <div role="radiogroup" aria-label={label} className="grid gap-1.5" style={{ gridTemplateColumns: `repeat(${levels.length}, minmax(0, 1fr))` }}>
      {levels.map((level, at) => {
        const chosen = at === index
        const filled = at <= index && level.label !== "Off"
        return <button key={level.value} type="button" role="radio" aria-checked={chosen} onClick={() => onEffort(level.value)}
          className="group flex min-w-0 flex-col items-stretch gap-2 text-left outline-offset-4">
          <span aria-hidden="true" className={`block h-3 border border-slate-950 transition-colors dark:border-slate-300 ${filled ? "bg-navy-600" : "bg-transparent group-hover:bg-navy-600/30"}`} />
          <span className={`label-mono truncate text-[10px] ${chosen ? "font-semibold underline decoration-2 underline-offset-4" : "opacity-65 group-hover:opacity-100"}`}>{level.label}</span>
        </button>
      })}
    </div>
    {caption && <p className="mt-3 text-xs leading-4 text-slate-600 dark:text-slate-400">{caption}</p>}
  </div>
}

/**
 * The composer's model and thinking control: one pill naming the model and its thinking level, opening a popover
 * with the thinking levels on top and the models below. Choosing a model selects it and closes the popover.
 */
export function ModelPicker({ models, model, name, selected, onModel, onEffort, onManage }: {
  models: readonly PickerModel[]
  model: InferenceModel | undefined
  name: string
  selected: Option.Option<ResponseReasoningEffort>
  onModel: (model: InferenceModel) => void
  onEffort: (effort: ReasoningEffort) => void
  onManage: () => void
}) {
  const [open, setOpen] = useState(false)
  const list = useRef<HTMLDivElement>(null)
  const levels = reasoningLevels(model)
  const effort = Option.getOrUndefined(reasoningEffortFor(model, selected))
  const suffix = thinkingSuffix(model, selected)
  const step = (by: number) => {
    const index = levels.findIndex(level => level.value === effort)
    const next = levels[Math.min(levels.length - 1, Math.max(0, index + by))]
    if (next && next.value !== effort) onEffort(next.value)
  }
  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
      event.preventDefault()
      step(event.key === "ArrowLeft" ? -1 : 1)
      return
    }
    if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return
    event.preventDefault()
    const rows = [...(list.current?.querySelectorAll<HTMLButtonElement>("button:not(:disabled)") ?? [])]
    const index = rows.indexOf(document.activeElement as HTMLButtonElement)
    rows[index === -1 ? 0 : (index + (event.key === "ArrowDown" ? 1 : rows.length - 1)) % rows.length]?.focus()
  }
  return <Popover.Root open={open} onOpenChange={setOpen}>
    <Popover.Trigger disabled={models.length === 0} aria-label={`Model and thinking: ${name}${suffix ? `, ${suffix}` : ""}`}
      className="model-picker-trigger">
      {model && <NamedLogo name={model.name} lab={labForName(model.name)} className="size-3 shrink-0" />}
      <span className="truncate">{name}</span>
      {suffix && <span className="shrink-0 text-slate-400 dark:text-slate-500">{suffix}</span>}
    </Popover.Trigger>
    <Popover.Portal>
      <Popover.Positioner side="top" align="end" sideOffset={6} className="isolate z-50">
        <Popover.Popup className="chat-popover w-80" onKeyDown={onKeyDown}>
          {levels.length > 0 && <div className="border-b border-slate-950 px-3 pb-3 pt-3 dark:border-slate-700">
            <div className="label-mono mb-3 flex items-center justify-between"><span>Thinking</span><span className="opacity-65">{suffix}</span></div>
            <ThinkingLevels levels={levels} effort={effort} onEffort={onEffort} label="Thinking level" />
          </div>}
          <div ref={list} role="listbox" aria-label="Model" className="chat-popover-list">
            {models.map(entry => {
              const current = entry.model.id === model?.id
              return <button key={entry.model.id} type="button" role="option" aria-selected={current}
                onClick={() => { onModel(entry.model); setOpen(false) }}
                onKeyDown={event => { if (event.key === "Enter") { event.preventDefault(); onModel(entry.model); setOpen(false) } }}>
                <span className="chat-popover-row">
                  <NamedLogo name={entry.model.name} lab={labForName(entry.model.name)} className="size-3 shrink-0" />
                  <span className="min-w-0 flex-1 truncate">{entry.name}</span>
                  <span className="shrink-0 text-xs text-slate-400">{contextLabel(entry.context)}</span>
                  <span className="flex size-4 shrink-0 items-center justify-center">{current && <CheckIcon className="size-3.5" />}</span>
                </span>
                {entry.note && <span className="model-picker-row-note">{entry.note}</span>}
              </button>
            })}
          </div>
          <button type="button" className="model-picker-manage" onClick={() => { setOpen(false); onManage() }}>Manage models…</button>
        </Popover.Popup>
      </Popover.Positioner>
    </Popover.Portal>
  </Popover.Root>
}
