/** Builds a valid minimal PDF containing the given page text lines (empty string = blank/scanned page). */
export const makeMinimalPdf = (pages: ReadonlyArray<string>): Uint8Array => {
  const objects: string[] = []
  const pageIds: number[] = []
  const fontId = 3 + pages.length * 2

  // 1: Catalog, 2: Pages (placeholders filled once we know page IDs)
  objects.push("")
  objects.push("")

  for (let i = 0; i < pages.length; i++) {
    const pageId = 3 + i * 2
    const contentId = pageId + 1
    pageIds.push(pageId)
    const body = pages[i]!
    const stream = body.length > 0
      ? `BT /F1 12 Tf 72 720 Td (${body.replace(/[()\\]/g, "\\$&")}) Tj ET`
      : ""
    objects.push(
      `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 ${fontId} 0 R >> >> /Contents ${contentId} 0 R >>`,
    )
    objects.push(`<< /Length ${Buffer.byteLength(stream, "utf8")} >>\nstream\n${stream}\nendstream`)
  }

  objects[0] = `<< /Type /Catalog /Pages 2 0 R >>`
  objects[1] = `<< /Type /Pages /Kids [${pageIds.map((id) => `${id} 0 R`).join(" ")}] /Count ${pageIds.length} >>`
  objects.push(`<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>`)

  let out = "%PDF-1.4\n"
  const offsets: number[] = [0]
  for (let i = 0; i < objects.length; i++) {
    offsets.push(Buffer.byteLength(out, "utf8"))
    out += `${i + 1} 0 obj\n${objects[i]}\nendobj\n`
  }
  const xrefOffset = Buffer.byteLength(out, "utf8")
  out += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`
  for (let i = 1; i <= objects.length; i++) {
    out += `${String(offsets[i]).padStart(10, "0")} 00000 n \n`
  }
  out += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`
  return Buffer.from(out, "utf8")
}
