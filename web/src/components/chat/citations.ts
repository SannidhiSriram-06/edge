import type { Element, ElementContent, Root } from "hast"

// Turns the `[n]` an answer cites a passage with into a link to it, outside code and other links.

export const CITATION_HREF = "#source-"

// One number, or a list in one pair of brackets, as models write them.
const CITATION = /\[(\d+(?:\s*,\s*\d+)*)\]/g

const link = (number: number): Element => ({
  type: "element",
  tagName: "a",
  properties: { href: `${CITATION_HREF}${number}` },
  children: [{ type: "text", value: `[${number}]` }],
})

/** The text with each citation of a known passage as a link; other brackets stay as written. */
export const citedParts = (value: string, known: ReadonlySet<number>): ReadonlyArray<ElementContent> => {
  const parts: Array<ElementContent> = []
  let from = 0
  for (const match of value.matchAll(CITATION)) {
    const numbers = match[1]!.split(",").map(Number)
    if (!numbers.every((number) => known.has(number))) continue
    if (match.index > from) parts.push({ type: "text", value: value.slice(from, match.index) })
    parts.push(...numbers.map(link))
    from = match.index + match[0].length
  }
  if (from < value.length) parts.push({ type: "text", value: value.slice(from) })
  return parts
}

const rewrite = (node: Root | Element, known: ReadonlySet<number>): void => {
  const children: Array<Root["children"][number]> = node.children
  node.children = children.flatMap((child): ReadonlyArray<Root["children"][number]> => {
    if (child.type === "text") return citedParts(child.value, known)
    if (child.type === "element" && !["a", "code", "pre"].includes(child.tagName)) rewrite(child, known)
    return [child]
  }) as Array<ElementContent>
}

export const rehypeCitations = (known: ReadonlySet<number>) => () => (tree: Root) => rewrite(tree, known)

/** The passage numbers an answer's text cites. */
export const citedNumbers = (text: string): ReadonlySet<number> =>
  new Set([...text.matchAll(CITATION)].flatMap((match) => match[1]!.split(",").map(Number)))
