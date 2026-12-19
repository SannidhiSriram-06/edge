import type { MenuItemConstructorOptions } from "electron"
import type { Page } from "./desktop-rpc"

export const buildApplicationMenu = (platform: NodeJS.Platform, actions: {
  readonly open: (page: Page) => void
  readonly quit: () => void
  readonly commandLine?: { readonly install: () => void; readonly remove: () => void }
}): MenuItemConstructorOptions[] => {
  const quit = { label: "Quit Edge", accelerator: "CmdOrCtrl+Q", click: actions.quit }
  return [
    platform === "darwin"
      ? { label: "Edge", submenu: [
        { label: "About Edge", role: "about" }, { type: "separator" },
        { label: "Settings…", accelerator: "CmdOrCtrl+,", click: () => actions.open("settings") },
        ...(actions.commandLine ? [{ label: "Command-line Tool", submenu: [
          { label: "Install magnitude Command…", click: actions.commandLine.install },
          { label: "Remove magnitude Command…", click: actions.commandLine.remove },
        ] }] : []),
        { type: "separator" }, quit,
      ] }
      : { label: "File", submenu: [
        { label: "Settings…", accelerator: "CmdOrCtrl+,", click: () => actions.open("settings") },
        quit,
      ] },
    { label: "Edit", submenu: [{ role: "undo" }, { role: "redo" }, { type: "separator" }, { role: "cut" }, { role: "copy" }, { role: "paste" }, { role: "selectAll" }] },
    { label: "View", submenu: [
      { label: "Models", click: () => actions.open("models") },
      { label: "Chat", click: () => actions.open("chat") },
      { label: "Connections", click: () => actions.open("connections") },
      { label: "Usage", click: () => actions.open("usage") },
      { label: "Settings", click: () => actions.open("settings") },
    ] },
    { label: "Window", submenu: [{ role: "minimize" }, { role: "close" }] },
  ]
}
