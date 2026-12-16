import type { ReactNode } from "react"

/** Edge's mark: a clay squircle holding a rounded E. */
export function MagnitudeMark({
  className,
}: {
  readonly className?: string
}): ReactNode {
  return (
    <span aria-hidden="true" className={className}>
      <svg viewBox="0 0 32 32" className="h-full w-full">
        <rect width="32" height="32" rx="10.5" className="fill-orange-500" />
        <path d="M11 9.5v13M11 9.5h10.5M11 16h8M11 22.5h10.5" fill="none" strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round" className="stroke-slate-50" />
      </svg>
    </span>
  )
}
