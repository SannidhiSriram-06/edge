import { shortcut } from "../lib/shortcut"
import { useEffect, useMemo, useRef, useState } from "react"
import { Result } from "@effect-atom/atom-react"
import { Option } from "effect"
import { formatLocalModelDisplayName, useLocalModelMutations, useLocalModels, activeLocalModel, type ApplicationPage } from "@magnitudedev/client-common"
import { Dialog, DialogContent, DialogTitle } from "./ui/dialog"

interface PaletteAction {
  readonly id: string
  readonly label: string
  readonly hint?: string
  readonly run: () => void
}

/** Whether a key press is the platform shortcut for `key` with no other modifier. */
const isShortcut = (event: KeyboardEvent, key: string) => (event.metaKey || event.ctrlKey) && !event.altKey && !event.shiftKey && event.key === key

/** One list of the actions the app already has: go to a page, load or stop a model, open settings. */
export function CommandPalette({ open, onOpenChange, navigate }: { open: boolean; onOpenChange: (open: boolean) => void; navigate: (page: ApplicationPage) => void }) {
  const models = useLocalModels()
  const { load, stop } = useLocalModelMutations()
  const [query, setQuery] = useState("")
  const [selected, setSelected] = useState(0)
  const list = useRef<HTMLUListElement>(null)
  const close = () => { onOpenChange(false); setQuery(""); setSelected(0) }
  const actions = useMemo<readonly PaletteAction[]>(() => {
    const go = (id: string, label: string, page: ApplicationPage, hint?: string): PaletteAction => ({ id, label, ...(hint ? { hint } : {}), run: () => navigate(page) })
    const state = Result.isSuccess(models) ? models.value : null
    const running = state !== null && Option.isSome(activeLocalModel(state))
    const installed = state === null ? [] : state.models.filter(model => model.acquisitionState._tag === "Installed")
    return [
      go("models", "Go to Models", "models", shortcut("1")),
      go("connections", "Go to Connections", "connections", shortcut("2")),
      go("chat", "Go to Chat", "chat", shortcut("3")),
      go("settings", "Open Settings", "settings", shortcut(",")),
      ...(running ? [{ id: "stop", label: "Stop the loaded model", hint: shortcut("."), run: () => stop() }] : []),
      ...installed.map(model => ({ id: `load-${String(model.modelId)}`, label: `Load ${formatLocalModelDisplayName(model)}`, run: () => load(model.modelId) })),
    ]
  }, [models, navigate, load, stop])
  const shown = actions.filter(action => action.label.toLowerCase().includes(query.trim().toLowerCase()))
  const choose = (action: PaletteAction | undefined) => { if (action) { close(); action.run() } }
  useEffect(() => { setSelected(0) }, [query])
  useEffect(() => { list.current?.children[selected]?.scrollIntoView({ block: "nearest" }) }, [selected])
  return <Dialog open={open} onOpenChange={next => { if (next) onOpenChange(true); else close() }}>
    <DialogContent showCloseButton={false} className="top-[20%] max-w-md translate-y-0 gap-0 p-0 sm:max-w-md">
      <DialogTitle className="sr-only">Command palette</DialogTitle>
      <input autoFocus aria-label="Search actions" placeholder="Type a command…" value={query} onChange={event => setQuery(event.target.value)}
        onKeyDown={event => {
          if (event.key === "ArrowDown") { event.preventDefault(); setSelected(index => Math.min(index + 1, shown.length - 1)) }
          else if (event.key === "ArrowUp") { event.preventDefault(); setSelected(index => Math.max(index - 1, 0)) }
          else if (event.key === "Enter") { event.preventDefault(); choose(shown[selected]) }
        }}
        className="h-12 w-full border-b border-slate-200 bg-transparent px-4 text-[13px] outline-none placeholder:text-slate-500 dark:border-slate-700" />
      <ul ref={list} role="listbox" aria-label="Actions" className="max-h-72 overflow-y-auto p-1">
        {shown.length === 0 && <li className="px-3 py-2 text-[13px] text-slate-500">Nothing matches.</li>}
        {shown.map((action, index) => <li key={action.id} role="option" aria-selected={index === selected}>
          <button type="button" tabIndex={-1} onMouseMove={() => setSelected(index)} onClick={() => choose(action)}
            className={`flex w-full items-center justify-between gap-3 rounded-sm px-3 py-2 text-left text-[13px] ${index === selected ? "bg-slate-150 dark:bg-slate-800" : ""}`}>
            <span className="truncate">{action.label}</span>
            {action.hint && <span className="shrink-0 font-mono text-[11px] text-slate-500 dark:text-slate-400">{action.hint}</span>}
          </button>
        </li>)}
      </ul>
    </DialogContent>
  </Dialog>
}

/** Opens the palette on ⌘K, the shortcut list on ?, and runs the page shortcuts: ⌘1, ⌘2 and ⌘3 go to a page, ⌘. stops the loaded model. */
export function usePaletteShortcuts({ toggle, navigate, stop, help }: { toggle: () => void; navigate: (page: ApplicationPage) => void; stop: () => void; help: () => void }) {
  useEffect(() => {
    const listener = (event: KeyboardEvent) => {
      const typing = event.target instanceof HTMLElement && event.target.closest("input, textarea, select, [contenteditable]") !== null
      if (event.key === "?" && !typing && !event.metaKey && !event.ctrlKey && !event.altKey) { event.preventDefault(); help() }
      else if (isShortcut(event, "k")) { event.preventDefault(); toggle() }
      else if (isShortcut(event, "1")) { event.preventDefault(); navigate("models") }
      else if (isShortcut(event, "2")) { event.preventDefault(); navigate("connections") }
      else if (isShortcut(event, "3")) { event.preventDefault(); navigate("chat") }
      else if (isShortcut(event, ".")) { event.preventDefault(); stop() }
    }
    window.addEventListener("keydown", listener)
    return () => window.removeEventListener("keydown", listener)
  }, [toggle, navigate, stop, help])
}
