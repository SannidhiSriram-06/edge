/** A passage holds at most this many characters: several fit in a small model's context. */
export const PASSAGE_CHARS = 1200

export interface LinePassage {
  readonly start: number
  readonly end: number
  readonly text: string
}

const pieces = (line: string): ReadonlyArray<string> => {
  if (line.length <= PASSAGE_CHARS) return [line]
  const out: Array<string> = []
  for (let at = 0; at < line.length; at += PASSAGE_CHARS) out.push(line.slice(at, at + PASSAGE_CHARS).toWellFormed())
  return out
}

/**
 * A text's passages: runs of whole lines, numbered from 1, each ending at the last blank line or
 * before the last heading in its second half when it has one. Blank passages are left out.
 */
export const linePassages = (text: string): ReadonlyArray<LinePassage> => {
  const lines = text.split("\n").flatMap((line, index) => pieces(line).map((piece) => ({ piece, number: index + 1 })))
  const passages: Array<LinePassage> = []
  let from = 0
  while (from < lines.length) {
    let to = from
    let size = 0
    let boundary = 0
    while (to < lines.length && size + lines[to]!.piece.length + (to > from ? 1 : 0) <= PASSAGE_CHARS) {
      const line = lines[to]!.piece
      size += line.length + (to > from ? 1 : 0)
      if (size > PASSAGE_CHARS / 2) {
        if (line.trim() === "") boundary = to + 1
        else if (to > from && /^#{1,6} /.test(line)) boundary = to
      }
      to += 1
    }
    const end = to < lines.length && boundary > from ? boundary : to
    const body = lines.slice(from, end).map((line) => line.piece).join("\n")
    if (body.trim() !== "") passages.push({ start: lines[from]!.number, end: lines[end - 1]!.number, text: body })
    from = end
  }
  return passages
}
