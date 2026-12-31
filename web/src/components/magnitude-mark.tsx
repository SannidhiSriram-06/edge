import type { CSSProperties, ReactNode } from "react"
import markUrl from "../../../assets/brand/edge-mark.png"
import { cn } from "@/lib/utils"

/** The Edge badge: the mark cut out of an accent squircle, following the theme. */
export function MagnitudeMark({
  className,
}: {
  readonly className?: string
}): ReactNode {
  return (
    <span aria-hidden="true" className={cn("edge-mark", className)}>
      <span style={{ "--mark": `url("${markUrl}")` } as CSSProperties} />
    </span>
  )
}
