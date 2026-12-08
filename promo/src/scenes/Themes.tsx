import React from 'react';
import {AbsoluteFill, Sequence} from 'remotion';
import {Camera, FULL, MAIN, SlideIn} from '../components/Camera';
import {Caption} from '../components/Caption';
import {Split} from '../components/Split';
import {C, useLayout} from '../theme';

// Dark window on paper, then a hard cut to the light window on ink: the background inverts with the theme.
export const Themes: React.FC = () => {
  const {portrait, u} = useLayout();
  const w = (portrait ? 936 : 1144) * u;
  const view = portrait ? MAIN : FULL;
  const h = (w * 1600) / view.w;
  const half = (dark: boolean) => (
    <AbsoluteFill style={{backgroundColor: dark ? C.paper : C.ink}}>
      <Split
        caption={
          <Caption
            index="05"
            label="Themes"
            headline={dark ? 'Dark, if you like.' : 'Or light.'}
            sub="Follows your system, or pick one in Settings."
            color={dark ? C.ink : C.paper}
            muted={dark ? C.mutedOnLight : C.mutedOnDark}
          />
        }
      >
        <Camera
          src={dark ? 'shots/models-idle-dark.png' : 'shots/models-idle-light.png'}
          width={w}
          height={h}
          from={view}
        />
      </Split>
    </AbsoluteFill>
  );
  return (
    <AbsoluteFill>
      <Sequence from={0} durationInFrames={48} layout="none">
        <SlideIn distance={0}>{half(true)}</SlideIn>
      </Sequence>
      <Sequence from={48} layout="none">
        {half(false)}
      </Sequence>
    </AbsoluteFill>
  );
};
