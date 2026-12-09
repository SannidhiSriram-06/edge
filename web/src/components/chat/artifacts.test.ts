import { expect, it } from "vitest"
import { artifactFileName, artifactOf, canPreview, opensInPanel, previewDocument, svgSource } from "./artifacts"

const lines = (count: number) => Array.from({ length: count }, (_, i) => `line ${i}`).join("\n")

it("classifies a block by its language, ignoring case and spaces", () => {
  expect(artifactOf("<p>hi</p>", "HTML").kind).toBe("html")
  expect(artifactOf("<p>hi</p>", " htm ").kind).toBe("html")
  expect(artifactOf("<svg></svg>", "svg").kind).toBe("svg")
  expect(artifactOf("# Title", "md").kind).toBe("markdown")
  expect(artifactOf("print(1)", "python").kind).toBe("code")
  expect(artifactOf("print(1)", "").kind).toBe("code")
})

it("treats an xml block that is an svg as an svg, and any other xml as code", () => {
  expect(artifactOf("  <svg viewBox='0 0 1 1'/>", "xml").kind).toBe("svg")
  expect(artifactOf("<note/>", "xml").kind).toBe("code")
})

it("opens previewable blocks at any length, and plain code only from twelve lines", () => {
  expect(opensInPanel(artifactOf("<p>x</p>", "html"))).toBe(true)
  expect(opensInPanel(artifactOf("# x", "markdown"))).toBe(true)
  expect(opensInPanel(artifactOf(lines(11), "python"))).toBe(false)
  expect(opensInPanel(artifactOf(lines(12), "python"))).toBe(true)
})

it("previews html, svg and markdown but not plain code", () => {
  expect(canPreview(artifactOf("x", "html"))).toBe(true)
  expect(canPreview(artifactOf("x", "svg"))).toBe(true)
  expect(canPreview(artifactOf("x", "markdown"))).toBe(true)
  expect(canPreview(artifactOf("x", "rust"))).toBe(false)
})

it("names a saved file by its language's usual extension, else plain text", () => {
  expect(artifactFileName(artifactOf("x", "python"))).toBe("edge-snippet.py")
  expect(artifactFileName(artifactOf("x", "TypeScript"))).toBe("edge-snippet.ts")
  expect(artifactFileName(artifactOf("x", "html"))).toBe("edge-snippet.html")
  expect(artifactFileName(artifactOf("x", "brainfuck"))).toBe("edge-snippet.txt")
  expect(artifactFileName(artifactOf("x", ""))).toBe("edge-snippet.txt")
})

it("runs a previewed page under a policy that forbids every network request", () => {
  const doc = previewDocument("<h1>hi</h1><script>fetch('https://example.com')</script>")
  expect(doc.startsWith("<meta http-equiv=\"Content-Security-Policy\"")).toBe(true)
  expect(doc).toContain("default-src 'none'")
  expect(doc).not.toMatch(/connect-src|img-src https?:|script-src[^;"]*https?:/)
  expect(doc).toContain("<h1>hi</h1>")
})

it("hands an svg over as an image source, with its markup encoded", () => {
  const src = svgSource("<svg onload=\"alert(1)\"></svg>")
  expect(src.startsWith("data:image/svg+xml;charset=utf-8,")).toBe(true)
  expect(src).not.toContain("<")
})
