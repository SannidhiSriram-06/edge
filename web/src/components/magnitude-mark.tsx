import type { ReactNode } from "react"
import { cn } from "@/lib/utils"

/** The Edge mark: a stroke crossed by two orbits, in the accent of the theme. */
export function MagnitudeMark({
  className,
}: {
  readonly className?: string
}): ReactNode {
  return (
    <svg aria-hidden="true" viewBox="0 0 100 100" fill="none" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round" className={cn("edge-mark", className)}>
      <path d="M52 4 L48 96" />
      <ellipse cx="52" cy="35" rx="32" ry="13" transform="rotate(-24 52 35)" />
      <ellipse cx="48" cy="65" rx="36" ry="14" transform="rotate(-24 48 65)" />
    </svg>
  )
}
