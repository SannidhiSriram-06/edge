import { useEffect, useState } from "react"
import { useAtomSet, useAtomValue, Result } from "@effect-atom/atom-react"
import { selectedSession, useAgentClient, type ApplicationPage } from "@magnitudedev/client-common"
import { Dialog, DialogContent, DialogTitle } from "./ui/dialog"
import { Input } from "./ui/input"

export const matchingCommands = <A extends { readonly label: string }>(commands: ReadonlyArray<A>, query: string): ReadonlyArray<A> => {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean)
  return commands.filter(command => words.every(word => command.label.toLowerCase().includes(word)))
}

export const paletteShortcut = (event: Pick<KeyboardEvent, "key" | "metaKey" | "ctrlKey" | "altKey" | "shiftKey">): boolean =>
  (event.metaKey || event.ctrlKey) && !event.altKey && !event.shiftKey && event.key.toLowerCase() === "k"

interface Command {
  readonly id: string
  readonly label: string
  readonly hint: string
  readonly run: () => void
}

/** Cmd+K: go to a page, start a chat or open a recent one. */
export function CommandPalette({ navigate }: { navigate: (page: ApplicationPage) => void }) {
  const [open, setOpen] = useState(false)
  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (!paletteShortcut(event)) return
      event.preventDefault()
      setOpen(value => !value)
    }
    window.addEventListener("keydown", onKeyDown)
    return () => window.removeEventListener("keydown", onKeyDown)
  }, [])
  return <Dialog open={open} onOpenChange={setOpen}>
    {open && <Palette navigate={navigate} close={() => setOpen(false)} />}
  </Dialog>
}

function Palette({ navigate, close }: { navigate: (page: ApplicationPage) => void; close: () => void }) {
  const client = useAgentClient()
  const listed = useAtomValue(client.Session.ListSessions({ offset: 0, limit: 50 })).result
  const select = useAtomSet(selectedSession)
  const [query, setQuery] = useState("")
  const [active, setActive] = useState(0)
  const page = (label: string, target: ApplicationPage): Command => ({ id: target, label, hint: "Go to", run: () => navigate(target) })
  const commands: ReadonlyArray<Command> = [
    { id: "new-chat", label: "New Chat", hint: "Action", run: () => { select(null); navigate("chat") } },
    page("Chat", "chat"),
    page("Models", "models"),
    page("Connections", "connections"),
    page("Settings", "settings"),
    page("Usage", "usage"),
    ...(Result.isSuccess(listed) ? listed.value.sessions.map((session): Command => ({
      id: session.id, label: session.title, hint: "Chat", run: () => { select(session.id); navigate("chat") },
    })) : []),
  ]
  const shown = matchingCommands(commands, query)
  const current = Math.min(active, Math.max(shown.length - 1, 0))
  const run = (command: Command | undefined) => {
    if (!command) return
    close()
    command.run()
  }
  return <DialogContent showCloseButton={false} className="top-[20vh] translate-y-0 gap-2 p-2 sm:max-w-lg">
    <DialogTitle className="sr-only">Command palette</DialogTitle>
    <Input autoFocus aria-label="Search commands" placeholder="Search commands and chats…" value={query}
      role="combobox" aria-expanded aria-controls="command-palette-list"
      aria-activedescendant={shown[current] ? `command-${shown[current].id}` : undefined}
      onChange={event => { setQuery(event.target.value); setActive(0) }}
      onKeyDown={event => {
        if (event.nativeEvent.isComposing) return
        if (event.key === "ArrowDown") { event.preventDefault(); setActive(shown.length ? (current + 1) % shown.length : 0) }
        if (event.key === "ArrowUp") { event.preventDefault(); setActive(shown.length ? (current - 1 + shown.length) % shown.length : 0) }
        if (event.key === "Enter") { event.preventDefault(); run(shown[current]) }
      }} />
    <div id="command-palette-list" role="listbox" aria-label="Commands" className="max-h-[50vh] overflow-y-auto">
      {shown.map((command, index) => <button key={command.id} id={`command-${command.id}`} type="button" role="option" tabIndex={-1}
        aria-selected={index === current} ref={index === current ? element => element?.scrollIntoView({ block: "nearest" }) : undefined}
        onMouseMove={() => setActive(index)} onClick={() => run(command)}
        className="flex w-full items-center justify-between gap-3 rounded-md px-2.5 py-1.5 text-left aria-selected:bg-slate-100 dark:aria-selected:bg-slate-800">
        <span className="min-w-0 truncate">{command.label}</span>
        <span className="shrink-0 text-xs text-slate-500">{command.hint}</span>
      </button>)}
      {shown.length === 0 && <p className="px-2.5 py-1.5 text-slate-500">No matches.</p>}
    </div>
  </DialogContent>
}
