import { Box, createStyles, Group, HoverCard, Image, Progress, Stack, Text } from '@mantine/core';
import ReactMarkdown from 'react-markdown';
import { ContextMenuProps, Option } from '../../../../typings';
import { fetchNui } from '../../../../utils/fetchNui';
import { isIconUrl } from '../../../../utils/isIconUrl';
import { IconProp } from '@fortawesome/fontawesome-svg-core';
import MarkdownComponents from '../../../../config/MarkdownComponents';
import LibIcon from '../../../../components/LibIcon';

const openMenu = (id: string | undefined) => {
  fetchNui<ContextMenuProps>('openContext', { id: id, back: false });
};

const clickContext = (id: string) => {
  fetchNui('clickContext', id);
};

/*
  Linha do context menu — Apex: FILA de painel, não botão-cartão.
  Hairline entre filas, ladrilho de ícone que acende, hover = lavado
  brand + costura à esquerda (o azul é estado, e "debaixo do rato" é
  estado).
*/

const useStyles = createStyles((theme, params: { disabled?: boolean; readOnly?: boolean }, getRef) => ({
  row: {
    display: 'flex',
    alignItems: 'stretch',
    width: '100%',
    padding: '0 0 0 12px',
    background: 'transparent',
    border: 'none',
    borderTop: '1px solid rgba(255, 255, 255, 0.045)',
    textAlign: 'left',
    fontFamily: 'Geist, system-ui, sans-serif',
    cursor: params.disabled || params.readOnly ? 'default' : 'pointer',
    transition: 'background 120ms linear, box-shadow 120ms linear',
    '&:first-of-type': {
      borderTop: 'none',
    },
    '&:hover': {
      background:
        params.disabled || params.readOnly ? 'transparent' : 'rgba(var(--apx-accent), 0.07)',
      boxShadow:
        params.disabled || params.readOnly ? 'none' : 'inset 2px 0 0 rgb(var(--apx-accent))',
    },
    [`&:hover .${getRef('iconTile')}`]:
      params.disabled || params.readOnly
        ? {}
        : {
            background: 'rgba(var(--apx-accent), 0.12)',
            borderColor: 'rgba(var(--apx-accent), 0.28)',
            color: 'rgb(var(--apx-accent-bright))',
          },
    [`&:hover .${getRef('arrow')}`]: {
      color: params.disabled || params.readOnly ? undefined : 'rgb(var(--apx-accent-bright))',
      transform: params.disabled || params.readOnly ? 'none' : 'translateX(2px)',
    },
  },
  arrow: {
    ref: getRef('arrow'),
    flexShrink: 0,
    display: 'flex',
    alignItems: 'center',
    paddingRight: 12,
    color: 'rgb(var(--apx-text-4))',
    transition: 'color 120ms linear, transform 130ms var(--apx-emph)',
  },
  body: {
    flex: 1,
    minWidth: 0,
    padding: '9px 10px 9px 0',
  },
  titleRow: {
    gap: 9,
    flexWrap: 'nowrap',
  },
  /* ladrilho quadrado que acende em brand no hover da fila */
  iconTile: {
    ref: getRef('iconTile'),
    flexShrink: 0,
    width: 26,
    height: 26,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    background: params.disabled ? 'rgba(var(--apx-s3), 0.5)' : 'rgb(var(--apx-s3))',
    border: '1px solid rgb(var(--apx-line-2))',
    borderRadius: 'var(--apx-radius-sm)',
    color: params.disabled ? 'rgb(var(--apx-text-4))' : 'rgb(var(--apx-text-2))',
    fontSize: 11,
    transition: 'background 120ms linear, border-color 120ms linear, color 120ms linear',
  },
  iconImage: {
    maxWidth: 22,
    borderRadius: 3,
  },
  titleText: {
    minWidth: 0,
    overflowWrap: 'break-word',
    fontWeight: 600,
    fontSize: 12.5,
    letterSpacing: '-0.008em',
    color: params.disabled ? 'rgb(var(--apx-text-4))' : 'rgb(var(--apx-text-1))',
    whiteSpace: 'pre-wrap',
  },
  description: {
    marginTop: 2,
    color: params.disabled ? 'rgba(var(--apx-text-4), 0.8)' : 'rgb(var(--apx-text-3))',
    fontSize: 11.5,
    lineHeight: 1.45,
  },
  progressTrack: {
    marginTop: 6,
    height: 4,
    borderRadius: 999,
    background: 'rgb(var(--apx-s1))',
    boxShadow: 'inset 0 1px 2px rgba(0, 0, 0, 0.4)',
    overflow: 'hidden',
  },
  progressFill: {
    height: '100%',
    borderRadius: 999,
    background: 'rgb(var(--apx-accent))',
  },
  dropdown: {
    padding: 10,
    background: 'rgb(var(--apx-s2))',
    border: '1px solid rgb(var(--apx-line-2))',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'var(--apx-inner-light), var(--apx-shadow-lg)',
    color: 'rgb(var(--apx-text-1))',
    fontSize: 12.5,
    maxWidth: 256,
    width: 'fit-content',
  },
}));

const ContextButton: React.FC<{
  option: [string, Option];
}> = ({ option }) => {
  const button = option[1];
  const buttonKey = option[0];
  const { classes } = useStyles({ disabled: button.disabled, readOnly: button.readOnly });

  return (
    <>
      <HoverCard
        position="right-start"
        disabled={button.disabled || !(button.metadata || button.image)}
        openDelay={200}
      >
        <HoverCard.Target>
          <Box
            component="button"
            className={classes.row}
            disabled={button.disabled}
            onClick={() =>
              !button.disabled && !button.readOnly
                ? button.menu
                  ? openMenu(button.menu)
                  : clickContext(buttonKey)
                : null
            }
          >
            <Box className={classes.body}>
              {(button.title || Number.isNaN(+buttonKey)) && (
                <Group className={classes.titleRow}>
                  {button?.icon && (
                    <Box className={classes.iconTile}>
                      {typeof button.icon === 'string' && isIconUrl(button.icon) ? (
                        <img src={button.icon} className={classes.iconImage} alt="Missing img" />
                      ) : (
                        <LibIcon
                          icon={button.icon as IconProp}
                          fixedWidth
                          style={{ color: button.iconColor }}
                          animation={button.iconAnimation}
                        />
                      )}
                    </Box>
                  )}
                  <Text className={classes.titleText}>
                    <ReactMarkdown components={MarkdownComponents}>{button.title || buttonKey}</ReactMarkdown>
                  </Text>
                </Group>
              )}
              {button.description && (
                <Text className={classes.description}>
                  <ReactMarkdown components={MarkdownComponents}>{button.description}</ReactMarkdown>
                </Text>
              )}
              {button.progress !== undefined && (
                <Box className={classes.progressTrack}>
                  <Box className={classes.progressFill} sx={{ width: `${button.progress}%` }} />
                </Box>
              )}
            </Box>
            {(button.menu || button.arrow) && button.arrow !== false && (
              <Box className={classes.arrow}>
                <LibIcon icon="chevron-right" fixedWidth />
              </Box>
            )}
          </Box>
        </HoverCard.Target>
        <HoverCard.Dropdown className={classes.dropdown}>
          {button.image && <Image src={button.image} />}
          {Array.isArray(button.metadata) ? (
            button.metadata.map(
              (
                metadata: string | { label: string; value?: any; progress?: number; colorScheme?: string },
                index: number
              ) => (
                <>
                  <Text key={`context-metadata-${index}`}>
                    {typeof metadata === 'string' ? `${metadata}` : `${metadata.label}: ${metadata?.value ?? ''}`}
                  </Text>

                  {typeof metadata === 'object' && metadata.progress !== undefined && (
                    <Progress
                      value={metadata.progress}
                      size="sm"
                      color={metadata.colorScheme || button.colorScheme || 'dark.3'}
                    />
                  )}
                </>
              )
            )
          ) : (
            <>
              {typeof button.metadata === 'object' &&
                Object.entries(button.metadata).map((metadata: { [key: string]: any }, index) => (
                  <Text key={`context-metadata-${index}`}>
                    {metadata[0]}: {metadata[1]}
                  </Text>
                ))}
            </>
          )}
        </HoverCard.Dropdown>
      </HoverCard>
    </>
  );
};

export default ContextButton;
