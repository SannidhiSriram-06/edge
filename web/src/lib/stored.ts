import { useSyncExternalStore } from "react"

/**
 * One preference this window keeps: read once from storage, written on change, and shared by every component that uses
 * it. `parse` returns null for anything it doesn't recognize, so a damaged or older value falls back.
 */
export function stored<T>(key: string, fallback: T, parse: (value: unknown) => T | null) {
  const listeners = new Set<() => void>()
  let current: { readonly value: T } | null = null
  const get = (): T => {
    if (current === null) {
      let value: T | null = null
      try {
        const raw = localStorage.getItem(key)
        if (raw !== null) value = parse(JSON.parse(raw))
      } catch {}
      current = { value: value ?? fallback }
    }
    return current.value
  }
  const set = (next: T): void => {
    current = { value: next }
    try { localStorage.setItem(key, JSON.stringify(next)) } catch {}
    listeners.forEach(listener => listener())
  }
  const subscribe = (listener: () => void) => {
    listeners.add(listener)
    return () => { listeners.delete(listener) }
  }
  const use = (): T => useSyncExternalStore(subscribe, get, () => fallback)
  return { get, set, subscribe, use }
}
