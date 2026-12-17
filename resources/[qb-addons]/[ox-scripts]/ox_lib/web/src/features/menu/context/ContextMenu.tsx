import { useNuiEvent } from '../../../hooks/useNuiEvent';
import { Box, createStyles, Text } from '@mantine/core';
import { useEffect, useState } from 'react';
import { ContextMenuProps } from '../../../typings';
import ContextButton from './components/ContextButton';
import { fetchNui } from '../../../utils/fetchNui';
import ReactMarkdown from 'react-markdown';
import ScaleFade from '../../../transitions/ScaleFade';
import MarkdownComponents from '../../../config/MarkdownComponents';
import LibIcon from '../../../components/LibIcon';

const openMenu = (id: string | undefined) => {
  fetchNui<ContextMenuProps>('openContext', { id: id, back: true });
};

/*
  Context menu — Apex: UM painel, não uma pilha de caixas.
  Cabeçalho com eyebrow + título + contador mono dentro do próprio painel,
  costura brand a separar, e as opções como filas contínuas com hairlines
  e índices numerados — command palette, não lista de botões.
*/

const useStyles = createStyles(() => ({
  container: {
    position: 'absolute',
    top: '15%',
    right: '25%',
    width: 330,
    height: 580,
    fontFamily: 'Geist, system-ui, sans-serif',
  },
  panel: {
    display: 'flex',
    flexDirection: 'column',
    maxHeight: 580,
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    border: '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius-lg)',
    boxShadow: 'var(--apx-inner-light), var(--apx-shadow-lg)',
    overflow: 'hidden',
  },
  header: {
    position: 'relative',
    flexShrink: 0,
    padding: '10px 12px 9px 14px',
    display: 'flex',
    alignItems: 'center',
    gap: 8,
    /* costura brand a fechar o cabeçalho */
    '&::after': {
      content: '""',
      position: 'absolute',
      left: 0,
      right: 0,
      bottom: 0,
      height: 2,
      background:
        'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgba(var(--apx-accent), 0.35) 40%, rgba(var(--apx-accent), 0) 100%)',
    },
  },
  headText: {
    flex: 1,
    minWidth: 0,
  },
  eyebrow: {
    fontFamily: "'Geist Mono', monospace",
    fontSize: 9,
    fontWeight: 700,
    letterSpacing: '0.16em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-text-4))',
    lineHeight: 1.4,
  },
  title: {
    color: 'rgb(var(--apx-text-1))',
    fontWeight: 700,
    fontSize: 14,
    letterSpacing: '-0.01em',
    lineHeight: 1.3,
    overflow: 'hidden',
    textOverflow: 'ellipsis',
    whiteSpace: 'nowrap',
  },
  headBtn: {
    flexShrink: 0,
    width: 26,
    height: 26,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    background: 'transparent',
    border: '1px solid transparent',
    borderRadius: 'var(--apx-radius-sm)',
    color: 'rgb(var(--apx-text-3))',
    cursor: 'pointer',
    transition: 'background 130ms linear, color 130ms linear, border-color 130ms linear',
    '&:hover': {
      background: 'rgb(var(--apx-s3))',
      borderColor: 'rgb(var(--apx-line-2))',
      color: 'rgb(var(--apx-text-1))',
    },
    '&:disabled': {
      color: 'rgb(var(--apx-text-4))',
      cursor: 'default',
      '&:hover': { background: 'transparent', borderColor: 'transparent' },
    },
  },
  list: {
    overflowY: 'scroll',
    /* fade no fim — overflow cortado a seco lê-se como partido */
    maskImage: 'linear-gradient(180deg, #000 0%, #000 calc(100% - 24px), transparent 100%)',
  },
}));

const ContextMenu: React.FC = () => {
  const { classes } = useStyles();
  const [visible, setVisible] = useState(false);
  const [contextMenu, setContextMenu] = useState<ContextMenuProps>({
    title: '',
    options: { '': { description: '', metadata: [] } },
  });

  const closeContext = () => {
    if (contextMenu.canClose === false) return;
    setVisible(false);
    fetchNui('closeContext');
  };

  // Hides the context menu on ESC
  useEffect(() => {
    if (!visible) return;

    const keyHandler = (e: KeyboardEvent) => {
      if (['Escape'].includes(e.code)) closeContext();
    };

    window.addEventListener('keydown', keyHandler);

    return () => window.removeEventListener('keydown', keyHandler);
  }, [visible]);

  useNuiEvent('hideContext', () => setVisible(false));

  useNuiEvent<ContextMenuProps>('showContext', async (data) => {
    if (visible) {
      setVisible(false);
      await new Promise((resolve) => setTimeout(resolve, 100));
    }
    setContextMenu(data);
    setVisible(true);
  });

  return (
    <Box className={classes.container}>
      <ScaleFade visible={visible}>
        <Box className={classes.panel}>
          <Box className={classes.header}>
            {contextMenu.menu && (
              <button className={classes.headBtn} onClick={() => openMenu(contextMenu.menu)}>
                <LibIcon icon="chevron-left" fontSize={14} fixedWidth />
              </button>
            )}
            <Box className={classes.headText}>
              <Text className={classes.eyebrow}>Context</Text>
              <Text className={classes.title}>
                <ReactMarkdown components={MarkdownComponents}>{contextMenu.title}</ReactMarkdown>
              </Text>
            </Box>
            <button
              className={classes.headBtn}
              disabled={contextMenu.canClose === false}
              onClick={closeContext}
            >
              <LibIcon icon="xmark" fontSize={15} fixedWidth />
            </button>
          </Box>
          <Box className={classes.list}>
            {Object.entries(contextMenu.options).map((option, index) => (
              <ContextButton option={option} key={`context-item-${index}`} />
            ))}
          </Box>
        </Box>
      </ScaleFade>
    </Box>
  );
};

export default ContextMenu;
