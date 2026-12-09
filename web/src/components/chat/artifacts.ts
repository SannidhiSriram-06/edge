/**
 * What the chat's side panel can show: a code block a reply wrote, with how to preview it and what to call the file
 * if it is saved. Pure, so the rules are tested without a browser.
 */

export type ArtifactKind = "html" | "svg" | "markdown" | "code"

export interface Artifact {
  readonly code: string
  /** The fence's language, lower-cased, or "" when it named none. */
  readonly language: string
  readonly kind: ArtifactKind
}

const markdownLanguages = new Set(["markdown", "md"])
const htmlLanguages = new Set(["html", "htm"])

/** A code block of this many lines is worth a panel even when it cannot be previewed. */
export const PANEL_MIN_LINES = 12

export const artifactOf = (code: string, language: string): Artifact => {
  const lower = language.trim().toLowerCase()
  const kind: ArtifactKind = htmlLanguages.has(lower)
    ? "html"
    : lower === "svg" || (lower === "xml" && /^\s*<svg[\s>]/i.test(code))
    ? "svg"
    : markdownLanguages.has(lower)
    ? "markdown"
    : "code"
  return { code, language: lower, kind }
}

/** Only a block that can be previewed, or is long enough to read better beside the chat, gets an Open button. */
export const opensInPanel = ({ code, kind }: Artifact): boolean =>
  kind !== "code" || code.split("\n").length >= PANEL_MIN_LINES

export const canPreview = ({ kind }: Artifact): boolean => kind !== "code"

const extensions: Readonly<Record<string, string>> = {
  html: "html", htm: "html", svg: "svg", markdown: "md", md: "md", css: "css", json: "json", yaml: "yaml", yml: "yml",
  javascript: "js", js: "js", jsx: "jsx", typescript: "ts", ts: "ts", tsx: "tsx", python: "py", py: "py",
  rust: "rs", rs: "rs", go: "go", java: "java", c: "c", cpp: "cpp", "c++": "cpp", csharp: "cs", cs: "cs",
  swift: "swift", kotlin: "kt", ruby: "rb", php: "php", sql: "sql", bash: "sh", sh: "sh", shell: "sh", zsh: "sh",
  toml: "toml", xml: "xml", text: "txt", txt: "txt",
}

/** The file name a saved block gets: its language's usual extension, else plain text. */
export const artifactFileName = ({ language }: Artifact): string => `edge-snippet.${extensions[language] ?? "txt"}`

/**
 * The document a previewed HTML block runs as. The frame is sandboxed without same-origin access, and this policy lets
 * the page run its own script and style but forbids every network request, so a model's page cannot send anything out.
 */
export const previewDocument = (html: string): string =>
  `<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; media-src data: blob:">${html}`

/** An SVG as an image source: shown as an image, never as markup, so it cannot run script. */
export const svgSource = (svg: string): string => `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`
