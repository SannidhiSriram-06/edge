import { useEffect, useRef, useState, type KeyboardEvent, type RefObject } from "react"
import { Option } from "effect"
import { Popover } from "@base-ui/react/popover"
import type { InferenceModel, ReasoningEffort, ResponseReasoningEffort } from "@magnitudedev/sdk"
import { reasoningEffortFor, reasoningLevels } from "@magnitudedev/client-common"
import { thinkingBudgetOf } from "@magnitudedev/utils/reasoning-budget"
import { CheckIcon, MagnifyingGlassIcon } from "@phosphor-icons/react"
import { Input } from "../ui/input"
import { composingKey } from "./keyboard"
import { NamedLogo, labForName } from "../model-logo"

/** One model the picker offers: what it is called, the context it is served at here, and what else to know about it. */
export interface PickerModel {
  readonly model: InferenceModel
  readonly name: string
  readonly context: number
  /** Whether the model is loaded here now, so a chat on it starts without swapping models. */
  readonly loaded: boolean
  readonly note: string | null
}

const byName = (a: PickerModel, b: PickerModel) => a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: "base" })

/**
 * The picker's flat list order: loaded models first, then unloaded ones, each sorted by name with numeric awareness.
 */
export const sortPickerModels = (models: readonly PickerModel[]): readonly PickerModel[] =>
  [...models].sort((a, b) => Number(b.loaded) - Number(a.loaded) || byName(a, b))

/** Whether a model's name holds every word of the search, ignoring case and order. */
export const matchesModelSearch = (name: string, search: string): boolean => {
  const haystack = name.toLowerCase()
  return search.trim().toLowerCase().split(/\s+/).every(word => haystack.includes(word))
}

/** Up and Down through a picker's model rows, wrapping at either end; from outside the rows, both start at the top. */
export const stepModelRows = (event: KeyboardEvent<HTMLElement>, list: HTMLElement | null) => {
  event.preventDefault()
  const rows = [...(list?.querySelectorAll<HTMLButtonElement>("button:not(:disabled)") ?? [])]
  const index = rows.indexOf(document.activeElement as HTMLButtonElement)
  rows[index === -1 ? 0 : (index + (event.key === "ArrowDown" ? 1 : rows.length - 1)) % rows.length]?.focus()
}

/**
 * A model picker's search box; Enter takes the first model that matches. Keys of an IME composition stay the IME's:
 * they neither pick a model nor reach the picker's arrow-key handling.
 */
export function ModelSearch({ inputRef, value, onChange, onPickFirst }: {
  inputRef?: RefObject<HTMLInputElement | null>
  value: string
  onChange: (value: string) => void
  onPickFirst: () => void
}) {
  return <div className="model-picker-search">
    <MagnifyingGlassIcon aria-hidden="true" className="pointer-events-none absolute left-4.5 top-1/2 size-3.5 -translate-y-1/2 text-slate-400" />
    <Input ref={inputRef} value={value} onChange={event => onChange(event.target.value)} placeholder="Find a model" aria-label="Find a model"
      className="h-8 pl-8 text-[13px]" onKeyDown={event => {
        if (composingKey(event.nativeEvent.isComposing, event.keyCode)) { event.stopPropagation(); return }
        if (event.key === "Enter") { event.preventDefault(); onPickFirst() }
      }} />
  </div>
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
          <span aria-hidden="true" className={`block h-3 rounded-full border border-slate-200 transition-colors dark:border-slate-700 ${filled ? "bg-orange-500 border-orange-500 dark:border-orange-500" : "bg-transparent group-hover:bg-orange-500/30"}`} />
          <span className={`label-mono truncate text-[10px] ${chosen ? "font-semibold underline decoration-2 underline-offset-4" : "opacity-65 group-hover:opacity-100"}`}>{level.label}</span>
        </button>
      })}
    </div>
    {caption && <p className="mt-3 text-xs leading-4 text-slate-600 dark:text-slate-400">{caption}</p>}
  </div>
}

/** One model row inside the picker's listbox. */
export function ModelPickerOption({ entry, current, onSelect }: {
  entry: PickerModel
  current: boolean
  onSelect: (model: InferenceModel) => void
}) {
  return <button type="button" role="option" aria-selected={current} data-model-id={entry.model.id}
    onClick={() => onSelect(entry.model)}
    onKeyDown={event => { if (event.key === "Enter") { event.preventDefault(); onSelect(entry.model) } }}>
    <span className="chat-popover-row">
      <NamedLogo name={entry.model.name} lab={labForName(entry.model.name)} className="size-3 shrink-0" />
      <span className="flex min-w-0 flex-1 items-center gap-1.5">
        <span className="min-w-0 truncate">{entry.name}</span>
        {entry.loaded && <span className="model-picker-loaded"><span aria-hidden="true" className="model-picker-loaded-dot" />Loaded</span>}
      </span>
      <span className="shrink-0 text-xs text-slate-400">{contextLabel(entry.context)}</span>
      <span className="flex size-4 shrink-0 items-center justify-center">{current && <CheckIcon className="size-3.5" />}</span>
    </span>
    {entry.note && <span className="model-picker-row-note">{entry.note}</span>}
  </button>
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
  const [search, setSearch] = useState("")
  const popup = useRef<HTMLDivElement>(null)
  const list = useRef<HTMLDivElement>(null)
  const searchBox = useRef<HTMLInputElement>(null)
  const ordered = sortPickerModels(models)
  const shown = ordered.filter(entry => matchesModelSearch(entry.name, search))
  const order = ordered.map(entry => entry.model.id).join("\0")
  const committedOrder = useRef(order)
  // The model row that has focus. Reordering a focused button via DOM moves can drop focus in browsers; focus follows
  // that model to its new position so arrow-key navigation continues in place. Any deliberate blur (including onto
  // non-focusable text when no reorder is committing) or closing the picker forgets it.
  const focused = useRef<string | null>(null)
  useEffect(() => {
    const reordered = committedOrder.current !== order
    committedOrder.current = order
    if (!open) { focused.current = null; return }
    const id = focused.current
    if (!reordered || id === null) return
    const active = document.activeElement
    if (active !== null && active !== document.body && active !== popup.current) return
    const row = list.current?.querySelector<HTMLButtonElement>(`[data-model-id="${CSS.escape(id)}"]`)
    if (row) row.focus()
    else focused.current = null
  }, [open, order])
  const levels = reasoningLevels(model)
  const effort = Option.getOrUndefined(reasoningEffortFor(model, selected))
  const suffix = thinkingSuffix(model, selected)
  const step = (by: number) => {
    const index = levels.findIndex(level => level.value === effort)
    const next = levels[Math.min(levels.length - 1, Math.max(0, index + by))]
    if (next && next.value !== effort) onEffort(next.value)
  }
  const pick = (picked: InferenceModel) => { onModel(picked); setOpen(false); setSearch("") }
  // Left and Right step the thinking level, except in a search box with text in it, where they move the caret.
  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
      if (event.target === searchBox.current && search !== "") return
      event.preventDefault()
      step(event.key === "ArrowLeft" ? -1 : 1)
      return
    }
    if (event.key === "ArrowDown" || event.key === "ArrowUp") stepModelRows(event, list.current)
  }
  return <Popover.Root open={open} onOpenChange={next => { setOpen(next); if (!next) setSearch("") }}>
    <Popover.Trigger disabled={models.length === 0} aria-label={`Model and thinking: ${name}${suffix ? `, ${suffix}` : ""}`}
      className="model-picker-trigger">
      {models.some(entry => entry.loaded && entry.model.id === model?.id) && <span aria-hidden="true" className="size-2 shrink-0 rounded-full bg-green-500 dark:bg-green-400" />}
      {model && <NamedLogo name={model.name} lab={labForName(model.name)} className="size-3 shrink-0" />}
      <span className="truncate">{name}</span>
      {suffix && <span className="shrink-0 text-slate-500 dark:text-slate-400">{suffix}</span>}
    </Popover.Trigger>
    <Popover.Portal>
      <Popover.Positioner side="top" align="end" sideOffset={6} className="isolate z-50">
        <Popover.Popup ref={popup} initialFocus={popup} className="chat-popover w-[25rem] max-w-[calc(100vw-2rem)]" onKeyDown={onKeyDown}>
          {levels.length > 0 && <div className="border-b border-slate-200 px-3 pb-3 pt-3 dark:border-slate-700">
            <div className="label-mono mb-3 flex items-center justify-between"><span>Thinking</span><span className="opacity-65">{suffix}</span></div>
            <ThinkingLevels levels={levels} effort={effort} onEffort={onEffort} label="Thinking level" />
          </div>}
          <ModelSearch inputRef={searchBox} value={search} onChange={setSearch} onPickFirst={() => { if (shown[0]) pick(shown[0].model) }} />
          <div ref={list} role="listbox" aria-label="Model" className="chat-popover-list"
            onFocus={event => { focused.current = event.target.dataset.modelId ?? null }}
            onBlur={event => {
              if (event.relatedTarget !== null || committedOrder.current === order) focused.current = null
            }}>
            {shown.length === 0 && <p className="px-2 py-1.5 text-slate-500">No models match.</p>}
            {shown.map(entry => (
              <ModelPickerOption key={entry.model.id} entry={entry} current={entry.model.id === model?.id} onSelect={pick} />
            ))}
          </div>
          <button type="button" className="model-picker-manage" onClick={() => { setOpen(false); onManage() }}>Manage models…</button>
        </Popover.Popup>
      </Popover.Positioner>
    </Popover.Portal>
  </Popover.Root>
}
