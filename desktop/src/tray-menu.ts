import type { OwnedServiceState } from "@magnitudedev/sdk/desktop-host"
import type { ApplicationPage, ModelTrayPresentation } from "@magnitudedev/client-common"

/** The id of the model line when it shows an active model: the item a native row replaces. */
export const MODEL_STATUS_ITEM = "model-status"

interface TrayActions {
  readonly open: (page?: ApplicationPage) => void
  readonly quickAsk: () => void
  readonly stopModel: () => void
  readonly quit: () => void
  readonly restartUpdate: () => void
}
export const buildTrayMenu = (state: {
  readonly service: OwnedServiceState["_tag"] | "Unknown"
  readonly model: typeof ModelTrayPresentation.Type
  readonly updateReady: boolean
  /** The hotkey that also opens Quick Ask; absent when the system refused it. */
  readonly quickAskAccelerator?: string | undefined
}, actions: TrayActions) => [
  { label: state.service === "Ready" ? "Service running" : state.service === "Failed" || state.service === "CleanupFailed" ? "Service needs attention" : (state.service === "Stopping" || state.service === "Stopped") ? "Stopping Edge…" : "Service starting…", enabled: false },
  state.service === "Ready"
    ? { ...(state.model.status._tag === "Some" ? { id: MODEL_STATUS_ITEM } : {}), label: state.model.label, enabled: false }
    : { label: "Model status unavailable", enabled: false },
  { type: "separator" as const },
  { label: "Quick Ask", ...(state.quickAskAccelerator ? { accelerator: state.quickAskAccelerator } : {}), click: actions.quickAsk },
  { label: "Open Edge", click: () => actions.open() },
  { label: "Models", click: () => actions.open("models") },
  { label: "Settings", click: () => actions.open("settings") },
  ...(state.service === "Ready" && state.model.canStop ? [{ label: "Stop Model", click: actions.stopModel }] : []),
  { type: "separator" as const },
  ...(state.updateReady ? [{ label: "Restart to Update", click: actions.restartUpdate }] : []),
  { label: "Quit Edge", click: actions.quit },
]
