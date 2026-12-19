import { shortcut } from "../lib/shortcut"
import { Dialog, DialogContent, DialogTitle } from "./ui/dialog"

const SHORTCUTS = [
  ["Command palette", shortcut("K")],
  ["Models", shortcut("1")],
  ["Connections", shortcut("2")],
  ["Chat", shortcut("3")],
  ["Search chats", shortcut("F")],
  ["Stop the loaded model", shortcut(".")],
  ["Send a message", "Enter"],
  ["New line", "⇧ Enter"],
  ["This list", "?"],
] as const

export function ShortcutSheet({ open, onOpenChange }: { open: boolean; onOpenChange: (open: boolean) => void }) {
  return <Dialog open={open} onOpenChange={onOpenChange}>
    <DialogContent className="max-w-sm">
      <DialogTitle className="font-serif text-[28px] font-normal">Keyboard shortcuts</DialogTitle>
      <dl className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-x-6 gap-y-2.5 text-[13.5px]">
        {SHORTCUTS.map(([label, keys]) => <div key={label} className="contents">
          <dt>{label}</dt>
          <dd className="justify-self-end rounded-[9px] border border-slate-200 bg-card px-2 py-0.5 font-mono text-[11.5px] dark:border-slate-750">{keys}</dd>
        </div>)}
      </dl>
    </DialogContent>
  </Dialog>
}
