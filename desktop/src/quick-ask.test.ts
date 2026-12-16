import { EventEmitter } from "node:events"
import { describe, expect, it, vi } from "vitest"
import { makeQuickAsk, QUICK_ASK_HOTKEY, quickAskBounds, registerQuickAskHotkey } from "./quick-ask"

class FakeWindow extends EventEmitter {
  readonly webContents = new EventEmitter()
  visible = false
  focused = false
  destroyed = false
  bounds: unknown
  isDestroyed() { return this.destroyed }
  isVisible() { return this.visible }
  isFocused() { return this.focused }
  show() { this.visible = true }
  focus() { this.focused = true }
  hide() { this.visible = false; this.focused = false }
  destroy() { this.destroyed = true; this.visible = false; this.focused = false }
  setBounds(bounds: unknown) { this.bounds = bounds }
}

const setup = () => {
  const windows: FakeWindow[] = []
  let exiting = false
  const quickAsk = makeQuickAsk({
    create: () => { const window = new FakeWindow(); windows.push(window); return window },
    workArea: () => ({ x: 0, y: 25, width: 1440, height: 875 }),
    exiting: () => exiting,
  })
  return { quickAsk, windows, quit: () => { exiting = true }, latest: () => windows.at(-1)! }
}
const opened = () => {
  const context = setup()
  context.quickAsk.open()
  context.latest().emit("ready-to-show")
  return context
}
const press = (window: FakeWindow, input: { type?: string; key: string; isComposing?: boolean }) => {
  const event = { preventDefault: vi.fn() }
  window.webContents.emit("before-input-event", event, { type: "keyDown", isComposing: false, ...input })
  return event
}

describe("quick ask window", () => {
  it("creates no window until it is first opened", () => {
    expect(setup().windows).toHaveLength(0)
  })

  it("shows the window only once its page is ready, with focus, on the current display", () => {
    const { quickAsk, latest } = setup()
    quickAsk.open()
    expect(latest().visible).toBe(false)
    latest().emit("ready-to-show")
    expect(latest()).toMatchObject({ visible: true, focused: true, bounds: quickAskBounds({ x: 0, y: 25, width: 1440, height: 875 }) })
  })

  it("stays hidden when closed again before its page is ready", () => {
    const { quickAsk, latest } = setup()
    quickAsk.toggle()
    quickAsk.toggle()
    latest().emit("ready-to-show")
    expect(latest().visible).toBe(false)
  })

  it("closes on Escape and keeps the window for the next open", () => {
    const { quickAsk, windows, latest } = opened()
    expect(press(latest(), { key: "Escape" }).preventDefault).toHaveBeenCalledOnce()
    expect(latest().visible).toBe(false)
    quickAsk.open()
    expect(windows).toHaveLength(1)
    expect(latest().visible).toBe(true)
  })

  it.each([
    { key: "Enter" },
    { key: "Escape", type: "keyUp" },
    { key: "Escape", isComposing: true },
  ])("leaves %o to the page", input => {
    const { latest } = opened()
    expect(press(latest(), input).preventDefault).not.toHaveBeenCalled()
    expect(latest().visible).toBe(true)
  })

  it("toggles closed when it has focus and takes focus back when it does not", () => {
    const { quickAsk, latest } = opened()
    latest().focused = false
    quickAsk.toggle()
    expect(latest()).toMatchObject({ visible: true, focused: true })
    quickAsk.toggle()
    expect(latest().visible).toBe(false)
  })

  it("hides instead of closing while the app runs, and closes when it quits", () => {
    const { latest, quit } = opened()
    const kept = { preventDefault: vi.fn() }
    latest().emit("close", kept)
    expect(kept.preventDefault).toHaveBeenCalledOnce()
    expect(latest().visible).toBe(false)
    quit()
    const closed = { preventDefault: vi.fn() }
    latest().emit("close", closed)
    expect(closed.preventDefault).not.toHaveBeenCalled()
  })

  it.each([
    ["its renderer crashes", (window: FakeWindow) => window.webContents.emit("render-process-gone")],
    ["it stops responding", (window: FakeWindow) => window.emit("unresponsive")],
    ["its page fails to load", (window: FakeWindow) => window.webContents.emit("did-fail-load", {}, -6, "gone", "app://x", true)],
  ] as const)("starts over with a new window after %s", (_, fail) => {
    const { quickAsk, windows, latest } = opened()
    fail(latest())
    expect(windows[0]!.destroyed).toBe(true)
    quickAsk.open()
    expect(windows).toHaveLength(2)
    latest().emit("ready-to-show")
    expect(latest().visible).toBe(true)
  })

  it.each([
    ["an aborted load", -3, true],
    ["a failed subframe", -6, false],
  ] as const)("keeps the window after %s", (_, code, mainFrame) => {
    const { latest } = opened()
    latest().webContents.emit("did-fail-load", {}, code, "", "app://x", mainFrame)
    expect(latest().destroyed).toBe(false)
  })

  it("destroys its window when discarded", () => {
    const { quickAsk, latest } = opened()
    quickAsk.discard()
    expect(latest().destroyed).toBe(true)
  })

  it("centers the panel near the top of the display it opens on", () => {
    expect(quickAskBounds({ x: 1440, y: 0, width: 1920, height: 1080 })).toEqual({ x: 2090, y: 194, width: 620, height: 460 })
    expect(quickAskBounds({ x: 0, y: 0, width: 500, height: 400 })).toEqual({ x: 0, y: 0, width: 500, height: 400 })
  })
})

describe("quick ask hotkey", () => {
  it("registers the hotkey and releases only one it holds", () => {
    const onPress = vi.fn()
    const unregister = vi.fn()
    const held = registerQuickAskHotkey({ register: (_, callback) => { callback(); return true }, unregister }, onPress)
    expect(held.accelerator).toEqual(QUICK_ASK_HOTKEY)
    expect(onPress).toHaveBeenCalledOnce()
    held.release()
    expect(unregister).toHaveBeenCalledWith(QUICK_ASK_HOTKEY)
  })

  it("reports no accelerator when another app holds the hotkey", () => {
    const unregister = vi.fn()
    const refused = registerQuickAskHotkey({ register: () => false, unregister }, vi.fn())
    expect(refused.accelerator).toBeUndefined()
    refused.release()
    expect(unregister).not.toHaveBeenCalled()
  })
})
