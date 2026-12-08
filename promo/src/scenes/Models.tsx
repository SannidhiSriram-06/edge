import React from 'react';
import {AbsoluteFill} from 'remotion';
import {Camera, FULL, MAIN, SlideIn} from '../components/Camera';
import {Caption} from '../components/Caption';
import {Split} from '../components/Split';
import {C, useLayout} from '../theme';

export const Models: React.FC = () => {
  const {portrait, u} = useLayout();
  const w = (portrait ? 936 : 1144) * u;
  const view = portrait ? MAIN : FULL;
  const h = (w * 1600) / view.w;
  return (
    <AbsoluteFill style={{backgroundColor: C.gray}}>
      <Split
        caption={
          <Caption
            index="01"
            label="Models"
            headline="Everything you downloaded, in one list."
            sub="Size, quantization, context and a speed estimate, before you load a thing."
            color={C.ink}
            muted={C.mutedOnLight}
          />
        }
      >
        <SlideIn distance={90 * u}>
          <Camera
            src="shots/models-idle-dark.png"
            width={w}
            height={h}
            from={view}
          />
        </SlideIn>
      </Split>
    </AbsoluteFill>
  );
};
