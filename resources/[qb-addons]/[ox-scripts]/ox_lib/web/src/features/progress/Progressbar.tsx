import React from 'react';
import { Box, createStyles, keyframes, Text } from '@mantine/core';
import { useNuiEvent } from '../../hooks/useNuiEvent';
import { fetchNui } from '../../utils/fetchNui';
import ScaleFade from '../../transitions/ScaleFade';
import type { ProgressbarProps } from '../../typings';
import { useApexSettings } from '../../theme/useApexSettings';

/*
  Progress bar — Apex, com QUATRO estilos à escolha nas settings:
  · blades  — rail de lâminas inclinadas (máscara + skew) + contador % mono
  · classic — cartão com trilho recuado arredondado + fill brand com glow
  · slim    — barra fina flutuante sem cartão, para HUDs minimalistas
  · pips    — segmentos arredondados que acendem com o contador
  A máscara das lâminas corta o box-shadow — glow só fora do elemento
  mascarado.
*/

const PIP_COUNT = 14;

const fillAnim = keyframes({
  from: { transform: 'scaleX(0)' },
  to: { transform: 'scaleX(1)' },
});

/* lâminas: 7px acesas, 4px de intervalo */
const BLADES =
  'repeating-linear-gradient(90deg, #000 0px, #000 7px, transparent 7px, transparent 11px)';

const useStyles = createStyles(() => ({
  wrapper: {
    width: '100%',
    height: '20%',
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    bottom: 0,
    position: 'absolute',
    pointerEvents: 'none',
  },
  /* ---- blades ---- */
  container: {
    position: 'relative',
    width: 420,
    padding: '10px 14px 13px',
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    border: '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'var(--apx-inner-light), var(--apx-shadow-md)',
    overflow: 'hidden',
    '&::before': {
      content: '""',
      position: 'absolute',
      top: 0,
      left: 0,
      right: 0,
      height: 2,
      background:
        'linear-gradient(90deg, rgba(var(--apx-accent), 0) 0%, rgb(var(--apx-accent)) 50%, rgba(var(--apx-accent), 0) 100%)',
    },
  },
  topRow: {
    display: 'flex',
    alignItems: 'baseline',
    justifyContent: 'space-between',
    gap: 12,
    marginBottom: 8,
  },
  eyebrowLabel: {
    minWidth: 0,
    textOverflow: 'ellipsis',
    overflow: 'hidden',
    whiteSpace: 'nowrap',
    fontFamily: "'Geist Mono', monospace",
    fontSize: 10.5,
    fontWeight: 700,
    letterSpacing: '0.14em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-text-3))',
  },
  percent: {
    flexShrink: 0,
    display: 'inline-flex',
    alignItems: 'baseline',
    fontFamily: "'Geist Mono', monospace",
    fontVariantNumeric: 'tabular-nums',
    fontSize: 18,
    fontWeight: 700,
    lineHeight: 1,
    color: 'rgb(var(--apx-text-1))',
  },
  /* fixed width + right-aligned so the counter never jumps as it goes
     0 → 10 → 100 (single digits like "0" stay properly aligned). */
  percentNum: {
    display: 'inline-block',
    minWidth: '2ch',
    textAlign: 'right',
  },
  percentSign: {
    fontSize: 11,
    color: 'rgb(var(--apx-text-4))',
    marginLeft: 1,
  },
  rail: {
    position: 'relative',
    height: 14,
    transform: 'skewX(-14deg)',
    margin: '0 5px',
  },
  bladesTrack: {
    position: 'absolute',
    inset: 0,
    background: 'rgb(var(--apx-s1))',
    boxShadow: 'inset 0 1px 2px rgba(0, 0, 0, 0.45)',
    maskImage: BLADES,
    WebkitMaskImage: BLADES,
  },
  bladesFill: {
    position: 'absolute',
    inset: 0,
    transformOrigin: 'left center',
    background:
      'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgb(var(--apx-accent-bright)) 100%)',
    maskImage: BLADES,
    WebkitMaskImage: BLADES,
  },
  /* ---- classic ---- */
  classicContainer: {
    width: 360,
    padding: '10px 12px 12px',
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    border: '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'var(--apx-inner-light), var(--apx-shadow-md)',
  },
  classicRow: {
    display: 'flex',
    alignItems: 'baseline',
    justifyContent: 'space-between',
    gap: 12,
    marginBottom: 8,
  },
  classicLabel: {
    minWidth: 0,
    textOverflow: 'ellipsis',
    overflow: 'hidden',
    whiteSpace: 'nowrap',
    fontFamily: 'Geist, system-ui, sans-serif',
    fontSize: 12.5,
    fontWeight: 600,
    letterSpacing: '-0.005em',
    color: 'rgb(var(--apx-text-1))',
  },
  classicPercent: {
    flexShrink: 0,
    fontFamily: "'Geist Mono', monospace",
    fontVariantNumeric: 'tabular-nums',
    fontSize: 11.5,
    fontWeight: 600,
    color: 'rgb(var(--apx-text-3))',
  },
  classicTrack: {
    height: 6,
    borderRadius: 999,
    background: 'rgb(var(--apx-s1))',
    boxShadow: 'inset 0 1px 2px rgba(0, 0, 0, 0.40)',
    overflow: 'hidden',
  },
  classicFill: {
    height: '100%',
    borderRadius: 999,
    transformOrigin: 'left center',
    background: 'rgb(var(--apx-accent))',
    boxShadow: '0 0 10px rgba(var(--apx-accent), 0.70)',
  },
  /* ---- slim ---- */
  slimWrap: {
    width: 320,
    textAlign: 'center',
  },
  slimLabel: {
    marginBottom: 7,
    fontFamily: 'Geist, system-ui, sans-serif',
    fontSize: 12.5,
    fontWeight: 600,
    color: 'rgb(var(--apx-text-1))',
    textShadow: '0 1px 2px rgba(0, 0, 0, 0.9), 0 2px 8px rgba(0, 0, 0, 0.6)',
  },
  slimTrack: {
    height: 4,
    borderRadius: 999,
    background: 'rgba(var(--apx-s4), 0.85)',
    boxShadow: '0 1px 3px rgba(0, 0, 0, 0.5)',
    overflow: 'hidden',
  },
  slimFill: {
    height: '100%',
    borderRadius: 999,
    transformOrigin: 'left center',
    background:
      'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgb(var(--apx-accent-bright)) 100%)',
    boxShadow: '0 0 8px rgba(var(--apx-accent), 0.8)',
  },
  /* ---- pips ---- */
  pipsRow: {
    display: 'flex',
    gap: 4,
  },
  pip: {
    flex: 1,
    height: 10,
    borderRadius: 3,
    background: 'rgb(var(--apx-s1))',
    boxShadow: 'inset 0 1px 2px rgba(0, 0, 0, 0.40)',
    transition: 'background 120ms linear, box-shadow 120ms linear',
    '&[data-lit="true"]': {
      background: 'linear-gradient(180deg, rgb(var(--apx-accent-bright)) 0%, rgb(var(--apx-accent)) 100%)',
      boxShadow: '0 0 8px rgba(var(--apx-accent), 0.55), inset 0 1px 0 rgba(255, 255, 255, 0.25)',
    },
  },
}));

const Progressbar: React.FC = () => {
  const { classes } = useStyles();
  const { progressStyle } = useApexSettings();
  const [visible, setVisible] = React.useState(false);
  const [label, setLabel] = React.useState('');
  const [duration, setDuration] = React.useState(0);
  const [percent, setPercent] = React.useState(0);
  const intervalRef = React.useRef<number | null>(null);

  const stopCounter = () => {
    if (intervalRef.current) {
      clearInterval(intervalRef.current);
      intervalRef.current = null;
    }
  };

  useNuiEvent('progressCancel', () => {
    stopCounter();
    setVisible(false);
  });

  useNuiEvent<ProgressbarProps>('progress', (data) => {
    stopCounter();
    setVisible(true);
    setLabel(data.label);
    setDuration(data.duration);
    setPercent(0);
    /* contador 0→100 em passos de 1% — mesmo esquema do circle progress */
    const step = data.duration * 0.01;
    intervalRef.current = window.setInterval(() => {
      setPercent((prev) => {
        const next = prev + 1;
        if (next >= 100) stopCounter();
        return next > 100 ? 100 : next;
      });
    }, step);
  });

  const onDone = () => {
    stopCounter();
    setVisible(false);
  };

  const fillSx = {
    animation: `${fillAnim} linear forwards`,
    animationDuration: `${duration}ms`,
  };

  return (
    <>
      <Box className={classes.wrapper}>
        <ScaleFade visible={visible} onExitComplete={() => fetchNui('progressComplete')}>
          {progressStyle === 'blades' ? (
            <Box className={classes.container}>
              <Box className={classes.topRow}>
                <Text className={classes.eyebrowLabel}>{label}</Text>
                <Text className={classes.percent}>
                  <span className={classes.percentNum}>{percent}</span>
                  <span className={classes.percentSign}>%</span>
                </Text>
              </Box>
              <Box className={classes.rail}>
                <Box className={classes.bladesTrack} />
                <Box className={classes.bladesFill} onAnimationEnd={onDone} sx={fillSx} />
              </Box>
            </Box>
          ) : progressStyle === 'classic' ? (
            <Box className={classes.classicContainer}>
              <Box className={classes.classicRow}>
                <Text className={classes.classicLabel}>{label}</Text>
                <Text className={classes.classicPercent}>
                <span className={classes.percentNum}>{percent}</span>%
              </Text>
              </Box>
              <Box className={classes.classicTrack}>
                <Box className={classes.classicFill} onAnimationEnd={onDone} sx={fillSx} />
              </Box>
            </Box>
          ) : progressStyle === 'pips' ? (
            <Box className={classes.classicContainer}>
              <Box className={classes.classicRow}>
                <Text className={classes.classicLabel}>{label}</Text>
                <Text className={classes.classicPercent}>
                <span className={classes.percentNum}>{percent}</span>%
              </Text>
              </Box>
              <Box className={classes.pipsRow}>
                {Array.from({ length: PIP_COUNT }, (_, i) => (
                  <Box key={i} className={classes.pip} data-lit={i < Math.round((percent / 100) * PIP_COUNT)} />
                ))}
              </Box>
              {/* relógio invisível — mantém o fim exato via onAnimationEnd */}
              <Box onAnimationEnd={onDone} sx={{ ...fillSx, height: 0, opacity: 0 }} />
            </Box>
          ) : (
            <Box className={classes.slimWrap}>
              <Text className={classes.slimLabel}>{label}</Text>
              <Box className={classes.slimTrack}>
                <Box className={classes.slimFill} onAnimationEnd={onDone} sx={fillSx} />
              </Box>
            </Box>
          )}
        </ScaleFade>
      </Box>
    </>
  );
};

export default Progressbar;
