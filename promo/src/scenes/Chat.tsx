import React from 'react';
import {AbsoluteFill, Sequence} from 'remotion';
import {Camera, FULL, MAIN, SlideIn} from '../components/Camera';
import {Caption} from '../components/Caption';
import {Split} from '../components/Split';
import {C, useLayout} from '../theme';

// Three hard cuts: empty chat, thinking with a live speed readout, the finished reply with its stats line.
export const Chat: React.FC = () => {
  const {portrait, u} = useLayout();
  const w = (portrait ? 936 : 1144) * u;
  const view = portrait ? MAIN : FULL;
  const h = (w * 1600) / view.w;
  const to = portrait ? {cx: 1290, cy: 700, w: 1600} : {cx: 1290, cy: 700, w: 1700};
  const shot = (src: string, dur: number, push?: typeof to) => (
    <Camera src={src} width={w} height={h} from={view} to={push ?? view} start={4} dur={dur} />
  );
  return (
    <AbsoluteFill style={{backgroundColor: C.paper}}>
      <Split
        caption={
          <Caption
            index="03"
            label="Chat"
            headline="Every reply shows its speed."
            sub="Prefill, decode and time to first token, right under the answer."
            color={C.ink}
            muted={C.mutedOnLight}
          />
        }
      >
        <SlideIn distance={90 * u}>
          <div style={{position: 'relative', width: w, height: h}}>
            <Sequence from={0} durationInFrames={48} layout="none">
              {shot('shots/chat-empty-dark.png', 40)}
            </Sequence>
            <Sequence from={48} durationInFrames={54} layout="none">
              {shot('shots/chat-thinking-dark.png', 40)}
            </Sequence>
            <Sequence from={102} layout="none">
              {shot('shots/chat-reply-b-dark.png', 60, to)}
            </Sequence>
          </div>
        </SlideIn>
      </Split>
    </AbsoluteFill>
  );
};
