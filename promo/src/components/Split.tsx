import React from 'react';
import {AbsoluteFill} from 'remotion';
import {useLayout} from '../theme';

// Caption beside the shot on a wide frame; caption above the shot on a tall one.
export const Split: React.FC<{caption: React.ReactNode; children: React.ReactNode}> = ({caption, children}) => {
  const {portrait, u} = useLayout();
  if (portrait) {
    return (
      <AbsoluteFill style={{padding: `${250 * u}px ${72 * u}px ${300 * u}px`, display: 'flex', flexDirection: 'column'}}>
        <div>{caption}</div>
        <div style={{flex: 1, display: 'flex', alignItems: 'center'}}>{children}</div>
      </AbsoluteFill>
    );
  }
  return (
    <AbsoluteFill style={{padding: `0 ${96 * u}px`, display: 'flex', flexDirection: 'row', alignItems: 'center', gap: 64 * u}}>
      <div style={{width: 520 * u, flexShrink: 0}}>{caption}</div>
      <div style={{flex: 1, display: 'flex', justifyContent: 'flex-end'}}>{children}</div>
    </AbsoluteFill>
  );
};
