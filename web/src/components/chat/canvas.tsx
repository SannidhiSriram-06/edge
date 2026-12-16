import { useEffect, useMemo, useState } from "react"
import { DownloadSimpleIcon, ShieldCheckIcon, XIcon } from "@phosphor-icons/react"
import Markdown from "react-markdown"
import remarkGfm from "remark-gfm"
import { Button } from "../ui/button"
import { Segmented, SegmentedItem } from "../ui/segmented"
import { codeLanguageLabel, highlightCode } from "./code-highlight"
import { CopyText } from "./shared"
import { artifactFileName, canPreview, previewDocument, svgSource, type Artifact } from "./artifacts"

type View = "preview" | "code"

/** The saved file is built in the page and handed to the browser's own download. */
const save = (artifact: Artifact) => {
  const url = URL.createObjectURL(new Blob([artifact.code], { type: "text/plain;charset=utf-8" }))
  const link = document.createElement("a")
  link.href = url
  link.download = artifactFileName(artifact)
  link.click()
  URL.revokeObjectURL(url)
}

/**
 * A code block a reply wrote, beside the chat: previewed when it can be (html, svg, markdown) and always readable as
 * code, with copy and save. Preview never reaches the network or the app: html runs in a sandboxed frame without
 * network access, svg is shown as an image.
 */
export function ChatCanvas({ artifact, onClose, notify }: { artifact: Artifact; onClose: () => void; notify: (text: string) => void }) {
  const previewable = canPreview(artifact)
  const [view, setView] = useState<View>(previewable ? "preview" : "code")
  // A different block starts on its own best view.
  useEffect(() => setView(previewable ? "preview" : "code"), [artifact.code, previewable])
  const highlighted = useMemo(() => highlightCode(artifact.code, artifact.language), [artifact.code, artifact.language])
  const title = codeLanguageLabel(artifact.language)
  return (
    <aside
      aria-label={`${title} panel`}
      onKeyDown={(event) => { if (event.key === "Escape") onClose() }}
      className="flex min-h-0 w-[min(46%,720px)] min-w-[340px] shrink-0 flex-col overflow-hidden rounded-2xl border border-slate-200 bg-card shadow-card dark:border-slate-750 mb-3"
    >
      <header className="flex shrink-0 items-center gap-2 border-b border-slate-200 py-3 pl-5 pr-3.5 dark:border-slate-750">
        <span className="min-w-0 flex-1 truncate label-mono text-slate-500 dark:text-slate-400">{title}</span>
        {previewable && (
          <Segmented role="group" aria-label="View">
            <SegmentedItem aria-pressed={view === "preview"} selected={view === "preview"} className="h-[30px]" onClick={() => setView("preview")}>Preview</SegmentedItem>
            <SegmentedItem aria-pressed={view === "code"} selected={view === "code"} className="h-[30px]" onClick={() => setView("code")}>Code</SegmentedItem>
          </Segmented>
        )}
        <CopyText text={artifact.code} label="Copy code" notify={notify} />
        <Button type="button" variant="ghost" size="icon-xs" aria-label="Save as file" title="Save as file" onClick={() => save(artifact)}>
          <DownloadSimpleIcon aria-hidden="true" />
        </Button>
        <Button type="button" variant="ghost" size="icon-xs" aria-label="Close panel" title="Close panel" onClick={onClose}>
          <XIcon aria-hidden="true" />
        </Button>
      </header>
      <div className="min-h-0 flex-1 overflow-auto">
        {view === "preview" && artifact.kind === "html" && (
          // No same-origin access and no network: the page can run, and can reach nothing of Edge or the internet.
          <iframe title="HTML preview" sandbox="allow-scripts" srcDoc={previewDocument(artifact.code)} className="size-full border-0 bg-white" />
        )}
        {view === "preview" && artifact.kind === "svg" && (
          <div className="flex min-h-full items-center justify-center bg-white p-6">
            <img src={svgSource(artifact.code)} alt="SVG preview" className="max-h-full max-w-full" />
          </div>
        )}
        {view === "preview" && artifact.kind === "markdown" && (
          <div className="chat-prose p-6 text-sm leading-6">
            <Markdown remarkPlugins={[remarkGfm]}>{artifact.code}</Markdown>
          </div>
        )}
        {(view === "code" || !previewable) && (
          <div className="chat-code-block">
            <pre tabIndex={0} aria-label={`${title} code`} className="p-4 font-mono text-[13px] leading-6 whitespace-pre-wrap break-words">
              <code>{highlighted}</code>
            </pre>
          </div>
        )}
      </div>
      {view === "preview" && artifact.kind === "html" && (
        <p className="flex shrink-0 items-center gap-2 px-5 pb-4 pt-3 text-xs text-slate-500"><ShieldCheckIcon aria-hidden="true" className="size-4 shrink-0" />Runs in a sandbox with no network access.</p>
      )}
    </aside>
  )
}
