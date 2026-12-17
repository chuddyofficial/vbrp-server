import React from 'react';
import { Box, createStyles, keyframes, Stack, Text } from '@mantine/core';
import { useNuiEvent } from '../../hooks/useNuiEvent';
import { fetchNui } from '../../utils/fetchNui';
import ScaleFade from '../../transitions/ScaleFade';
import type { CircleProgressbarProps } from '../../typings';
import { useApexSettings } from '../../theme/useApexSettings';

/*
  Circle progress — Apex, com TRÊS estilos à escolha nas settings:
  · ticks — anel segmentado: uma <mask> SVG com círculo tracejado corta a
    pista e o fill, e o strokeDashoffset acende os ticks um a um
  · solid — anel contínuo clássico
  · thin  — anel fino elegante, discreto
*/

const SIZE = 96;
const R = 38;
const C = 2 * Math.PI * R; // ≈ 238.76

const ringFill = keyframes({
  from: { strokeDashoffset: C },
  to: { strokeDashoffset: 0 },
});

const useStyles = createStyles((theme, params: { position: 'middle' | 'bottom'; duration: number }) => ({
  container: {
    width: '100%',
    height: params.position === 'middle' ? '100%' : '20%',
    bottom: 0,
    position: 'absolute',
    display: 'flex',
    justifyContent: 'center',
    alignItems: 'center',
    pointerEvents: 'none',
  },
  wrapper: {
    marginTop: params.position === 'middle' ? 25 : undefined,
  },
  ring: {
    position: 'relative',
    width: SIZE,
    height: SIZE,
  },
  fillCircle: {
    filter: 'drop-shadow(0 0 5px rgba(var(--apx-accent), 0.55))',
    animation: `${ringFill} linear forwards`,
    animationDuration: `${params.duration}ms`,
  },
  center: {
    position: 'absolute',
    inset: 0,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    fontFamily: "'Geist Mono', monospace",
    fontWeight: 700,
    fontSize: 15,
    fontVariantNumeric: 'tabular-nums',
    textShadow: '0 1px 2px rgba(0, 0, 0, 0.9)',
    color: 'rgb(var(--apx-text-1))',
  },
  label: {
    marginTop: 6,
    textAlign: 'center',
    fontFamily: "'Geist Mono', monospace",
    fontSize: 10.5,
    fontWeight: 700,
    letterSpacing: '0.14em',
    textTransform: 'uppercase',
    textShadow: '0 1px 2px rgba(0, 0, 0, 0.9), 0 2px 8px rgba(0, 0, 0, 0.6)',
    color: 'rgb(var(--apx-text-2))',
    height: 25,
  },
}));

const CircleProgressbar: React.FC = () => {
  const [visible, setVisible] = React.useState(false);
  const [progressDuration, setProgressDuration] = React.useState(0);
  const [position, setPosition] = React.useState<'middle' | 'bottom'>('middle');
  const [value, setValue] = React.useState(0);
  const [label, setLabel] = React.useState('');
  const { circleStyle } = useApexSettings();
  const { classes } = useStyles({ position, duration: progressDuration });

  useNuiEvent('progressCancel', () => {
    setValue(99);
    setVisible(false);
  });

  useNuiEvent<CircleProgressbarProps>('circleProgress', (data) => {
    if (visible) return;
    setVisible(true);
    setValue(0);
    setLabel(data.label || '');
    setProgressDuration(data.duration);
    setPosition(data.position || 'middle');
    const onePercent = data.duration * 0.01;
    const updateProgress = setInterval(() => {
      setValue((previousValue) => {
        const newValue = previousValue + 1;
        newValue >= 100 && clearInterval(updateProgress);
        return newValue;
      });
    }, onePercent);
  });

  return (
    <>
      <Stack spacing={0} className={classes.container}>
        <ScaleFade visible={visible} onExitComplete={() => fetchNui('progressComplete')}>
          <Stack spacing={0} align="center" className={classes.wrapper}>
            <Box className={classes.ring}>
              <svg width={SIZE} height={SIZE}>
                <defs>
                  {/* círculo tracejado = os ticks; corta pista E fill */}
                  <mask id="apx-ring-ticks">
                    <circle
                      cx={SIZE / 2}
                      cy={SIZE / 2}
                      r={R}
                      fill="none"
                      stroke="#fff"
                      strokeWidth={12}
                      strokeDasharray="3 2.4"
                    />
                  </mask>
                </defs>
                <g mask={circleStyle === 'ticks' ? 'url(#apx-ring-ticks)' : undefined}>
                  <circle
                    cx={SIZE / 2}
                    cy={SIZE / 2}
                    r={R}
                    fill="none"
                    stroke="rgb(var(--apx-s3))"
                    strokeWidth={circleStyle === 'thin' ? 3.5 : 9}
                  />
                  <circle
                    className={classes.fillCircle}
                    cx={SIZE / 2}
                    cy={SIZE / 2}
                    r={R}
                    fill="none"
                    stroke="rgb(var(--apx-accent))"
                    strokeWidth={circleStyle === 'thin' ? 3.5 : 9}
                    strokeLinecap={circleStyle === 'thin' ? 'round' : undefined}
                    strokeDasharray={C}
                    strokeDashoffset={C}
                    transform={`rotate(-90 ${SIZE / 2} ${SIZE / 2})`}
                    onAnimationEnd={() => setVisible(false)}
                  />
                </g>
              </svg>
              <Box className={classes.center}>{value}%</Box>
            </Box>
            {label && <Text className={classes.label}>{label}</Text>}
          </Stack>
        </ScaleFade>
      </Stack>
    </>
  );
};

export default CircleProgressbar;
