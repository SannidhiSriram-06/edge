import React from 'react';
import {AbsoluteFill, Img, interpolate, staticFile, useCurrentFrame} from 'remotion';
import {Line} from '../components/Line';
import {C, ease, F, useLayout} from '../theme';

export const Name: React.FC = () => {
  const frame = useCurrentFrame();
  const {portrait, u} = useLayout();
  const tile = (portrait ? 260 : 230) * u;
  const pop = interpolate(frame, [10, 34], [0.72, 1], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing: ease});
  const shown = interpolate(frame, [10, 11], [0, 1], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'});
  return (
    <AbsoluteFill style={{backgroundColor: C.paper, padding: `0 ${(portrait ? 72 : 96) * u}px`, justifyContent: 'center'}}>
      <div style={{display: 'flex', flexDirection: portrait ? 'column' : 'row', alignItems: portrait ? 'flex-start' : 'center', gap: 56 * u}}>
        <Img src={staticFile('mark.svg')} style={{width: tile, height: tile, scale: pop, opacity: shown}} />
        <div>
          <Line at={14} style={{font: `600 ${(portrait ? 210 : 220) * u}px/1 ${F.display}`, letterSpacing: '0.01em', color: C.ink}}>
            Edge
          </Line>
          <Line
            at={26}
            style={{marginTop: 46 * u, font: `400 ${(portrait ? 52 : 44) * u}px/1.25 ${F.sans}`, color: C.mutedOnLight}}
          >
            Run AI models on your own computer.
          </Line>
        </div>
      </div>
    </AbsoluteFill>
  );
};
