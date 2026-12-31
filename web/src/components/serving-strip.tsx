import { Result } from "@effect-atom/atom-react"
import type { ReactNode } from "react"
import { modelTrayPresentation, useLocalModelMutations, useLocalModelStopStatus, useLocalModels } from "@magnitudedev/client-common"
import { Option } from "effect"
import { Button } from "./ui/button"

/** One line under every page saying which model is serving, with a way to stop it. */
export function ServingStrip(): ReactNode {
  const models = useLocalModels()
  const { stop } = useLocalModelMutations()
  const stopping = useLocalModelStopStatus()
  if (!Result.isSuccess(models)) return null
  const { label, status, canStop } = modelTrayPresentation(models.value)
  const loaded = Option.exists(status, value => value.phase === "Loaded")
  return <div role="status" aria-label="Serving" className="flex h-8 shrink-0 items-center gap-2 border-t border-slate-200 px-4 text-xs text-slate-600 tabular-nums dark:border-slate-750 dark:text-slate-400">
    <span aria-hidden="true" className={`size-2 shrink-0 rounded-full ${loaded ? "bg-green-500" : Option.isSome(status) ? "bg-orange-500" : "bg-slate-300 dark:bg-slate-700"}`} />
    <span className="min-w-0 truncate">{label}</span>
    {canStop && <Button size="xs" variant="ghost" className="ml-auto" disabled={stopping.pending || Option.exists(status, value => value.phase === "Stopping")} onClick={() => stop()}>Stop</Button>}
  </div>
}
