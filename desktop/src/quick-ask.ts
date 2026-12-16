import type { BrowserWindow, GlobalShortcut, Input, Rectangle } from "electron"

export const QUICK_ASK_HOTKEY = "Alt+Shift+Space"
/** The renderer shows the quick ask composer, not the app, for this URL fragment. */
export const QUICK_ASK_HASH = "#quick-ask"

const WIDTH = 620
const HEIGHT = 460

/** Centered across the display, its top a fifth of the way down the space below the menu bar. */
export const quickAskBounds = (area: Rectangle): Rectangle => {
  const width = Math.min(WIDTH, area.width)
  const height = Math.min(HEIGHT, area.height)
  return {
    x: area.x + Math.round((area.width - width) / 2),
    y: area.y + Math.min(Math.round(area.height * 0.18), area.height - height),
    width,
    height,
  }
}

// Listener arguments differ per event and are typed where each listener is written.
type Listen = (event: any, listener: (...args: any[]) => void) => unknown
/** What the controller needs of a `BrowserWindow`. */
export interface QuickAskWindow extends Pick<BrowserWindow, "isDestroyed" | "isVisible" | "isFocused" | "show" | "focus" | "hide" | "destroy" | "setBounds"> {
  readonly on: Listen
  readonly once: Listen
  readonly webContents: { readonly on: Listen }
}

/**
 * The floating composer's window: made on first use, then hidden and shown again so its page keeps any reply still
 * streaming. A window whose page failed is destroyed, and the next open makes another.
 */
export const makeQuickAsk = <W extends QuickAskWindow>(options: {
  /** A hidden window already loading its page. */
  readonly create: () => W
  /** The work area of the display the person is using. */
  readonly workArea: () => Rectangle
  /** Whether the app is quitting, when windows must be allowed to close. */
  readonly exiting: () => boolean
}) => {
  let current: { readonly window: W; ready: boolean; wanted: boolean } | undefined

  const reveal = (window: W) => {
    window.setBounds(quickAskBounds(options.workArea()))
    window.show()
    window.focus()
  }
  const close = () => {
    if (!current || current.window.isDestroyed()) return
    current.wanted = false
    current.window.hide()
  }
  const discard = () => {
    const previous = current
    current = undefined
    if (previous && !previous.window.isDestroyed()) previous.window.destroy()
  }
  const make = () => {
    const window = options.create()
    const entry = { window, ready: false, wanted: true }
    window.once("ready-to-show", () => {
      entry.ready = true
      if (current === entry && entry.wanted) reveal(window)
    })
    window.on("close", (event: { preventDefault: () => void }) => {
      if (options.exiting()) return
      event.preventDefault()
      close()
    })
    window.on("unresponsive", discard)
    window.webContents.on("render-process-gone", discard)
    window.webContents.on("did-fail-load", (_event: unknown, errorCode: number, _description: string, _url: string, isMainFrame: boolean) => {
      // -3 is a load abandoned for a newer one.
      if (isMainFrame && errorCode !== -3) discard()
    })
    // Read here rather than in the page, so Escape still closes a panel whose page is busy.
    window.webContents.on("before-input-event", (event: { preventDefault: () => void }, input: Input) => {
      if (input.type !== "keyDown" || input.key !== "Escape" || input.isComposing) return
      event.preventDefault()
      close()
    })
    current = entry
  }
  const open = () => {
    if (current?.window.isDestroyed()) current = undefined
    if (!current) return make()
    current.wanted = true
    if (current.ready) reveal(current.window)
  }
  return {
    open,
    close,
    discard,
    /** The hotkey: closes the panel being typed in, else brings it to the person. */
    toggle: () => {
      const window = current?.window
      const inUse = window && !window.isDestroyed() && (current!.ready ? window.isVisible() && window.isFocused() : current!.wanted)
      if (inUse) close()
      else open()
    },
  }
}

/** Holds the system-wide hotkey. `accelerator` is absent when the system refused it, as when another app holds it. */
export const registerQuickAskHotkey = (shortcuts: Pick<GlobalShortcut, "register" | "unregister">, onPress: () => void) => {
  const registered = shortcuts.register(QUICK_ASK_HOTKEY, onPress)
  return {
    accelerator: registered ? QUICK_ASK_HOTKEY : undefined,
    release: () => { if (registered) shortcuts.unregister(QUICK_ASK_HOTKEY) },
  }
}
