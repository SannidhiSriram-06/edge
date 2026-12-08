import React from 'react';
import {AbsoluteFill} from 'remotion';
import {Line} from '../components/Line';
import {C, F, useLayout} from '../theme';

// The honest scene: still half-baked, still learning.
export const Honest: React.FC = () => {
  const {portrait, u} = useLayout();
  const big = {font: `600 ${(portrait ? 170 : 210) * u}px/1 ${F.sans}`, letterSpacing: '-0.04em', color: C.ink};
  const mid = {font: `500 ${(portrait ? 84 : 78) * u}px/1.08 ${F.sans}`, letterSpacing: '-0.025em', color: C.ink};
  return (
    <AbsoluteFill style={{backgroundColor: C.orange, padding: `0 ${(portrait ? 72 : 96) * u}px`, justifyContent: 'center'}}>
      <Line at={6} style={big}>
        Half-baked.
      </Line>
      <div style={{height: 44 * u}} />
      <Line at={26} style={mid}>
        Still a lot to build.
      </Line>
      <Line at={36} style={mid}>
        Still a lot to learn.
      </Line>
      <div style={{height: 60 * u}} />
      <Line
        at={64}
        style={{font: `500 ${(portrait ? 32 : 26) * u}px/1.3 ${F.mono}`, letterSpacing: '0.04em', color: C.ink}}
      >
        Windows, Linux and Intel Mac: coming later.
      </Line>
    </AbsoluteFill>
  );
};
