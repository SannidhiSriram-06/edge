import { stored } from "../lib/stored"

export type Accent = "clay" | "olive" | "fig"
export const ACCENTS: readonly Accent[] = ["clay", "olive", "fig"]
export const CHAT_SCALE = { min: 0.9, max: 1.3, step: 0.05 } as const

export const accentStore = stored<Accent>("magnitude.accent", "clay", value => ACCENTS.find(accent => accent === value) ?? null)
export const chatScaleStore = stored<number>("magnitude.chat-scale", 1, value => typeof value === "number" && value >= CHAT_SCALE.min && value <= CHAT_SCALE.max ? value : null)
export const reduceMotionStore = stored<boolean>("magnitude.reduce-motion", false, value => typeof value === "boolean" ? value : null)

const apply = () => {
  const root = document.documentElement
  root.dataset.accent = accentStore.get()
  root.style.setProperty("--chat-scale", String(chatScaleStore.get()))
  if (reduceMotionStore.get()) root.dataset.reduceMotion = ""
  else delete root.dataset.reduceMotion
}

/** Puts the saved accent, chat text size and motion choice on the document, and keeps it current. */
export const initializeComfort = (): void => {
  for (const store of [accentStore, chatScaleStore, reduceMotionStore]) store.subscribe(apply)
  apply()
}
