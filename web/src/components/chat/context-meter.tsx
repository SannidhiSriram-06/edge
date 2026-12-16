import { Popover } from "@base-ui/react/popover"
import { formatContext } from "@magnitudedev/client-common"
import type { ContextPart, ContextUsage } from "./context-usage"
import { number } from "./shared"

const PARTS: Record<ContextPart, { readonly label: string; readonly color: string }> = {
  system: { label: "Instructions", color: "bg-slate-500" },
  yours: { label: "Your messages", color: "bg-orange-500" },
  replies: { label: "Replies", color: "bg-green-500" },
  thinking: { label: "Thinking", color: "bg-violet-400" },
  passages: { label: "Folder passages", color: "bg-indigo-400" },
  other: { label: "Files and formatting", color: "bg-sand-300 dark:bg-sand-600" },
}

/** How full the chat's context window is, opening onto what fills it. */
export function ContextMeter({ usage, limit }: { usage: ContextUsage; limit: number }) {
  const percent = Math.min(100, usage.used / limit * 100)
  const shown = percent < 1 ? "<1%" : `${Math.round(percent)}%`
  const share = (tokens: number) => `${Math.min(100, tokens / limit * 100)}%`
  return <Popover.Root>
    <Popover.Trigger aria-label={`Context window ${shown} used`} title="Context window"
      className="inline-flex h-9 shrink-0 items-center gap-2 rounded-md border border-slate-200 px-3 text-[12.5px] tabular-nums text-slate-600 hover:bg-slate-100 focus-visible:outline-2 focus-visible:outline-orange-500 dark:border-slate-750 dark:text-slate-300 dark:hover:bg-slate-800">
      <span aria-hidden="true" className="flex h-1.5 w-10 overflow-hidden rounded-full bg-slate-150 dark:bg-slate-750"><span className={percent > 85 ? "bg-red-500" : "bg-orange-500"} style={{ width: `${percent}%` }} /></span>
      {shown}
    </Popover.Trigger>
    <Popover.Portal>
      <Popover.Positioner side="bottom" align="end" sideOffset={6} className="isolate z-50">
        <Popover.Popup className="chat-popover w-72 p-4">
          <p className="text-[13px] font-medium">Context window</p>
          <p className="mt-0.5 text-xs text-slate-500">{number(usage.used)} of {formatContext(limit)} tokens used</p>
          <div aria-hidden="true" className="mt-3 flex h-2 overflow-hidden rounded-full bg-slate-150 dark:bg-slate-750">
            {usage.parts.map(({ part, tokens }) => <span key={part} className={PARTS[part].color} style={{ width: share(tokens) }} />)}
          </div>
          <dl className="mt-3 grid grid-cols-[minmax(0,1fr)_auto] gap-x-3 gap-y-1.5 text-xs">
            {usage.parts.map(({ part, tokens }) => <div key={part} className="contents">
              <dt className="flex items-center gap-2"><span aria-hidden="true" className={`size-2 rounded-full ${PARTS[part].color}`} />{PARTS[part].label}</dt>
              <dd className="text-right tabular-nums text-slate-500">{number(tokens)}</dd>
            </div>)}
          </dl>
          <p className="mt-3 text-[11px] leading-4 text-slate-500">The total is the engine’s count. The split is an estimate from text length.</p>
        </Popover.Popup>
      </Popover.Positioner>
    </Popover.Portal>
  </Popover.Root>
}
