import {loadFont} from '@remotion/fonts';
import {Easing, staticFile, useVideoConfig} from 'remotion';

// The app's own scheme: ink, paper, one orange. No gradients, no shadows, no glow.
export const C = {
  ink: '#050505',
  paper: '#f9f9f9',
  gray: '#e4e4e2',
  orange: '#ef6f2e',
  mutedOnLight: '#5f5f5f',
  mutedOnDark: '#a0a0a0',
};

export const F = {
  sans: '"Inter Tight", system-ui, sans-serif',
  mono: '"Geist Mono", ui-monospace, monospace',
  display: '"Chakra Petch", "Inter Tight", sans-serif',
};

loadFont({family: 'Inter Tight', url: staticFile('fonts/inter-tight-latin-wght-normal.woff2'), weight: '100 900'});
loadFont({family: 'Geist Mono', url: staticFile('fonts/geist-mono-latin-wght-normal.woff2'), weight: '100 900'});
loadFont({family: 'Chakra Petch', url: staticFile('fonts/chakra-petch-latin-600-normal.woff2'), weight: '600'});

// Fast out, long settle: the one easing the whole video uses.
export const ease = Easing.bezier(0.16, 1, 0.3, 1);
export const easeInOut = Easing.bezier(0.7, 0, 0.3, 1);

// One unit scales every size and gap, so the wide and tall cuts share a design.
export const useLayout = () => {
  const {width, height} = useVideoConfig();
  const portrait = height > width;
  const u = portrait ? width / 1080 : width / 1920;
  return {width, height, portrait, u};
};
