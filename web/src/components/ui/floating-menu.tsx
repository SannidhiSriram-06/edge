import { useLayoutEffect, useRef, useState, type CSSProperties, type ReactNode, type RefObject } from "react"
import { createPortal } from "react-dom"
import { cn } from "@/lib/utils"

/** Marks a menu drawn over the window, so a dismiss-on-outside-click listener can tell a click inside it from one outside. */
export const FLOATING_MENU_ATTRIBUTE = "data-floating-menu"

/**
 * A menu drawn over the whole window beside its trigger, right-aligned to it. It opens downward and flips above the
 * trigger when there is no room below, so it is never clipped by a scrolling list or the window's edge.
 */
export function FloatingMenu({ trigger, className, children }: { trigger: RefObject<HTMLElement | null>; className?: string; children: ReactNode }) {
  const panel = useRef<HTMLDivElement>(null)
  const [style, setStyle] = useState<CSSProperties>({ position: "fixed", top: 0, right: 0, visibility: "hidden" })
  useLayoutEffect(() => {
    const anchor = trigger.current?.getBoundingClientRect()
    const height = panel.current?.offsetHeight
    if (!anchor || height === undefined) return
    const below = anchor.bottom + 4 + height <= window.innerHeight - 8
    setStyle({ position: "fixed", right: window.innerWidth - anchor.right, ...(below ? { top: anchor.bottom + 4 } : { bottom: window.innerHeight - anchor.top + 4 }) })
  }, [trigger])
  return createPortal(
    <div ref={panel} role="menu" {...{ [FLOATING_MENU_ATTRIBUTE]: "" }} style={style} className={cn("z-[60]", className)}>{children}</div>,
    document.body,
  )
}
