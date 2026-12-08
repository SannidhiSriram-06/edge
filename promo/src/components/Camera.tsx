import React from 'react';
import {Img, interpolate, staticFile, useCurrentFrame} from 'remotion';
import {ease} from '../theme';

// Retina captures of the app window are 2240 x 1600.
const IMG_W = 2240;
const IMG_H = 1600;

export type View = {cx: number; cy: number; w: number};

export const FULL: View = {cx: IMG_W / 2, cy: IMG_H / 2, w: IMG_W};
// Everything right of the sidebar: fills a tall frame.
export const MAIN: View = {cx: 1327.5, cy: 800, w: 1825};

// Shows a region of a screenshot inside a fixed box, and can push in on it.
export const Camera: React.FC<{
  src: string;
  width: number;
  height: number;
  from: View;
  to?: View;
  start?: number;
  dur?: number;
}> = ({src, width, height, from, to = from, start = 0, dur = 30}) => {
  const frame = useCurrentFrame();
  const t = interpolate(frame, [start, start + dur], [0, 1], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing: ease,
  });
  const cx = from.cx + (to.cx - from.cx) * t;
  const cy = from.cy + (to.cy - from.cy) * t;
  const w = from.w + (to.w - from.w) * t;
  const scale = width / w;
  return (
    <div style={{width, height, overflow: 'hidden', position: 'relative'}}>
      <Img
        src={staticFile(src)}
        style={{
          position: 'absolute',
          width: IMG_W * scale,
          height: IMG_H * scale,
          left: width / 2 - cx * scale,
          top: height / 2 - cy * scale,
        }}
      />
    </div>
  );
};

// The shot slides up into place. A hard move, no fade.
export const SlideIn: React.FC<{children: React.ReactNode; at?: number; distance: number}> = ({
  children,
  at = 0,
  distance,
}) => {
  const frame = useCurrentFrame();
  const y = interpolate(frame, [at, at + 22], [distance, 0], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing: ease,
  });
  return <div style={{translate: `0 ${y}px`}}>{children}</div>;
};
