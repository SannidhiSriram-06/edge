import React from 'react';
import {Composition} from 'remotion';
import {EdgeVideo, TOTAL} from './Video';

export const RemotionRoot: React.FC = () => (
  <>
    <Composition id="EdgeWide" component={EdgeVideo} width={1920} height={1080} fps={30} durationInFrames={TOTAL} />
    <Composition id="EdgeTall" component={EdgeVideo} width={1080} height={1920} fps={30} durationInFrames={TOTAL} />
  </>
);
