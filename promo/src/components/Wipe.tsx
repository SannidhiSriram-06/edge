import React from 'react';
import {AbsoluteFill, interpolate, useCurrentFrame} from 'remotion';
import {easeInOut} from '../theme';

// A solid panel sweeps across: it fully covers the frame at the middle, where the scene underneath is swapped.
export const WIPE_FRAMES = 24;

export const Wipe: React.FC<{color: string}> = ({color}) => {
  const frame = useCurrentFrame();
  const x = interpolate(frame, [0, WIPE_FRAMES / 2, WIPE_FRAMES], [100, 0, -100], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing: easeInOut,
  });
  return <AbsoluteFill style={{backgroundColor: color, translate: `${x}% 0`}} />;
};
