import type { ReactNode } from "react"

/** Fine orbit lines, wide around the home prompt or tucked in a page's corner; decoration only. */
export function Orbits({ home = false }: { readonly home?: boolean }): ReactNode {
  if (home) return (
    <svg aria-hidden="true" viewBox="0 0 1048 800" preserveAspectRatio="xMidYMid slice" fill="none" stroke="currentColor" strokeWidth="1" className="edge-orbits home-orbits">
      <ellipse cx="524" cy="300" rx="500" ry="170" transform="rotate(-18 524 300)" />
      <ellipse cx="524" cy="300" rx="486" ry="158" transform="rotate(-17 524 300)" />
      <ellipse cx="524" cy="420" rx="520" ry="185" transform="rotate(-18 524 420)" />
      <path d="M536 0 L512 800" />
      <path d="M0 300 H1048" strokeDasharray="2 7" />
      <circle cx="524" cy="300" r="250" strokeDasharray="2 7" />
    </svg>
  )
  return (
    <svg aria-hidden="true" viewBox="0 0 1048 800" preserveAspectRatio="xMaxYMin slice" fill="none" stroke="currentColor" strokeWidth="1" className="edge-orbits">
      <ellipse cx="960" cy="40" rx="300" ry="96" transform="rotate(-22 960 40)" />
      <ellipse cx="960" cy="40" rx="286" ry="86" transform="rotate(-21 960 40)" />
      <circle cx="960" cy="40" r="150" strokeDasharray="2 7" />
      <path d="M968 0 L952 220" />
    </svg>
  )
}
