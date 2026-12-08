import React from 'react';
import {AbsoluteFill} from 'remotion';
import {Camera, FULL, MAIN, SlideIn} from '../components/Camera';
import {Caption} from '../components/Caption';
import {Split} from '../components/Split';
import {C, useLayout} from '../theme';

export const Palette: React.FC = () => {
  const {portrait, u} = useLayout();
  const w = (portrait ? 936 : 1144) * u;
  const view = portrait ? MAIN : FULL;
  const h = (w * 1600) / view.w;
  return (
    <AbsoluteFill style={{backgroundColor: C.gray}}>
      <Split
        caption={
          <Caption
            index="04"
            label="Shortcuts"
            headline="Command K for everything."
            sub="Go anywhere, load a model, stop it. One, two and three jump between pages."
            color={C.ink}
            muted={C.mutedOnLight}
          />
        }
      >
        <SlideIn distance={90 * u}>
          <Camera
            src="shots/palette-dark.png"
            width={w}
            height={h}
            from={view}
            to={portrait ? {cx: 1120, cy: 660, w: 1250} : {cx: 1120, cy: 660, w: 1300}}
            start={14}
            dur={48}
          />
        </SlideIn>
      </Split>
    </AbsoluteFill>
  );
};
