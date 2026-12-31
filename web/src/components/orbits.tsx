import type { ReactNode } from "react"

/** Fine orbit lines in the corner of a page; decoration only. */
export function Orbits(): ReactNode {
  return (
    <svg aria-hidden="true" viewBox="0 0 1048 800" preserveAspectRatio="xMaxYMin slice" fill="none" stroke="currentColor" strokeWidth="1" className="edge-orbits">
      <ellipse cx="960" cy="40" rx="300" ry="96" transform="rotate(-22 960 40)" />
      <ellipse cx="960" cy="40" rx="286" ry="86" transform="rotate(-21 960 40)" />
      <circle cx="960" cy="40" r="150" strokeDasharray="2 7" />
      <path d="M968 0 L952 220" />
    </svg>
  )
}
