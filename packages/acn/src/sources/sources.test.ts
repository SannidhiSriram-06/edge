import { mkdtemp, mkdir, rm, symlink, utimes, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { Effect } from "effect"
import { afterEach, beforeEach, describe, expect, it } from "vitest"
import { BunSqliteDriverLayer } from "@magnitudedev/storage/sqlite/bun"
import { makeMinimalPdf } from "../chat/pdf.test-support"
import { linePassages, PASSAGE_CHARS } from "./passages"
import { Sources, SourcesLive, type Sources as SourcesService } from "./index"

let folder: string
beforeEach(async () => { folder = await mkdtemp(join(tmpdir(), "edge-sources-")) })
afterEach(async () => { await rm(folder, { recursive: true, force: true }) })

const file = async (path: string, content: string | Uint8Array) => {
  await mkdir(join(folder, path, ".."), { recursive: true })
  await writeFile(join(folder, path), content)
}

const run = <A>(body: (sources: SourcesService) => Effect.Effect<A, unknown>) =>
  Effect.runPromise(Effect.scoped(Effect.flatMap(Sources, body).pipe(
    Effect.provide(SourcesLive),
    Effect.provide(BunSqliteDriverLayer),
  )))

const search = (query: string) => run((sources) => sources.search(folder, query))

describe("linePassages", () => {
  it("covers every line once, in order, with its line numbers", () => {
    const text = Array.from({ length: 200 }, (_, i) => `line ${i + 1} ${"x".repeat(40)}`).join("\n")
    const passages = linePassages(text)
    expect(passages.length).toBeGreaterThan(1)
    expect(passages.map((p) => p.text).join("\n")).toBe(text)
    expect(passages[0]!.start).toBe(1)
    expect(passages.at(-1)!.end).toBe(200)
    for (const [i, passage] of passages.entries()) {
      expect(passage.text.length).toBeLessThanOrEqual(PASSAGE_CHARS)
      if (i > 0) expect(passage.start).toBe(passages[i - 1]!.end + 1)
    }
  })

  it("splits a line longer than a passage, keeping its line number", () => {
    const passages = linePassages("y".repeat(PASSAGE_CHARS * 2 + 5))
    expect(passages).toHaveLength(3)
    expect(passages.every((p) => p.start === 1 && p.end === 1)).toBe(true)
  })

  it("has no passage for blank text", () => {
    expect(linePassages("\n \n")).toEqual([])
  })
})

describe("Sources.search", () => {
  it("ranks the passage about the question first and says where it is", async () => {
    await file("garden.md", "Tomatoes want six hours of sun.\nWater them in the morning.")
    await file("work/meeting.md", "# Budget meeting\nThe marketing budget was cut by ten percent.")
    const found = await search("What happened to the marketing budgets?")
    expect(found.passages[0]).toEqual({
      path: "work/meeting.md",
      locator: { _tag: "lines", start: 1, end: 2 },
      text: "# Budget meeting\nThe marketing budget was cut by ten percent.",
    })
    expect(found.passages.map((p) => p.path)).not.toContain("garden.md")
    expect(found.files).toBe(2)
  })

  it("matches a file by its name", async () => {
    await file("passport-renewal.txt", "Bring two photos.")
    await file("other.txt", "Nothing here.")
    expect((await search("passport")).passages[0]!.path).toBe("passport-renewal.txt")
  })

  it("gives the openings of the newest files when nothing matches", async () => {
    await file("old.md", "alpha")
    await file("new.md", "beta")
    await utimes(join(folder, "old.md"), new Date(1000), new Date(1000))
    const found = await search("summarize this")
    expect(found.passages.map((p) => p.path)).toEqual(["new.md", "old.md"])
  })

  it("sees files changed, added and removed since the last search", async () => {
    await file("a.md", "the password is apple")
    await file("b.md", "bananas are yellow")
    await run((sources) => Effect.gen(function* () {
      yield* sources.search(folder, "password")
      yield* Effect.promise(async () => {
        await file("a.md", "the password is now cherry")
        await rm(join(folder, "b.md"))
        await file("c.md", "a new password note")
      })
      const found = yield* sources.search(folder, "password")
      expect(found.passages.map((p) => p.text).sort()).toEqual(["a new password note", "the password is now cherry"])
      expect(found.files).toBe(2)
    }))
  })

  it("skips hidden files, node_modules and links, and reports what it cannot read", async () => {
    await file("notes.md", "secret recipe")
    await file(".env", "secret key")
    await file("node_modules/pkg/readme.md", "secret")
    await file("photo.bin", new Uint8Array([0, 1, 2, 0]))
    await symlink(join(folder, "notes.md"), join(folder, "link.md"))
    const found = await search("secret")
    expect(found.passages.map((p) => p.path)).toEqual(["notes.md"])
    expect(found.files).toBe(1)
    expect(found.skipped).toEqual([{ path: "photo.bin", reason: "not_text" }])
    expect(found.skippedCount).toBe(1)
  })

  it("finds a PDF passage by page, and reports a scanned PDF", async () => {
    await file("manual.pdf", makeMinimalPdf(["Unpack the box", "Reset with the blue button"]))
    await file("scan.pdf", makeMinimalPdf([""]))
    const found = await search("how do I reset it")
    expect(found.passages).toEqual([{ path: "manual.pdf", locator: { _tag: "page", page: 2 }, text: "Reset with the blue button" }])
    expect(found.skipped).toEqual([{ path: "scan.pdf", reason: "no_text_layer" }])
  })

  it("keeps folders apart", async () => {
    await file("one/a.md", "kiwi")
    await file("two/b.md", "kiwi")
    await run((sources) => Effect.gen(function* () {
      yield* sources.search(join(folder, "one"), "kiwi")
      const found = yield* sources.search(join(folder, "two"), "kiwi")
      expect(found.passages.map((p) => p.path)).toEqual(["b.md"])
    }))
  })

  it("treats search syntax in a question as words", async () => {
    await file("a.md", "quotes and stars")
    expect((await search('"quotes" AND (stars* OR -NEAR:x^')).passages).toHaveLength(1)
  })

  it("refuses a folder that does not exist or holds nothing readable", async () => {
    await expect(run((sources) => sources.search(join(folder, "missing"), "x"))).rejects.toThrow()
    await expect(search("x")).rejects.toThrow()
  })
})
