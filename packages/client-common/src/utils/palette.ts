// ============================================================================
// Color Palette — each hex defined exactly once
// ============================================================================

// Ink and paper: a neutral scale from the paper ground (50) to the ink (950).
export const slate = {
  50: '#f9f9f9',
  100: '#f1f1f1',
  150: '#ebebeb',
  200: '#d6d6d6',
  250: '#c4c4c4',
  300: '#bdbdbd',
  400: '#9c9c9c',
  450: '#7a7a7a',
  500: '#5c5c5c',
  600: '#454545',
  700: '#2c2c2c',
  750: '#232323',
  800: '#1d1d1d',
  850: '#151515',
  900: '#101010',
  925: '#0b0b0b',
  950: '#020202',
} as const

export const navy = {
  100: '#ebebeb',
  200: '#d6d6d6',
  300: '#ff8a55',
  400: '#7a7a7a',
  500: '#454545',
  600: '#2c2c2c',
  700: '#1d1d1d',
} as const

export const orange = {
  200: '#fbd5c0',
  300: '#fbb792',
  400: '#ff8a55',
  500: '#ef6f2e',
  600: '#c4511a',
  700: '#a8360d',
} as const

// The accent ramp: the one orange signal (400-600) with its pale tints and dark washes.
// Light surfaces take 600-800 for actions and text, dark surfaces 300-500.
export const blue = {
  50: '#fdeee5',
  100: '#fbd5c0',
  200: '#fbb792',
  300: '#ff8a55',
  400: '#ef6f2e',
  500: '#ef6f2e',
  600: '#c4511a',
  700: '#a8360d',
  800: '#4a2411',
  900: '#2a1a11',
} as const

export const green = {
  200: '#eef7b0',
  300: '#dff06a',
  400: '#cce92d',
  500: '#819609',
  600: '#6b7d07',
  700: '#556305',
  800: '#3f4a04',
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
  200: '#fcefbd',
  300: '#fae58e',
  400: '#f6d44c',
  500: '#d9b21f',
  600: '#a88708',
  700: '#7a6200',
} as const

export const indigo = {
  200: '#cdeafd',
  300: '#9bd5f9',
  400: '#64bdf4',
  500: '#2f9fdd',
  600: '#1b7ab0',
  700: '#135a82',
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
