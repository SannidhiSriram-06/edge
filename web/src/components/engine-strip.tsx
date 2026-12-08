import { Result } from "@effect-atom/atom-react"
import { Option } from "effect"
import {
  activeLocalModel, deriveHardwareMemoryView, formatLocalModelDisplayName, formatMemoryCapacity, formatModelLoadPercentage,
  isMeasuredModelLoadStage, memoryDomainBarLayout, participatingMemoryDomains, useLocalInferenceHardware, useLocalModels,
} from "@magnitudedev/client-common"

/** The one live fact about the engine, in one line: what is in memory, how much memory is in use, and the way to the palette. */
export function EngineStrip({ onOpenPalette }: { onOpenPalette: () => void }) {
  const models = useLocalModels()
  const hardware = useLocalInferenceHardware()
  const active = Result.isSuccess(models) ? Option.getOrUndefined(activeLocalModel(models.value)) : undefined
  const residency = active?.residency
  const name = active ? formatLocalModelDisplayName(active.model) : null
  const loading = residency?._tag === "Requested" || residency?._tag === "Loading"
  const serving = residency?._tag === "Ready"
  const stopping = residency?._tag === "Stopping"
  const percent = residency?._tag === "Loading" && isMeasuredModelLoadStage(residency.stage) ? formatModelLoadPercentage(residency.fraction) : null
  const memory = Result.isSuccess(hardware)
    ? participatingMemoryDomains(deriveHardwareMemoryView(hardware.value, Option.none())).map(memoryDomainBarLayout)
    : []
  const total = memory.reduce((sum, layout) => sum + layout.domain.totalBytes, 0)
  const free = memory.every(layout => layout.freeBytes !== null) ? memory.reduce((sum, layout) => sum + (layout.freeBytes ?? 0), 0) : null
  const status = serving ? "Serving" : loading ? "Loading" : stopping ? "Stopping" : "Idle"
  const mark = serving ? "bg-green-400" : loading || stopping ? "bg-violet-400" : "bg-slate-450"
  return <div role="status" className="flex h-[34px] shrink-0 items-center gap-4 border-t border-slate-200 bg-slate-50 px-4 font-mono text-xs text-slate-600 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-300">
    <span className="flex min-w-0 items-center gap-2">
      <span aria-hidden="true" className={`size-2 shrink-0 ${mark}`} />
      <span className="truncate"><span className="text-slate-950 dark:text-slate-150">{status}</span>{name ? ` · ${name}` : " · nothing in memory"}{percent ? ` · ${percent}` : ""}</span>
    </span>
    <span className="ml-auto flex shrink-0 items-center gap-4">
      {total > 0 && free !== null && <span className="tabular-nums">{formatMemoryCapacity(total - free)} / {formatMemoryCapacity(total)} in use</span>}
      <button type="button" onClick={onOpenPalette} className="border border-slate-450 px-1.5 text-slate-950 hover:bg-slate-150 focus-visible:outline-2 focus-visible:outline-orange-500 dark:text-slate-150 dark:hover:bg-slate-800" aria-label="Open command palette">⌘K</button>
    </span>
  </div>
}
