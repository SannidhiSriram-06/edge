import { useState } from "react"
import { Popover } from "@base-ui/react/popover"
import { Atom, Result } from "@effect-atom/atom-react"
import { Option } from "effect"
import {
  type ChatAssistantMessage,
  type ChatMessage,
  type ChatReplacedResponse,
  type InferenceModel,
  latestResponse,
  type MessageId,
  responseStatus,
  type ServingModelId,
  type SessionId,
} from "@magnitudedev/sdk"
import { type ChatRequest, deriveHardwareRoles, useLocalInferenceHardware } from "@magnitudedev/client-common"
import { ColumnsIcon, XIcon } from "@phosphor-icons/react"
import { Button } from "../ui/button"
import { quantOf } from "../models/data"
import { machineView } from "../models/machine"
import { FitChip, fitMemoryBytes } from "../models/parts"
import { ModelPickerOption, ModelSearch, matchesModelSearch, sortPickerModels, type PickerModel } from "./model-picker"
import { ChatResponse } from "./response"
import type { ResponseSources } from "./sources"
import type { useChatModels } from "./served-models"
import type { Artifact } from "./artifacts"

/** The model a composer's next message is also to be answered by, chosen per chat; none with compare off. */
export const compareWith = Atom.family((_chatId: SessionId | null) => Atom.keepAlive(Atom.make<string | null>(null)))

/** A second reply to ask for once the first has finished: Edge runs one model at a time. */
export interface PendingComparison {
  readonly after: MessageId
  readonly request: ChatRequest
}

export const pendingComparison = Atom.family((_chatId: SessionId | null) =>
  Atom.keepAlive(Atom.make<PendingComparison | null>(null)))

/**
 * What to do about a second reply awaiting the response `after`: ask for it once that one has completed, and drop it if
 * that one didn't complete or is no longer the latest. A watched chat may not show the response yet.
 */
export const nextComparisonStep = (after: MessageId, messages: ReadonlyArray<ChatMessage>): "wait" | "retry" | "drop" => {
  const latest = Option.getOrUndefined(latestResponse(messages))
  if (latest?.id !== after) {
    const movedOn = messages.some((message) => message.id === after)
      || (latest !== undefined && Option.exists(latest.previous, (previous) => previous.id === after))
    return movedOn ? "drop" : "wait"
  }
  const status = responseStatus(latest)
  return status === "running" ? "wait" : status === "completed" || status === "length" ? "retry" : "drop"
}

/** The reply to show beside this one: the one it replaced, when another model wrote it. */
export const comparedReply = (response: ChatAssistantMessage): Option.Option<ChatReplacedResponse> =>
  Option.filter(response.previous, (previous) => previous.model !== response.model)

/** A replaced reply as a response of its own. */
const asResponse = ({ end, ...attempt }: ChatReplacedResponse): ChatAssistantMessage =>
  ({ _tag: "assistant", ...attempt, end: Option.some(end), previous: Option.none() })

export function CompareResponses({ current, previous, nameOf, keep, retry, newChat, notify, openInPanel, sources }: {
  current: ChatAssistantMessage
  previous: ChatReplacedResponse
  nameOf: (model: ServingModelId) => string
  keep: (reply: ChatAssistantMessage) => void
  /** Asks the second model again; offered only when its reply did not complete. */
  retry?: () => void
  newChat?: () => void
  notify: (text: string) => void
  openInPanel?: (artifact: Artifact) => void
  /** Both replies answer one message, so they were given the same passages. */
  sources?: ResponseSources
}) {
  const running = Option.isNone(current.end)
  const status = responseStatus(current)
  const incomplete = !running && status !== "completed" && status !== "length"
  return (
    <div className="@container">
      <div className="grid grid-cols-1 gap-3.5 @xl:grid-cols-2">
        {[asResponse(previous), current].map((reply) => (
          <section key={reply.id} aria-label={`Reply from ${nameOf(reply.model)}`}
            className="flex min-w-0 flex-col rounded-2xl border border-slate-200 bg-card p-4 shadow-card dark:border-slate-750">
            <h2 className="label-mono mb-3 truncate">{nameOf(reply.model)}</h2>
            <div className="min-w-0 flex-1">
              <ChatResponse response={reply} notify={notify} openInPanel={openInPanel} sources={sources}
                retry={reply.id === current.id && incomplete ? retry : undefined} newChat={newChat} />
              {Option.isNone(reply.end) && reply.content.length === 0 && <p className="text-sm text-slate-500">Waiting for the reply…</p>}
            </div>
            <Button variant="outline" className="mt-3 self-start" disabled={running} onClick={() => keep(reply)}>Keep this one</Button>
          </section>
        ))}
      </div>
    </div>
  )
}

/** Chooses the other model to compare with: a list of the models, opened by the trigger. */
export function ComparePicker({ models, chosen, onChoose, disabled, trigger, className, align = "end" }: {
  models: readonly PickerModel[]
  chosen?: string
  onChoose: (model: InferenceModel) => void
  disabled?: boolean
  trigger: React.ReactNode
  className?: string
  /** The trigger's edge the list lines up with. */
  align?: "start" | "end"
}) {
  const [open, setOpen] = useState(false)
  const [search, setSearch] = useState("")
  const shown = sortPickerModels(models).filter((entry) => matchesModelSearch(entry.name, search))
  const pick = (model: InferenceModel) => { onChoose(model); setOpen(false); setSearch("") }
  return (
    <Popover.Root open={open} onOpenChange={(next) => { setOpen(next); if (!next) setSearch("") }}>
      <Popover.Trigger disabled={disabled || models.length === 0} aria-label="Compare with another model" title="Compare with another model" className={className}>
        {trigger}
      </Popover.Trigger>
      <Popover.Portal>
        <Popover.Positioner side="top" align={align} sideOffset={6} className="isolate z-50">
          <Popover.Popup className="chat-popover w-[22rem] max-w-[calc(100vw-2rem)]">
            <ModelSearch value={search} onChange={setSearch} onPickFirst={() => { if (shown[0]) pick(shown[0].model) }} />
            <div role="listbox" aria-label="Compare with" className="chat-popover-list">
              {shown.length === 0 && <p className="px-2 py-1.5 text-slate-500">No models match.</p>}
              {shown.map((entry) => <ModelPickerOption key={entry.model.id} entry={entry} current={entry.model.id === chosen} onSelect={pick} />)}
            </div>
          </Popover.Popup>
        </Popover.Positioner>
      </Popover.Portal>
    </Popover.Root>
  )
}

export const compareIcon = <ColumnsIcon aria-hidden="true" />

/**
 * What the composer says while compare is on: who is compared, how each fits this computer, and that two models here
 * answer one after the other.
 */
export function CompareNotice({ models, localFor, nameOf, onOff }: {
  models: readonly [InferenceModel, InferenceModel]
  localFor: ReturnType<typeof useChatModels>["localFor"]
  nameOf: (model: InferenceModel) => string
  onOff: () => void
}) {
  const hardware = useLocalInferenceHardware()
  const fit = Result.isSuccess(hardware)
    ? { memory: deriveHardwareRoles(hardware.value).servingMemory, bytes: fitMemoryBytes(machineView(hardware.value)) }
    : null
  const bothLocal = models.every((model) => localFor(model.id) !== undefined)
  return (
    <div className="mb-3 flex items-start gap-3 text-xs text-slate-600 dark:text-slate-400">
      <div className="min-w-0 flex-1 space-y-1.5">
        <p className="flex flex-wrap items-center gap-x-2 gap-y-1.5">
          {models.map((model, index) => {
            const local = localFor(model.id)
            return (
              <span key={model.id} className="inline-flex items-center gap-1.5">
                {index > 0 && <span className="text-slate-500">and</span>}
                <span className="font-medium text-slate-900 dark:text-slate-100">{nameOf(model)}</span>
                {local && fit && <FitChip quant={quantOf(local, fit.memory)} memoryBytes={fit.bytes} />}
              </span>
            )
          })}
        </p>
        {bothLocal && <p>Edge loads one model at a time, so the second reply starts after a model switch.</p>}
      </div>
      <button type="button" className="chat-message-action" aria-label="Stop comparing" title="Stop comparing" onClick={onOff}>
        <XIcon />
      </button>
    </div>
  )
}
