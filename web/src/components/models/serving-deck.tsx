import { Result } from "@effect-atom/atom-react"
import { Option } from "effect"
import {
  activeLocalModel, deriveHardwareMemoryView, formatLocalModelDisplayName, formatMemoryCapacity, formatModelLoadPercentage,
  isMeasuredModelLoadStage, memoryDomainBarLayout, participatingMemoryDomains, residentModelAllocation,
  useLocalInferenceHardware, useLocalModelMutations, useLocalModels, useLocalModelStopStatus,
} from "@magnitudedev/client-common"
import { useNavigate } from "../../session"
import { MemoryFigures } from "../memory-breakdown"
import { Button } from "../ui/button"

/**
 * The one leading object of the Models page: the model in memory with its memory bar and what to do with it, or, with
 * nothing loaded, a quiet line saying so. It reads the same atoms as Settings → General.
 */
export function ServingDeck() {
  const models = useLocalModels()
  const hardware = useLocalInferenceHardware()
  const { stop } = useLocalModelMutations()
  const stopping = useLocalModelStopStatus()
  const navigate = useNavigate()
  const active = Result.isSuccess(models) ? Option.getOrUndefined(activeLocalModel(models.value)) : undefined
  if (active === undefined) {
    return <section aria-label="In memory" className="mt-6 border border-slate-200 bg-white px-4 py-3 dark:border-slate-700 dark:bg-slate-850">
      <p className="text-[13px] font-semibold">Nothing in memory</p>
      <p className="text-[13px] text-slate-600 dark:text-slate-400">Load a model below. Your fans will let you know.</p>
    </section>
  }
  const residency = active.residency
  const loading = residency?._tag === "Requested" || residency?._tag === "Loading"
  const serving = residency?._tag === "Ready"
  const percent = residency?._tag === "Loading" && isMeasuredModelLoadStage(residency.stage) ? formatModelLoadPercentage(residency.fraction) : null
  const allocation = residentModelAllocation(residency)
  const inMemory = Result.isSuccess(hardware)
    ? participatingMemoryDomains(deriveHardwareMemoryView(hardware.value, allocation)).map(memoryDomainBarLayout).reduce((sum, layout) => sum + (layout.modelBytes ?? 0), 0)
    : 0
  // The amount and its own unit, so a model under 1 GB reads "755 MB in memory", never "755 MB" over "GB in memory".
  const [inMemoryAmount, inMemoryUnit] = formatMemoryCapacity(inMemory).split(" ") as [string, string]
  const state = serving ? "Serving" : loading ? (percent ? `Loading ${percent}` : "Loading") : "Stopping"
  return <section aria-label="In memory" className="serving-deck mt-6 border border-slate-950 bg-white dark:border-slate-450 dark:bg-slate-850">
    <div className="flex items-start justify-between gap-6 px-4 pt-4">
      <div className="min-w-0">
        <span className={`inline-flex items-center gap-1.5 border px-1.5 font-mono text-[11px] uppercase tracking-[0.1em] ${serving ? "border-green-500 text-green-700 dark:border-green-400 dark:text-green-400" : "border-slate-450 text-slate-600 dark:text-slate-300"}`}>
          <span aria-hidden="true" className={`size-1.5 ${serving ? "bg-green-400" : "bg-violet-400"}`} />{state}
        </span>
        <h2 className="mt-2 truncate font-heading text-[22px] font-semibold leading-7 tracking-[-0.015em]">{formatLocalModelDisplayName(active.model)}</h2>
      </div>
      {inMemory > 0 && <div className="shrink-0 text-right">
        <div className="font-display text-[44px] font-semibold leading-[44px] tabular-nums tracking-[-0.02em]">{inMemoryAmount}</div>
        <div className="font-mono text-[11px] uppercase tracking-[0.1em] text-slate-500 dark:text-slate-400">{inMemoryUnit} in memory</div>
      </div>}
    </div>
    <MemoryFigures allocation={Result.isSuccess(models) ? allocation : null} hardware={Result.value(hardware)} pendingLabel="Available once loaded" />
    <div className="flex items-center gap-2 border-t border-slate-200 px-4 py-3 dark:border-slate-700">
      {serving && <Button onClick={() => navigate("chat")}>Chat with it</Button>}
      <Button variant="outline" disabled={stopping.pending || residency?._tag === "Stopping"} onClick={() => stop()}>{loading ? "Cancel" : "Stop"}</Button>
    </div>
  </section>
}
