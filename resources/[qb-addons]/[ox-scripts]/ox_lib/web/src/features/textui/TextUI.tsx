import React from 'react';
import { useNuiEvent } from '../../hooks/useNuiEvent';
import { Box, createStyles, Group } from '@mantine/core';
import ReactMarkdown from 'react-markdown';
import ScaleFade from '../../transitions/ScaleFade';
import remarkGfm from 'remark-gfm';
import type { TextUiPosition, TextUiProps } from '../../typings';
import MarkdownComponents from '../../config/MarkdownComponents';
import LibIcon from '../../components/LibIcon';
import { useApexSettings } from '../../theme/useApexSettings';

/*
  TextUI — Apex, com TRÊS estilos à escolha nas settings:
  · keycap  — o padrão universal "[E] Abrir garagem" é detetado e o [E]
    vira uma tecla física (relevo, bisel, mono) + costura brand no fundo
  · minimal — pill simples com o texto tal e qual, sem tecla nem costura
  · accent  — pill SÓLIDA na brand color, tinta por contraste, tecla invertida
  O wrapper cobre o ecrã inteiro só para alinhar — pointerEvents none é
  OBRIGATÓRIO, senão bloqueia o rato dos menus (lição do redesign anterior).
*/

/* "[E] Abrir" / "[F1] ..." — 1 a 3 caracteres dentro de parêntesis retos */
const KEY_PATTERN = /^\s*\[([^\]\s]{1,3})\]\s*([\s\S]*)$/;

const useStyles = createStyles(
  (theme, params: { position?: TextUiPosition; minimal?: boolean; accent?: boolean }) => ({
  wrapper: {
    height: '100%',
    width: '100%',
    position: 'absolute',
    pointerEvents: 'none',
    display: 'flex',
    alignItems:
      params.position === 'top-center' ? 'baseline' : params.position === 'bottom-center' ? 'flex-end' : 'center',
    justifyContent:
      params.position === 'right-center'
        ? 'flex-end'
        : params.position === 'left-center'
        ? 'flex-start'
        : 'center',
  },
  container: {
    position: 'relative',
    fontSize: 13,
    fontWeight: 600,
    letterSpacing: '-0.005em',
    padding: '9px 14px 10px',
    margin: 14,
    background: params.accent
      ? 'linear-gradient(180deg, rgb(var(--apx-accent-bright)) 0%, rgb(var(--apx-accent)) 100%)'
      : 'rgba(var(--apx-s2), var(--apx-alpha))',
    color: params.accent ? 'rgb(var(--apx-ink))' : 'rgb(var(--apx-text-1))',
    fontFamily: 'Geist, system-ui, sans-serif',
    border: params.accent ? '1px solid rgba(255, 255, 255, 0.20)' : '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius)',
    boxShadow: params.accent
      ? 'inset 0 1px 0 rgba(255, 255, 255, 0.25), var(--apx-glow), var(--apx-shadow-md)'
      : 'var(--apx-inner-light), var(--apx-shadow-md)',
    overflow: 'hidden',

    /* costura brand no fundo — a assinatura do prompt de interação */
    '&::after':
      params.minimal || params.accent
        ? {}
        : {
            content: '""',
            position: 'absolute',
            left: 0,
            right: 0,
            bottom: 0,
            height: 2,
            background:
              'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgba(var(--apx-accent), 0) 100%)',
          },
  },
  /* tecla física: topo claro, fundo com degrau — keycap, não badge.
     No estilo accent inverte-se: tecla translúcida sobre a cor sólida. */
  keycap: {
    flexShrink: 0,
    minWidth: 26,
    height: 26,
    padding: '0 7px',
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    fontFamily: "'Geist Mono', monospace",
    fontSize: 12,
    fontWeight: 700,
    color: 'rgb(var(--apx-ink))',
    background: params.accent
      ? 'rgba(255, 255, 255, 0.20)'
      : 'linear-gradient(180deg, rgb(var(--apx-accent-bright)) 0%, rgb(var(--apx-accent)) 100%)',
    border: params.accent ? '1px solid rgba(255, 255, 255, 0.35)' : '1px solid rgba(255, 255, 255, 0.16)',
    borderRadius: 6,
    boxShadow: params.accent
      ? 'inset 0 1px 0 rgba(255, 255, 255, 0.30), 0 2px 0 rgba(0, 0, 0, 0.25)'
      : 'inset 0 1px 0 rgba(255, 255, 255, 0.28), 0 2px 0 rgb(var(--apx-accent-deep)), 0 3px 8px rgba(0, 0, 0, 0.45)',
    textShadow: '0 1px 1px rgba(0, 0, 0, 0.25)',
  },
  iconTile: {
    flexShrink: 0,
    width: 26,
    height: 26,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 'var(--apx-radius-sm)',
    background: params.accent ? 'rgba(255, 255, 255, 0.16)' : 'rgba(var(--apx-accent), 0.12)',
    border: params.accent ? '1px solid rgba(255, 255, 255, 0.30)' : '1px solid rgba(var(--apx-accent), 0.28)',
    color: params.accent ? 'rgb(var(--apx-ink))' : 'rgb(var(--apx-accent-bright))',
    boxShadow: params.accent ? 'none' : 'var(--apx-glow-soft)',
    fontSize: 11,
  },
}));

const TextUI: React.FC = () => {
  const [data, setData] = React.useState<TextUiProps>({
    text: '',
    position: 'right-center',
  });
  const [visible, setVisible] = React.useState(false);
  const { textUIStyle } = useApexSettings();
  const minimal = textUIStyle === 'minimal';
  const accent = textUIStyle === 'accent';
  const { classes } = useStyles({ position: data.position, minimal, accent });

  useNuiEvent<TextUiProps>('textUi', (data) => {
    if (!data.position) data.position = 'right-center'; // Default right position
    setData(data);
    setVisible(true);
  });

  useNuiEvent('textUiHide', () => setVisible(false));

  const keyMatch = minimal ? null : KEY_PATTERN.exec(data.text || '');
  const keyLabel = keyMatch?.[1];
  const bodyText = keyMatch ? keyMatch[2] : data.text;

  return (
    <>
      <Box className={classes.wrapper}>
        <ScaleFade visible={visible}>
          <Box style={data.style} className={classes.container}>
            <Group spacing={10} noWrap>
              {data.icon && (
                <Box
                  className={classes.iconTile}
                  style={{
                    alignSelf: !data.alignIcon || data.alignIcon === 'center' ? 'center' : 'start',
                    ...(data.iconColor ? { color: data.iconColor } : {}),
                  }}
                >
                  <LibIcon icon={data.icon} fixedWidth animation={data.iconAnimation} />
                </Box>
              )}
              {keyLabel && <Box className={classes.keycap}>{keyLabel}</Box>}
              <ReactMarkdown components={MarkdownComponents} remarkPlugins={[remarkGfm]}>
                {bodyText}
              </ReactMarkdown>
            </Group>
          </Box>
        </ScaleFade>
      </Box>
    </>
  );
};

export default TextUI;
