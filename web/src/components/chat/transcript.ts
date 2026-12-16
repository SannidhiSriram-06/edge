import type { ChatMessage } from "@magnitudedev/sdk"

/** A chat as Markdown: its title, then what each side said, without the model's thinking. */
export const transcriptMarkdown = (title: string, messages: readonly ChatMessage[]): string => [
  `# ${title}`,
  ...messages.flatMap(message => {
    const text = message._tag === "user"
      ? message.text
      : message.content.flatMap(part => part._tag === "text" ? [part.text] : []).join("")
    return text.trim() === "" ? [] : [`## ${message._tag === "user" ? "You" : "Edge"}`, text.trim()]
  }),
].join("\n\n") + "\n"

export const saveMarkdown = (title: string, markdown: string): void => {
  const url = URL.createObjectURL(new Blob([markdown], { type: "text/markdown;charset=utf-8" }))
  const link = document.createElement("a")
  link.href = url
  link.download = `${title.replace(/[\\/:*?"<>|]+/g, " ").trim().slice(0, 80) || "chat"}.md`
  link.click()
  URL.revokeObjectURL(url)
}
