// ============================================================================
// Color Palette — each hex defined exactly once
// ============================================================================

// Warm paper and charcoal: a neutral scale from the paper ground (50) to the ink (950).
// Light surfaces take 50-300 and ink text; dark surfaces take 700-925.
export const slate = {
  50: '#faf9f5',
  100: '#f0eee6',
  150: '#e8e6dc',
  200: '#e3dfd3',
  250: '#d9d5c8',
  300: '#d3cebf',
  400: '#a3a196',
  450: '#8a877e',
  500: '#6b6a64',
  600: '#5e5d59',
  700: '#52504b',
  750: '#3e3d3a',
  800: '#3a3936',
  850: '#30302e',
  900: '#1f1e1d',
  925: '#262624',
  950: '#141413',
} as const

export const navy = {
  100: '#f0eee6',
  200: '#e3dfd3',
  300: '#e8957a',
  400: '#8a877e',
  500: '#5e5d59',
  600: '#52504b',
  700: '#3a3936',
} as const

// Clay: the one accent. It marks what can be acted on.
export const orange = {
  200: '#f6e3da',
  300: '#ebb19a',
  400: '#e8957a',
  500: '#d97757',
  600: '#c0603f',
  700: '#a8472a',
} as const

// The accent ramp: clay with its pale tints and dark washes.
// Light surfaces take 600-800 for actions and text, dark surfaces 300-500.
export const blue = {
  50: '#f6e3da',
  100: '#f2d6c8',
  200: '#ebb9a4',
  300: '#e8957a',
  400: '#d97757',
  500: '#d97757',
  600: '#b4522f',
  700: '#a8472a',
  800: '#43302a',
  900: '#322622',
} as const

// Olive: running and healthy.
export const green = {
  200: '#e4eada',
  300: '#b5c99a',
  400: '#9db57f',
  500: '#788c5d',
  600: '#677a4f',
  700: '#55673f',
  800: '#3a4030',
} as const

export const rose = {
  200: '#ebcece',
  300: '#dfb0bc',
  400: '#d48aa0',
  500: '#c46686',
  600: '#a9516f',
  700: '#8a3f59',
} as const

export const violet = {
  200: '#e6e5ee',
  300: '#cbcadb',
  400: '#aeacc8',
  500: '#8e8bb0',
  600: '#6f6c93',
  700: '#565375',
} as const

export const indigo = {
  200: '#dbe7f2',
  300: '#b4cde5',
  400: '#8cb3d9',
  500: '#6a9bcc',
  600: '#4a7dae',
  700: '#35608a',
} as const

// Sand: memory held by other apps.
export const sand = {
  300: '#cdbfa8',
  600: '#6b6556',
} as const

export const red = {
  200: '#fdd9d6',
  300: '#ffb4ad',
  400: '#ff8f85',
  500: '#d4393d',
  600: '#a4161a',
  700: '#85100f',
  800: '#5c0b0d',
} as const

// ============================================================================
// App-specific dark surface tokens — used by the web/desktop app.
// Values must point at the palette scale above rather than introducing
// one-off hex colors.
// ============================================================================

export const appSurface = {
  /** App background */
  bgBase: slate[900],
  /** Panels, composer, sidebar item hover */
  bgSurface: slate[850],
  /** Selected sidebar item, menu popover, modal */
  bgSurfaceElevated: slate[800],
  /** Textarea, form inputs */
  bgInput: slate[800],
  /** Input on focus */
  bgInputFocused: slate[750],
  /** Code block background */
  bgCode: slate[900],
  /** Default border color */
  borderDefault: slate[750],
} as const

// Semantic accent aliases — the spec uses some names that differ slightly
// from the raw palette (e.g., --accent-primary maps to blue.500, but the
// spec's §7.2 originally listed #3b82f6 which is a different blue scale).
// We use the palette as single source of truth.
export const accentAliases = {
  /** Primary accent — blue.500 */
  primary: blue[500],
  /** Primary dim — blue.800 */
  primaryDim: blue[800],
  /** Info accent — blue.500 */
  info: blue[500],
  /** Success — green.500 */
  success: green[500],
  /** Success dim — green.600 */
  successDim: green[600],
  /** Warning — orange.500 */
  warning: orange[500],
  /** Warning dim — orange.600 */
  warningDim: orange[600],
  /** Error — red.500 */
  error: red[500],
  /** Error dim — red.600 */
  errorDim: red[600],
  /** Violet — violet.500 */
  violet: violet[500],
  /** Violet dim — violet.700 */
  violetDim: violet[700],
  /** Indigo — indigo.500 */
  indigo: indigo[500],
} as const
