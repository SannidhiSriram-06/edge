// ============================================================================
// Color Palette — each hex defined exactly once
// ============================================================================

// Ink and paper: a neutral scale from the paper ground (50) to the ink (950).
export const slate = {
  50: '#f9f9f9',
  100: '#f2f2f2',
  150: '#ededed',
  200: '#dcdcdc',
  250: '#cfcfcf',
  300: '#bdbdbd',
  400: '#8f8f8f',
  450: '#7a7a7a',
  500: '#5f5f5f',
  600: '#474747',
  700: '#3a3a3a',
  750: '#2f2f2f',
  800: '#232323',
  850: '#181818',
  900: '#0e0e0e',
  925: '#080808',
  950: '#020202',
} as const

export const navy = {
  100: '#dfe7fb',
  200: '#b9c9f4',
  300: '#8fa8ea',
  400: '#5f7fdc',
  500: '#3459c4',
  600: '#1e3a9f',
  700: '#162d7c',
} as const

export const orange = {
  200: '#fbd5c0',
  300: '#f7b08a',
  400: '#f28a55',
  500: '#ef6f2e',
  600: '#c4511a',
  700: '#9a3f12',
} as const

// The accent ramp: pale navy tints, the navy, the orange, then ink.
// Light surfaces take 600-800 for actions and text, dark surfaces 300-500.
export const blue = {
  50: navy[100],
  100: navy[200],
  200: navy[300],
  300: navy[400],
  400: navy[300],
  500: orange[500],
  600: orange[600],
  700: slate[950],
  800: slate[800],
  900: slate[950],
} as const

export const green = {
  200: '#b8f5e1',
  300: '#7ee8c7',
  400: '#4dd4a8',
  500: '#2ab88a',
  600: '#1f9670',
  700: '#17785a',
  800: '#106148',
} as const

export const rose = {
  200: '#fad4de',
  300: '#f2b8c6',
  400: '#e494a7',
  500: '#d17088',
  600: '#b5536e',
  700: '#954458',
} as const

export const violet = {
  200: '#ddd6fe',
  300: '#c4b5fd',
  400: '#a78bfa',
  500: '#8b5cf6',
  600: '#7c3aed',
  700: '#6d28d9',
} as const

export const indigo = {
  200: '#bccef9',
  300: '#93b4f8',
  400: '#6b93f2',
  500: '#4573ea',
  600: '#1d4ed8',
  700: '#1e40af',
} as const

export const red = {
  200: '#fcd4d2',
  300: '#f8ada8',
  400: '#e8736e',
  500: '#d4524d',
  600: '#b93a36',
  700: '#982d2a',
  800: '#7d2321',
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
