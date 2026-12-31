/** Hugging Face repository names differ only in case across links. */
export const sameRepository = (repository: string, other: string | null | undefined): boolean =>
  other != null && repository.toLowerCase() === other.toLowerCase()

/** Extracts a normalized `owner/repo` pair if the query looks like a Hugging Face repository reference or URL. */
export const queryRepository = (query: string): string | null => {
  const cleaned = query
    .trim()
    .replace(/^hf:/i, "")
    .replace(/^https?:\/\/(?:www\.)?(?:huggingface\.co|hf\.co)\//i, "")
    .replace(/^(?:www\.)?(?:huggingface\.co|hf\.co)\//i, "")
    .replace(/[?#].*$/, "")
    .replace(/\/+$/, "")
  const [withoutQuant] = cleaned.split(":")
  if (!withoutQuant) return null
  const parts = withoutQuant.split("/")
  if (parts.length < 2 || !parts[0] || !parts[1] || /\s/.test(parts[0]) || /\s/.test(parts[1])) return null
  const [repoName] = parts[1].split("@")
  if (!repoName) return null
  return `${parts[0]}/${repoName}`.toLowerCase()
}
