import React from 'react';
import {interpolate, useCurrentFrame} from 'remotion';
import {ease} from '../theme';

// A line of type that rises out of a mask. Padding keeps descenders from being clipped.
export const Line: React.FC<{
  children: React.ReactNode;
  at: number;
  style?: React.CSSProperties;
}> = ({children, at, style}) => {
  const frame = useCurrentFrame();
  const y = interpolate(frame, [at, at + 18], [110, 0], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing: ease,
  });
  return (
    <div style={{overflow: 'hidden', padding: '0.04em 0 0.16em', margin: '0 0 -0.16em', ...style}}>
      <div style={{translate: `0 ${y}%`}}>{children}</div>
    </div>
  );
};
