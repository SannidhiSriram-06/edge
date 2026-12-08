import React from 'react';
import {AbsoluteFill, Img, interpolate, staticFile, useCurrentFrame} from 'remotion';
import {Line} from '../components/Line';
import {C, ease, F, useLayout} from '../theme';

export const End: React.FC = () => {
  const frame = useCurrentFrame();
  const {portrait, u} = useLayout();
  const bar = interpolate(frame, [30, 52], [0, 1], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing: ease});
  const tile = (portrait ? 200 : 190) * u;
  return (
    <AbsoluteFill style={{backgroundColor: C.paper, padding: `0 ${(portrait ? 72 : 96) * u}px`, justifyContent: 'center'}}>
      <div style={{display: 'flex', alignItems: 'center', gap: 40 * u}}>
        <Img src={staticFile('mark.svg')} style={{width: tile, height: tile}} />
        <Line at={4} style={{font: `600 ${(portrait ? 190 : 200) * u}px/1 ${F.display}`, color: C.ink}}>
          Edge
        </Line>
      </div>
      <div style={{height: 64 * u}} />
      <Line at={16} style={{font: `600 ${(portrait ? 66 : 70) * u}px/1.1 ${F.sans}`, letterSpacing: '-0.025em', color: C.ink}}>
        edge-local.vercel.app
      </Line>
      <div style={{width: '100%', maxWidth: 640 * u, height: 10 * u, marginTop: 14 * u, backgroundColor: C.orange, transformOrigin: 'left center', scale: `${bar} 1`}} />
      <div style={{height: 40 * u}} />
      <Line at={30} style={{font: `500 ${(portrait ? 32 : 28) * u}px/1.4 ${F.mono}`, color: C.mutedOnLight}}>
        github.com/SannidhiSriram-06/edge
      </Line>
      <Line at={36} style={{font: `500 ${(portrait ? 32 : 28) * u}px/1.4 ${F.mono}`, color: C.mutedOnLight}}>
        macOS, Apple silicon
      </Line>
      <Line at={42} style={{font: `500 ${(portrait ? 32 : 28) * u}px/1.4 ${F.mono}`, color: C.mutedOnLight}}>
        A fork of Magnitude
      </Line>
    </AbsoluteFill>
  );
};
