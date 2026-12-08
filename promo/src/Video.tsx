import React from 'react';
import {AbsoluteFill, Sequence, Series} from 'remotion';
import {Wipe, WIPE_FRAMES} from './components/Wipe';
import {Chat} from './scenes/Chat';
import {End} from './scenes/End';
import {Hook} from './scenes/Hook';
import {Honest} from './scenes/Honest';
import {Memory} from './scenes/Memory';
import {Models} from './scenes/Models';
import {Name} from './scenes/Name';
import {Palette} from './scenes/Palette';
import {Themes} from './scenes/Themes';
import {C} from './theme';

// Scene lengths in frames at 30 fps.
export const SCENES = {hook: 105, name: 90, models: 150, memory: 165, chat: 195, palette: 120, themes: 96, honest: 120, end: 105};
export const TOTAL = Object.values(SCENES).reduce((sum, frames) => sum + frames, 0);

const at = (...scenes: (keyof typeof SCENES)[]) => scenes.reduce((sum, name) => sum + SCENES[name], 0);

export const EdgeVideo: React.FC = () => (
  <AbsoluteFill style={{backgroundColor: C.ink}}>
    <Series>
      <Series.Sequence durationInFrames={SCENES.hook} name="Hook"><Hook /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.name} name="Name"><Name /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.models} name="Models"><Models /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.memory} name="Memory"><Memory /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.chat} name="Chat"><Chat /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.palette} name="Palette"><Palette /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.themes} name="Themes"><Themes /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.honest} name="Honest"><Honest /></Series.Sequence>
      <Series.Sequence durationInFrames={SCENES.end} name="End"><End /></Series.Sequence>
    </Series>
    {/* Solid wipes hide three of the cuts; the others are plain cuts. */}
    <Sequence from={at('hook') - WIPE_FRAMES / 2} durationInFrames={WIPE_FRAMES} name="Wipe: hook to name">
      <Wipe color={C.orange} />
    </Sequence>
    <Sequence from={at('hook', 'name', 'models', 'memory', 'chat', 'palette', 'themes') - WIPE_FRAMES / 2} durationInFrames={WIPE_FRAMES} name="Wipe: themes to honest">
      <Wipe color={C.paper} />
    </Sequence>
    <Sequence from={at('hook', 'name', 'models', 'memory', 'chat', 'palette', 'themes', 'honest') - WIPE_FRAMES / 2} durationInFrames={WIPE_FRAMES} name="Wipe: honest to end">
      <Wipe color={C.ink} />
    </Sequence>
  </AbsoluteFill>
);
