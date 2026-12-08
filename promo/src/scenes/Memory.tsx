import React from 'react';
import {AbsoluteFill} from 'remotion';
import {Camera, SlideIn} from '../components/Camera';
import {Caption} from '../components/Caption';
import {Split} from '../components/Split';
import {C, useLayout} from '../theme';

// A push-in from the whole window to the memory card.
export const Memory: React.FC = () => {
  const {portrait, u} = useLayout();
  const w = (portrait ? 936 : 1144) * u;
  const h = portrait ? 520 * u : 534 * u;
  const to = portrait ? {cx: 1328, cy: 610, w: 1776} : {cx: 1328, cy: 585, w: 1776};
  return (
    <AbsoluteFill style={{backgroundColor: C.orange}}>
      <Split
        caption={
          <Caption
            index="02"
            label="Memory"
            headline="See exactly what is in memory."
            sub="Weights, context and overhead, down to the megabyte."
            color={C.ink}
            muted={C.ink}
          />
        }
      >
        <SlideIn distance={90 * u}>
          <Camera
            src="shots/models-serving-dark.png"
            width={w}
            height={h}
            from={{cx: 1120, cy: 800, w: 2240}}
            to={to}
            start={14}
            dur={44}
          />
        </SlideIn>
      </Split>
    </AbsoluteFill>
  );
};
