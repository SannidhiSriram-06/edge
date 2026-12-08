import React from 'react';
import {F, useLayout} from '../theme';
import {Line} from './Line';

export const Caption: React.FC<{
  index: string;
  label: string;
  headline: string;
  sub: string;
  color: string;
  muted: string;
  at?: number;
}> = ({index, label, headline, sub, color, muted, at = 0}) => {
  const {portrait, u} = useLayout();
  return (
    <div>
      <Line
        at={at}
        style={{font: `500 ${(portrait ? 30 : 22) * u}px/1.2 ${F.mono}`, letterSpacing: '0.1em', textTransform: 'uppercase', color: muted}}
      >
        {index} / {label}
      </Line>
      <Line
        at={at + 6}
        style={{
          marginTop: 20 * u,
          font: `600 ${(portrait ? 92 : 68) * u}px/1.04 ${F.sans}`,
          letterSpacing: '-0.025em',
          color,
        }}
      >
        {headline}
      </Line>
      <Line
        at={at + 14}
        style={{marginTop: 26 * u, font: `400 ${(portrait ? 40 : 28) * u}px/1.35 ${F.sans}`, color: muted}}
      >
        {sub}
      </Line>
    </div>
  );
};
