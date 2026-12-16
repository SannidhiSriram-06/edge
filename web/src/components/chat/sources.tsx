import { useState } from "react"
import { Option } from "effect"
import type { ChatMessage, MessageSources, SourcePassage } from "@magnitudedev/sdk"
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "../ui/dialog"
import { CopyText } from "./shared"
import { citedNumbers } from "./citations"

export const folderName = (folder: string) => folder.split(/[\\/]/).filter((part) => part !== "").at(-1) ?? folder

const fileName = (path: string) => path.slice(path.lastIndexOf("/") + 1)

export interface CitedPassage extends SourcePassage {
  readonly folder: string
}

/** What a response can cite: the passages found for its message, and every one shown before. */
export interface ResponseSources {
  readonly asked: Option.Option<MessageSources>
  readonly known: ReadonlyMap<number, CitedPassage>
}

/** Each response's sources, by its place in the transcript; absent where nothing was ever searched. */
export const responseSources = (messages: ReadonlyArray<ChatMessage>): ReadonlyMap<number, ResponseSources> => {
  const found = new Map<number, ResponseSources>()
  let asked = Option.none<MessageSources>()
  let known: ReadonlyMap<number, CitedPassage> = new Map()
  messages.forEach((message, index) => {
    if (message._tag === "user") {
      asked = message.sources
      if (Option.isSome(asked)) {
        const { folder, passages } = asked.value
        known = new Map([...known, ...passages.map((passage) => [passage.number, { ...passage, folder }] as const)])
      }
    } else if (Option.isSome(asked) || known.size > 0) {
      found.set(index, { asked, known })
    }
  })
  return found
}

const where = ({ locator }: SourcePassage) =>
  locator._tag === "page"
    ? `page ${locator.page}`
    : locator.start === locator.end
    ? `line ${locator.start}`
    : `lines ${locator.start}–${locator.end}`

const skipReasons = {
  unreadable: "could not be read",
  too_large: "too large",
  not_text: "not text or PDF",
  no_text_layer: "scanned, with no text",
  limit: "over the folder limit",
} as const

/** A response's sources: the passages given for its message, and earlier ones it cites. */
export function ResponseSourceList({
  sources,
  text,
  onOpen,
}: {
  sources: ResponseSources
  text: string
  onOpen: (number: number) => void
}) {
  const asked = Option.getOrUndefined(sources.asked)
  const numbers = new Set([
    ...(asked?.passages.map((passage) => passage.number) ?? []),
    ...[...citedNumbers(text)].filter((number) => sources.known.has(number)),
  ])
  const passages = [...numbers].sort((a, b) => a - b).flatMap((number) => sources.known.get(number) ?? [])
  if (asked === undefined && passages.length === 0) return null
  return (
    <section aria-label="Sources" className="mt-4 text-xs text-slate-500 dark:text-slate-400">
      {asked && (
        <p className="mb-1.5">
          {asked.passages.length === 0 ? "No passage matched in " : "Sources from "}
          <span title={asked.folder}>{folderName(asked.folder)}</span>
          {` · ${asked.files} ${asked.files === 1 ? "file" : "files"} searched`}
        </p>
      )}
      <div className="flex flex-wrap gap-1.5">
        {passages.map((passage) => (
          <span key={passage.number} className="chat-chip">
            <button type="button" className="chat-chip-open" title={`${passage.path}, ${where(passage)}`} onClick={() => onOpen(passage.number)}>
              <span className="shrink-0 tabular-nums">{passage.number}</span>
              <span className="truncate">{fileName(passage.path)}</span>
            </button>
          </span>
        ))}
      </div>
      {asked && asked.skippedCount > 0 && (
        <details className="mt-1.5">
          <summary className="cursor-pointer">
            {asked.skippedCount} {asked.skippedCount === 1 ? "file was" : "files were"} not searched
          </summary>
          <ul className="mt-1 space-y-0.5 pl-4">
            {asked.skipped.map((file) => (
              <li key={file.path} className="break-all">{file.path}: {skipReasons[file.reason]}</li>
            ))}
            {asked.skippedCount > asked.skipped.length && <li>and more</li>}
          </ul>
        </details>
      )}
    </section>
  )
}

/** One cited passage, as the model was given it. */
export function PassageDialog({
  passage,
  onClose,
  notify,
}: {
  passage: CitedPassage
  onClose: () => void
  notify: (text: string) => void
}) {
  return (
    <Dialog open onOpenChange={(open) => { if (!open) onClose() }}>
      <DialogContent className="flex max-h-[80vh] flex-col sm:max-w-2xl">
        <DialogHeader className="min-w-0 pr-8">
          <DialogTitle className="truncate">{passage.path}</DialogTitle>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Source {passage.number} · {where(passage)} · <span className="break-all">{passage.folder}</span>
          </p>
        </DialogHeader>
        <div className="min-h-0 flex-1 overflow-auto rounded-md border border-slate-200 bg-slate-50 p-3 dark:border-slate-750 dark:bg-slate-900">
          <pre className="whitespace-pre-wrap break-words font-mono text-xs leading-5 text-slate-800 dark:text-slate-200">{passage.text}</pre>
        </div>
        <div className="flex justify-end">
          <CopyText text={passage.text} label="Copy passage" notify={notify} />
        </div>
      </DialogContent>
    </Dialog>
  )
}

/** The passage the reader opened from an answer, if any. */
export const useOpenPassage = (sources: ResponseSources | undefined) => {
  const [open, setOpen] = useState<number | null>(null)
  return {
    passage: open === null ? undefined : sources?.known.get(open),
    open: setOpen,
    close: () => setOpen(null),
  }
}
