import { renderToStaticMarkup } from "react-dom/server"
import { describe, expect, it } from "vitest"
import { MemoryFigure } from "./home-figure"

const GiB = 1024 ** 3
const render = (usedBytes: number | null, resident: boolean, modelBytes = 2 * GiB) => renderToStaticMarkup(
  <MemoryFigure totalBytes={16 * GiB} modelBytes={modelBytes} usedBytes={usedBytes} resident={resident} processor="Apple M3 Pro" />)

describe("home memory figure", () => {
  it("fills with live usage and adds the model as a second slice until it is in memory", () => {
    const html = render(8 * GiB, false)
    expect(html).toContain('data-segment="used" style="width:50%"')
    expect(html).toContain('data-segment="model" style="width:12.5%"')
    expect(html).toContain("8.00 GB used · ")
  })

  it("drops the model slice once the model is in memory, so it isn't counted twice", () => {
    expect(render(8 * GiB, true)).not.toContain('data-segment="model"')
  })

  it("never draws past the end of the bar", () => {
    expect(render(15 * GiB, false, 4 * GiB)).toContain('data-segment="model" style="width:6.25%"')
  })

  it("draws the model alone where live memory can't be read", () => {
    const html = render(null, false)
    expect(html).not.toContain('data-segment="used"')
    expect(html).toContain('data-segment="model" style="width:12.5%"')
    expect(html).not.toContain("used")
  })
})
