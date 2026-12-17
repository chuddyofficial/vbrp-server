import { Button, createStyles, Group, Modal } from '@mantine/core';
import { useState } from 'react';
import ReactMarkdown from 'react-markdown';
import { useNuiEvent } from '../../hooks/useNuiEvent';
import { fetchNui } from '../../utils/fetchNui';
import { useLocales } from '../../providers/LocaleProvider';
import remarkGfm from 'remark-gfm';
import type { AlertProps } from '../../typings';
import MarkdownComponents from '../../config/MarkdownComponents';
import LibIcon from '../../components/LibIcon';

/*
  Alert dialog — Apex: mesma identidade da janela de settings.
  Cabeçalho com ladrilho de ícone + eyebrow mono + título, costura brand,
  e rodapé com os kbd ENTER/ESC ao lado dos botões — um produto, não um
  Modal default do Mantine.
*/

const useStyles = createStyles(() => ({
  header: {
    position: 'relative',
    display: 'flex',
    alignItems: 'center',
    gap: 10,
    padding: '14px 16px 12px',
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
  iconTile: {
    flexShrink: 0,
    width: 32,
    height: 32,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 'var(--apx-radius-sm)',
    background: 'rgba(var(--apx-accent), 0.12)',
    border: '1px solid rgba(var(--apx-accent), 0.28)',
    color: 'rgb(var(--apx-accent-bright))',
    boxShadow: 'var(--apx-glow-soft)',
    fontSize: 13,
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
    fontFamily: 'Geist, system-ui, sans-serif',
    fontSize: 14.5,
    fontWeight: 700,
    letterSpacing: '-0.015em',
    lineHeight: 1.25,
    color: 'rgb(var(--apx-text-1))',
    '& p': { margin: 0 },
  },
  body: {
    padding: '12px 16px 14px',
    fontFamily: 'Geist, system-ui, sans-serif',
    fontSize: 12.5,
    lineHeight: 1.55,
    color: 'rgb(var(--apx-text-2))',
    '& p': { margin: 0 },
    '& p + p': { marginTop: 6 },
  },
  footer: {
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: 10,
    padding: '11px 16px',
    background: 'rgba(var(--apx-s1), 0.6)',
    borderTop: '1px solid rgb(var(--apx-line-1))',
  },
  hints: {
    display: 'flex',
    alignItems: 'center',
    gap: 10,
    fontFamily: "'Geist Mono', monospace",
    fontSize: 9,
    fontWeight: 600,
    letterSpacing: '0.08em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-text-4))',
  },
  kbd: {
    display: 'inline-block',
    padding: '1px 5px',
    marginRight: 4,
    background: 'rgb(var(--apx-s3))',
    border: '1px solid rgb(var(--apx-line-2))',
    borderRadius: 4,
    boxShadow: 'inset 0 1px 0 rgba(255, 255, 255, 0.06)',
    color: 'rgb(var(--apx-text-3))',
    fontSize: 9,
  },
}));

const AlertDialog: React.FC = () => {
  const { locale } = useLocales();
  const { classes } = useStyles();
  const [opened, setOpened] = useState(false);
  const [dialogData, setDialogData] = useState<AlertProps>({
    header: '',
    content: '',
  });

  const closeAlert = (button: string) => {
    setOpened(false);
    fetchNui('closeAlert', button);
  };

  useNuiEvent('sendAlert', (data: AlertProps) => {
    setDialogData(data);
    setOpened(true);
  });

  useNuiEvent('closeAlertDialog', () => {
    setOpened(false);
  });

  return (
    <>
      <Modal
        opened={opened}
        centered={dialogData.centered}
        size={dialogData.size || 'md'}
        overflow={dialogData.overflow ? 'inside' : 'outside'}
        closeOnClickOutside={false}
        onClose={() => {
          setOpened(false);
          closeAlert('cancel');
        }}
        withCloseButton={false}
        overlayOpacity={0.5}
        exitTransitionDuration={150}
        transition="fade"
        padding={0}
      >
        <div className={classes.header}>
          <div className={classes.iconTile}>
            <LibIcon icon="circle-exclamation" fixedWidth />
          </div>
          <div className={classes.headText}>
            <div className={classes.eyebrow}>ox_lib · Confirm</div>
            <div className={classes.title}>
              <ReactMarkdown components={MarkdownComponents}>{dialogData.header}</ReactMarkdown>
            </div>
          </div>
        </div>
        <div className={classes.body}>
          <ReactMarkdown
            remarkPlugins={[remarkGfm]}
            components={{
              ...MarkdownComponents,
              img: ({ ...props }) => <img style={{ maxWidth: '100%', maxHeight: '100%' }} {...props} />,
            }}
          >
            {dialogData.content}
          </ReactMarkdown>
        </div>
        <div className={classes.footer}>
          <div className={classes.hints}>
            {dialogData.cancel && (
              <span>
                <span className={classes.kbd}>ESC</span>
                {locale.ui.cancel}
              </span>
            )}
            <span>
              <span className={classes.kbd}>↵</span>
              {locale.ui.confirm}
            </span>
          </div>
          <Group spacing={8}>
            {dialogData.cancel && (
              <Button uppercase variant="default" onClick={() => closeAlert('cancel')}>
                {dialogData.labels?.cancel || locale.ui.cancel}
              </Button>
            )}
            <Button uppercase variant="light" data-autofocus onClick={() => closeAlert('confirm')}>
              {dialogData.labels?.confirm || locale.ui.confirm}
            </Button>
          </Group>
        </div>
      </Modal>
    </>
  );
};

export default AlertDialog;
