import { lstat, readdir, stat } from "node:fs/promises"
import { join } from "node:path"

// Lists a folder's files. Hidden entries, installed dependencies and links are not followed: they are
// not what a person means by their notes, and a link can leave the folder or loop.

/** Entries examined at most, so choosing a home folder or a disk ends. */
export const MAX_ENTRIES = 20_000

export interface ScannedFile {
  /** Relative to the folder, with `/` separators. */
  readonly path: string
  readonly size: number
  readonly modifiedMs: number
}

export interface Scan {
  readonly files: ReadonlyArray<ScannedFile>
  /** Directories and files that could not be examined. */
  readonly unreadable: ReadonlyArray<string>
  /** Whether entries were left unexamined. */
  readonly capped: boolean
}

/** Fails as `readdir` does when the folder itself cannot be listed. */
export const scanFolder = async (folder: string): Promise<Scan> => {
  if (!(await stat(folder)).isDirectory()) throw new Error("Not a folder")
  const files: Array<ScannedFile> = []
  const unreadable: Array<string> = []
  const queue: Array<string> = [""]
  let entries = 0
  let capped = false
  for (let next = 0; next < queue.length && !capped; next++) {
    const directory = queue[next]!
    let listed
    try {
      listed = await readdir(join(folder, directory), { withFileTypes: true })
    } catch (error) {
      if (directory === "") throw error
      unreadable.push(directory)
      continue
    }
    for (const entry of listed.sort((a, b) => a.name.localeCompare(b.name))) {
      if (entry.name.startsWith(".") || entry.name === "node_modules") continue
      if (++entries > MAX_ENTRIES) {
        capped = true
        break
      }
      const path = directory === "" ? entry.name : `${directory}/${entry.name}`
      if (entry.isDirectory()) queue.push(path)
      else if (entry.isFile()) {
        try {
          const found = await lstat(join(folder, path))
          files.push({ path, size: found.size, modifiedMs: found.mtimeMs })
        } catch {
          unreadable.push(path)
        }
      }
    }
  }
  return { files, unreadable, capped }
}
