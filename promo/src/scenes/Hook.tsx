import React from 'react';
import {AbsoluteFill, interpolate, useCurrentFrame} from 'remotion';
import {Line} from '../components/Line';
import {C, ease, F, useLayout} from '../theme';

// "I vibecoded this with Claude Code." The marker behind the last words is a solid bar, not a glow.
export const Hook: React.FC = () => {
  const frame = useCurrentFrame();
  const {portrait, u} = useLayout();
  const size = (portrait ? 150 : 172) * u;
  const bar = interpolate(frame, [30, 50], [0, 1], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing: ease});
  const type = {font: `600 ${size}px/1.02 ${F.sans}`, letterSpacing: '-0.035em', wordSpacing: '0.04em', color: C.paper};
  const first = portrait ? ['I vibecoded', 'this with'] : ['I vibecoded this'];
  return (
    <AbsoluteFill style={{backgroundColor: C.ink, padding: `0 ${(portrait ? 72 : 96) * u}px`, justifyContent: 'center'}}>
      <Line
        at={0}
        style={{
          position: 'absolute',
          top: (portrait ? 250 : 96) * u,
          font: `500 ${(portrait ? 30 : 22) * u}px/1 ${F.mono}`,
          letterSpacing: '0.1em',
          textTransform: 'uppercase',
          color: C.mutedOnDark,
        }}
      >
        A side project
      </Line>
      {first.map((text, i) => (
        <Line key={text} at={6 + i * 6} style={type}>
          {text}
        </Line>
      ))}
      <Line at={portrait ? 18 : 14} style={type}>
        {!portrait && <span>with </span>}
        <span style={{position: 'relative', display: 'inline-block'}}>
          <span
            style={{
              position: 'absolute',
              left: '-0.08em',
              right: '-0.08em',
              top: '0.14em',
              bottom: '0.02em',
              backgroundColor: C.orange,
              transformOrigin: 'left center',
              scale: `${bar} 1`,
            }}
          />
          <span style={{position: 'relative', color: C.ink}}>Claude Code.</span>
        </span>
      </Line>
    </AbsoluteFill>
  );
};
