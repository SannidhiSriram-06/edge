import { isUtf8 } from "node:buffer"
import { readFile } from "node:fs/promises"
import { basename, isAbsolute, join, resolve } from "node:path"
import { Context, Effect, Layer } from "effect"
import {
  ChatAttachmentRejected,
  MAX_FILE_UPLOAD_BYTES,
  type PassageLocator,
  type SkippedFile,
  type SourcePassage,
} from "@magnitudedev/acn-protocol"
import { SqliteDriver, type SqliteConnection } from "@magnitudedev/storage/sqlite"
import { extractPdfText } from "../chat/attachments"
import { linePassages } from "./passages"
import { type Scan, type ScannedFile, scanFolder } from "./scan"

// Searches a folder's files by the words of a question. The index is in memory: it is rebuilt from
// the files when the service restarts, so no copy of them outlives the chats that quote them.

export const PASSAGES_PER_SEARCH = 6
const MAX_FILES = 2_000
const MAX_TEXT_BYTES = 2 * 1024 * 1024
/** Characters indexed per folder, which bounds the index's memory. */
const MAX_FOLDER_CHARS = 20_000_000
const MAX_SKIPPED_LISTED = 20
const MAX_TERMS = 32

export type FoundPassage = Omit<SourcePassage, "number">

export interface Found {
  readonly passages: ReadonlyArray<FoundPassage>
  readonly files: number
  readonly skippedCount: number
  readonly skipped: ReadonlyArray<SkippedFile>
}

export interface Sources {
  readonly search: (folder: string, query: string) => Effect.Effect<Found, ChatAttachmentRejected>
}
export const Sources = Context.GenericTag<Sources>("@magnitudedev/acn/Sources")

type Skip = SkippedFile["reason"]
type Read =
  | { readonly _tag: "read"; readonly passages: ReadonlyArray<{ readonly locator: PassageLocator; readonly text: string }> }
  | { readonly _tag: "skipped"; readonly reason: Skip }

interface Indexed {
  readonly stamp: string
  readonly modifiedMs: number
  readonly chars: number
  readonly skipped: Skip | undefined
}

// Words too common to tell passages apart.
const STOPWORDS = new Set(
  ("a about after all also am an and any are as at be been but by can could did do does for from had has have he her " +
    "his how i if in into is it its just me more most my no not of on one or our out over say said she should so some " +
    "than that the their them then there these they this to up us was we were what when where which who why will with " +
    "would you your tell please").split(" "),
)

/** The question as a full-text query: any of its words, each quoted so none reads as query syntax. */
const matching = (question: string) =>
  [...new Set(question.toLowerCase().match(/[\p{L}\p{N}]+/gu) ?? [])]
    .filter((word) => word.length > 1 && !STOPWORDS.has(word))
    .slice(0, MAX_TERMS)
    .map((word) => `"${word}"`)
    .join(" OR ")

const skipped = (reason: Skip): Read => ({ _tag: "skipped", reason })

const readPdf = (bytes: Uint8Array, name: string): Effect.Effect<Read> =>
  extractPdfText(bytes, name, MAX_FOLDER_CHARS).pipe(
    Effect.map((pdf): Read => pdf.allBlank
      ? skipped("no_text_layer")
      : {
          _tag: "read",
          passages: pdf.pages.flatMap((page, index) =>
            linePassages(page.toWellFormed()).map(({ text }) => ({ locator: { _tag: "page", page: index + 1 } as const, text }))),
        }),
    Effect.catchAll(() => Effect.succeed(skipped("unreadable"))),
  )

const readPassages = (folder: string, file: ScannedFile): Effect.Effect<Read> => {
  const pdf = file.path.toLowerCase().endsWith(".pdf")
  if (file.size > (pdf ? MAX_FILE_UPLOAD_BYTES : MAX_TEXT_BYTES)) return Effect.succeed(skipped("too_large"))
  return Effect.tryPromise(() => readFile(join(folder, file.path))).pipe(
    Effect.flatMap((bytes): Effect.Effect<Read> => {
      if (pdf) return readPdf(bytes, file.path)
      if (bytes.includes(0) || !isUtf8(bytes)) return Effect.succeed(skipped("not_text"))
      return Effect.succeed({
        _tag: "read",
        passages: linePassages(new TextDecoder().decode(bytes)).map(({ start, end, text }) =>
          ({ locator: { _tag: "lines", start, end } as const, text })),
      })
    }),
    Effect.catchAll(() => Effect.succeed(skipped("unreadable"))),
  )
}

interface Row {
  readonly path: string
  readonly locator: string
  readonly text: string
}

const passageOf = (row: Row): FoundPassage => ({
  path: row.path,
  locator: JSON.parse(row.locator) as PassageLocator,
  text: row.text,
})

/** Brings the folder's rows up to date with its files. */
const refresh = (db: SqliteConnection, folder: string, known: Map<string, Indexed>, scan: Scan) => Effect.gen(function* () {
  const forget = (path: string) => Effect.zipRight(
    db.execute("DELETE FROM passages WHERE folder = ? AND path = ?", [folder, path]),
    Effect.sync(() => { known.delete(path) }),
  )
  const present = new Set(scan.files.map((file) => file.path))
  for (const path of [...known.keys()]) {
    if (!present.has(path)) yield* forget(path)
  }
  const stampOf = (file: ScannedFile) => `${file.size}:${file.modifiedMs}`
  const changed = scan.files.filter((file) => known.get(file.path)?.stamp !== stampOf(file))
  for (const file of changed) yield* forget(file.path)
  let count = 0
  let chars = 0
  for (const entry of known.values()) {
    if (entry.skipped !== undefined) continue
    count += 1
    chars += entry.chars
  }
  /** Files left out for the folder's limits, which are not remembered: room may open later. */
  const left: Array<string> = []
  for (const file of changed) {
    if (count >= MAX_FILES || chars >= MAX_FOLDER_CHARS) {
      left.push(file.path)
      continue
    }
    const read = yield* readPassages(folder, file)
    let size = 0
    if (read._tag === "read") {
      for (const passage of read.passages) {
        size += passage.text.length
        yield* db.execute("INSERT INTO passages (folder, path, text, locator) VALUES (?, ?, ?, ?)", [
          folder, file.path, passage.text, JSON.stringify(passage.locator),
        ])
      }
      count += 1
      chars += size
    }
    known.set(file.path, {
      stamp: stampOf(file),
      modifiedMs: file.modifiedMs,
      chars: size,
      skipped: read._tag === "skipped" ? read.reason : undefined,
    })
  }
  return left
})

export const SourcesLive = Layer.scoped(
  Sources,
  Effect.gen(function* () {
    const driver = yield* SqliteDriver
    const db = yield* driver.open(":memory:", { create: true }).pipe(Effect.orDie)
    yield* db.execute(
      "CREATE VIRTUAL TABLE passages USING fts5(folder UNINDEXED, path, text, locator UNINDEXED, tokenize = 'porter unicode61')",
    ).pipe(Effect.orDie)
    const folders = new Map<string, Map<string, Indexed>>()
    const lock = yield* Effect.makeSemaphore(1)

    const rows = (sql: string, bindings: ReadonlyArray<string | number>) =>
      db.query(sql, bindings) as Effect.Effect<ReadonlyArray<Row>, Effect.Effect.Error<ReturnType<SqliteConnection["query"]>>>

    const search = (chosen: string, question: string) => Effect.gen(function* () {
      const reject = (detail: string) => new ChatAttachmentRejected({ detail })
      if (!isAbsolute(chosen)) return yield* reject("Choose the folder again: its full path is needed.")
      const folder = resolve(chosen)
      const name = basename(folder) || folder
      const scan = yield* Effect.tryPromise({
        try: () => scanFolder(folder),
        catch: () => reject(`Edge can’t open the folder ${name}. Check that it still exists and can be read.`),
      })
      const known = folders.get(folder) ?? new Map<string, Indexed>()
      folders.set(folder, known)
      const left = yield* refresh(db, folder, known, scan).pipe(Effect.orDie)

      const searched = [...known].filter(([, entry]) => entry.skipped === undefined)
      if (searched.length === 0) return yield* reject(`${name} has no text or PDF files Edge can read.`)

      const terms = matching(question)
      let found = terms === ""
        ? []
        : yield* rows(
            "SELECT path, locator, text FROM passages WHERE passages MATCH ? AND folder = ? ORDER BY bm25(passages, 0.0, 2.0, 1.0, 0.0) LIMIT ?",
            [terms, folder, PASSAGES_PER_SEARCH],
          ).pipe(Effect.orDie)
      // A question naming nothing in the files, such as a request to summarize them, gets the
      // openings of the most recently changed ones.
      if (found.length === 0) {
        const newest = searched.sort(([, a], [, b]) => b.modifiedMs - a.modifiedMs).slice(0, PASSAGES_PER_SEARCH)
        found = (yield* Effect.forEach(newest, ([path]) =>
          rows("SELECT path, locator, text FROM passages WHERE folder = ? AND path = ? ORDER BY rowid LIMIT 1", [folder, path]),
        ).pipe(Effect.orDie)).flat()
      }

      const skippedFiles: ReadonlyArray<SkippedFile> = [
        ...[...known].flatMap(([path, entry]) => entry.skipped === undefined ? [] : [{ path, reason: entry.skipped }]),
        ...scan.unreadable.map((path) => ({ path, reason: "unreadable" as const })),
        ...left.map((path) => ({ path, reason: "limit" as const })),
      ]
      return {
        passages: found.map(passageOf),
        files: searched.length,
        // Entries past the scan's cap are not counted one by one: one stands for them.
        skippedCount: skippedFiles.length + (scan.capped ? 1 : 0),
        skipped: skippedFiles.slice(0, MAX_SKIPPED_LISTED),
      }
    })

    return { search: (folder, question) => lock.withPermits(1)(search(folder, question)) }
  }),
)
