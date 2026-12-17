import { useNuiEvent } from '../../hooks/useNuiEvent';
import { toast, Toaster } from 'react-hot-toast';
import ReactMarkdown from 'react-markdown';
import { Box, createStyles, keyframes } from '@mantine/core';
import React from 'react';
import tinycolor from 'tinycolor2';
import type { NotificationProps } from '../../typings';
import MarkdownComponents from '../../config/MarkdownComponents';
import LibIcon from '../../components/LibIcon';
import { getSettings } from '../../theme/apex';

/*
  Notificações — Apex, com QUATRO estilos à escolha nas settings:
  · ticket  — ladrilho QUADRADO tingido + eyebrow mono do tipo + duração
  · seam    — costura vertical semântica à esquerda, sem eyebrow
  · compact — fila fina só com ícone + texto, para HUDs discretos
  · flood   — o cartão inteiro lavado na cor, ladrilho sólido
  O tipo default (inform) usa a BRAND COLOR do tema — segue o accent que o
  cliente escolher; error/success/warning mantêm as semânticas fixas.
*/

const useStyles = createStyles(() => ({
  container: {
    position: 'relative',
    display: 'flex',
    alignItems: 'center',
    gap: 10,
    width: 330,
    minHeight: 52,
    padding: '10px 12px 12px',
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    color: 'rgb(var(--apx-text-1))',
    border: '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius)',
    fontFamily: 'Geist, system-ui, sans-serif',
    boxShadow: 'var(--apx-inner-light), var(--apx-shadow-md)',
    overflow: 'hidden',
  },
  containerCompact: {
    width: 'fit-content',
    maxWidth: 330,
    minHeight: 0,
    padding: '8px 12px 9px',
  },
  /* ladrilho QUADRADO — não a coluna retangular */
  iconTile: {
    flexShrink: 0,
    width: 34,
    height: 34,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 'var(--apx-radius-sm)',
    fontSize: 13,
  },
  iconTileSm: {
    width: 26,
    height: 26,
    fontSize: 11,
  },
  content: {
    flex: 1,
    minWidth: 0,
  },
  eyebrow: {
    fontFamily: "'Geist Mono', monospace",
    fontSize: 9,
    fontWeight: 700,
    letterSpacing: '0.16em',
    textTransform: 'uppercase',
    lineHeight: 1.4,
    marginBottom: 2,
  },
  title: {
    fontWeight: 700,
    fontSize: 12.5,
    letterSpacing: '-0.01em',
    lineHeight: 1.35,
    color: 'rgb(var(--apx-text-1))',
  },
  description: {
    fontSize: 11.5,
    lineHeight: 1.45,
    color: 'rgb(var(--apx-text-2))',
    fontFamily: 'Geist, system-ui, sans-serif',
  },
  descriptionOnly: {
    fontSize: 12.5,
    lineHeight: 1.45,
    color: 'rgb(var(--apx-text-1))',
    fontFamily: 'Geist, system-ui, sans-serif',
  },
  seam: {
    position: 'absolute',
    left: 0,
    top: 0,
    bottom: 0,
    width: 2,
  },
  durationTrack: {
    position: 'absolute',
    left: 0,
    right: 0,
    bottom: 0,
    height: 2,
    background: 'rgba(var(--apx-text-1), 0.08)',
  },
  durationFill: {
    height: '100%',
    width: '100%',
    transformOrigin: 'left center',
  },
}));

const createAnimation = (from: string, to: string, visible: boolean) =>
  keyframes({
    from: { opacity: visible ? 0 : 1, transform: `translate${from}` },
    to: { opacity: visible ? 1 : 0, transform: `translate${to}` },
  });

const getAnimation = (visible: boolean, position: string) => {
  const animationOptions = visible ? '0.25s cubic-bezier(0.16, 1, 0.30, 1) forwards' : '0.35s ease-in forwards';
  let animation: { from: string; to: string };

  if (visible) {
    animation = position.includes('bottom') ? { from: 'Y(24px)', to: 'Y(0px)' } : { from: 'Y(-24px)', to: 'Y(0px)' };
  } else {
    if (position.includes('right')) {
      animation = { from: 'X(0px)', to: 'X(100%)' };
    } else if (position.includes('left')) {
      animation = { from: 'X(0px)', to: 'X(-100%)' };
    } else if (position === 'top-center') {
      animation = { from: 'Y(0px)', to: 'Y(-100%)' };
    } else if (position === 'bottom-center') {
      animation = { from: 'Y(0px)', to: 'Y(100%)' };
    } else {
      animation = { from: 'X(0px)', to: 'X(100%)' };
    }
  }

  return `${createAnimation(animation.from, animation.to, visible)} ${animationOptions}`;
};

/* barra de duração — escala em X para não re-medir layout */
const durationBar = keyframes({
  from: { transform: 'scaleX(1)' },
  to: { transform: 'scaleX(0)' },
});

/* default/inform = brand (var), semânticas fixas para os restantes */
const SEMANTIC_RGB: Record<string, string> = {
  error: 'var(--apx-error)',
  success: 'var(--apx-success)',
  warning: 'var(--apx-warning)',
  info: 'var(--apx-info)',
  inform: 'var(--apx-accent)',
};

const TYPE_LABEL: Record<string, string> = {
  error: 'Error',
  success: 'Success',
  warning: 'Warning',
  info: 'Info',
  inform: 'Notice',
};

const Notifications: React.FC = () => {
  const { classes, cx } = useStyles();

  useNuiEvent<NotificationProps>('notify', (data) => {
    if (!data.title && !data.description) return;

    const toastId = data.id?.toString();
    const duration = data.duration || 3000;

    let position = data.position || 'top-right';

    data.showDuration = data.showDuration !== undefined ? data.showDuration : true;

    // Backwards compat with old notifications
    switch (position) {
      case 'top':
        position = 'top-center';
        break;
      case 'bottom':
        position = 'bottom-center';
        break;
    }

    if (!data.icon) {
      switch (data.type) {
        case 'error':
          data.icon = 'circle-xmark';
          break;
        case 'success':
          data.icon = 'circle-check';
          break;
        case 'warning':
          data.icon = 'circle-exclamation';
          break;
        default:
          data.icon = 'circle-info';
          break;
      }
    }

    /* cor: custom do script > semântica do tipo > brand (default) */
    const semantic = SEMANTIC_RGB[data.type || 'inform'] || SEMANTIC_RGB.inform;
    const typeLabel = TYPE_LABEL[data.type || 'inform'] || TYPE_LABEL.inform;
    const accentCss = data.iconColor ? tinycolor(data.iconColor).toRgbString() : `rgb(${semantic})`;

    /* estilo escolhido nas settings — lido no momento do notify */
    const style = getSettings().notifyStyle;
    const compact = style === 'compact';
    const flood = style === 'flood';

    const tileBg = flood
      ? accentCss
      : data.iconColor
      ? tinycolor(data.iconColor).setAlpha(0.12).toRgbString()
      : `rgba(${semantic}, 0.12)`;
    const tileBorder = flood
      ? 'rgba(255, 255, 255, 0.22)'
      : data.iconColor
      ? tinycolor(data.iconColor).setAlpha(0.28).toRgbString()
      : `rgba(${semantic}, 0.28)`;
    /* no flood o ícone assenta em cor sólida — a tinta decide-se pela cor */
    const tileInk = flood ? (tinycolor(accentCss).isLight() ? '#0A0A0B' : '#FFFFFF') : accentCss;
    const floodSx = flood
      ? {
          background: `linear-gradient(180deg, rgba(${semantic}, 0.20) 0%, rgba(${semantic}, 0.10) 100%), rgba(var(--apx-s2), var(--apx-alpha))`,
          borderColor: `rgba(${semantic}, 0.40)`,
        }
      : {};

    toast.custom(
      (t) => (
        <Box
          sx={{
            animation: getAnimation(t.visible, position),
            ...floodSx,
            ...data.style,
          }}
          className={cx(classes.container, { [classes.containerCompact]: compact })}
        >
          {style === 'seam' && <Box className={classes.seam} sx={{ background: accentCss }} />}
          {data.icon && (
            <Box
              className={cx(classes.iconTile, { [classes.iconTileSm]: compact })}
              sx={{
                background: tileBg,
                border: `1px solid ${tileBorder}`,
                color: tileInk,
                alignSelf: !data.alignIcon || data.alignIcon === 'center' ? 'center' : 'flex-start',
              }}
            >
              <LibIcon icon={data.icon} fixedWidth animation={data.iconAnimation} />
            </Box>
          )}
          <div className={classes.content}>
            {style === 'ticket' && (
              <Box className={classes.eyebrow} sx={{ color: accentCss }}>
                {typeLabel}
              </Box>
            )}
            {data.title && <p className={classes.title}>{data.title}</p>}
            {data.description && (
              <ReactMarkdown
                components={MarkdownComponents}
                className={`${!data.title ? classes.descriptionOnly : classes.description} description`}
              >
                {data.description}
              </ReactMarkdown>
            )}
          </div>
          {data.showDuration && (
            <div className={classes.durationTrack}>
              <Box
                className={classes.durationFill}
                sx={{
                  background: accentCss,
                  boxShadow: `0 0 8px ${accentCss}`,
                  animation: `${durationBar} linear forwards`,
                  animationDuration: `${duration}ms`,
                }}
              />
            </div>
          )}
        </Box>
      ),
      {
        id: toastId,
        duration: duration,
        position: position,
      }
    );
  });

  return <Toaster />;
};

export default Notifications;
