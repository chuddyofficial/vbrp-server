import { Box, createStyles, Group, Progress, Stack, Text } from '@mantine/core';
import React, { forwardRef } from 'react';
import CustomCheckbox from './CustomCheckbox';
import type { MenuItem } from '../../../typings';
import { isIconUrl } from '../../../utils/isIconUrl';
import { IconProp } from '@fortawesome/fontawesome-svg-core';
import LibIcon from '../../../components/LibIcon';

interface Props {
  item: MenuItem;
  index: number;
  scrollIndex: number;
  checked: boolean;
}

const useStyles = createStyles((theme, params: { iconColor?: string }) => ({
  /* Linha do menu de teclado — FILA contínua do painel (hairline entre
     filas, não cartões soltos); a SELEÇÃO (focus) é o estado brand:
     lavado tingido + costura à esquerda. */
  buttonContainer: {
    background: 'transparent',
    border: 'none',
    borderTop: '1px solid rgba(255, 255, 255, 0.045)',
    borderRadius: 0,
    padding: 0,
    height: 56,
    scrollMargin: 2,
    fontSize: 13,
    transition: 'background 130ms linear, box-shadow 130ms linear',
    '&:first-of-type': {
      borderTop: 'none',
    },
    '&:focus': {
      background: 'rgba(var(--apx-accent), 0.10)',
      boxShadow: 'inset 2px 0 0 rgb(var(--apx-accent))',
      outline: 'none',
    },
  },
  iconImage: {
    maxWidth: 26,
    borderRadius: 'var(--apx-radius-sm)',
  },
  buttonWrapper: {
    paddingLeft: 12,
    paddingRight: 12,
    height: '100%',
  },
  /* ladrilho do ícone */
  iconContainer: {
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    width: 32,
    height: 32,
    flexShrink: 0,
    background: 'rgb(var(--apx-s3))',
    border: '1px solid rgb(var(--apx-line-2))',
    borderRadius: 'var(--apx-radius-sm)',
  },
  icon: {
    fontSize: 16,
    color: params.iconColor || 'rgb(var(--apx-text-2))',
  },
  label: {
    color: 'rgb(var(--apx-text-3))',
    textTransform: 'uppercase',
    fontSize: 9.5,
    fontWeight: 700,
    letterSpacing: '0.12em',
    verticalAlign: 'middle',
  },
  chevronIcon: {
    fontSize: 12,
    color: 'rgb(var(--apx-text-4))',
  },
  scrollIndexValue: {
    color: 'rgb(var(--apx-text-2))',
    fontFamily: "'Geist Mono', monospace",
    fontVariantNumeric: 'tabular-nums',
    fontSize: 11.5,
    fontWeight: 600,
  },
  progressStack: {
    width: '100%',
    marginRight: 5,
  },
  progressLabel: {
    verticalAlign: 'middle',
    marginBottom: 5,
  },
}));

const ListItem = forwardRef<Array<HTMLDivElement | null>, Props>(({ item, index, scrollIndex, checked }, ref) => {
  const { classes } = useStyles({ iconColor: item.iconColor });

  return (
    <Box
      tabIndex={index}
      className={classes.buttonContainer}
      key={`item-${index}`}
      ref={(element: HTMLDivElement) => {
        if (ref)
          // @ts-ignore i cba
          return (ref.current = [...ref.current, element]);
      }}
    >
      <Group spacing={15} noWrap className={classes.buttonWrapper}>
        {item.icon && (
          <Box className={classes.iconContainer}>
            {typeof item.icon === 'string' && isIconUrl(item.icon) ? (
              <img src={item.icon} alt="Missing image" className={classes.iconImage} />
            ) : (
              <LibIcon
                icon={item.icon as IconProp}
                className={classes.icon}
                fixedWidth
                animation={item.iconAnimation}
              />
            )}
          </Box>
        )}
        {Array.isArray(item.values) ? (
          <Group position="apart" w="100%">
            <Stack spacing={0} justify="space-between">
              <Text className={classes.label}>{item.label}</Text>
              <Text>
                {typeof item.values[scrollIndex] === 'object'
                  ? // @ts-ignore for some reason even checking the type TS still thinks it's a string
                    item.values[scrollIndex].label
                  : item.values[scrollIndex]}
              </Text>
            </Stack>
            <Group spacing={1} position="center">
              <LibIcon icon="chevron-left" className={classes.chevronIcon} />
              <Text className={classes.scrollIndexValue}>
                {scrollIndex + 1}/{item.values.length}
              </Text>
              <LibIcon icon="chevron-right" className={classes.chevronIcon} />
            </Group>
          </Group>
        ) : item.checked !== undefined ? (
          <Group position="apart" w="100%">
            <Text>{item.label}</Text>
            <CustomCheckbox checked={checked}></CustomCheckbox>
          </Group>
        ) : item.progress !== undefined ? (
          <Stack className={classes.progressStack} spacing={0}>
            <Text className={classes.progressLabel}>{item.label}</Text>
            <Progress
              value={item.progress}
              color={item.colorScheme || 'apex.5'}
              size="sm"
              styles={() => ({
                root: {
                  backgroundColor: 'rgb(var(--apx-s1))',
                  boxShadow: 'inset 0 1px 2px rgba(0, 0, 0, 0.40)',
                },
              })}
            />
          </Stack>
        ) : (
          <Text>{item.label}</Text>
        )}
      </Group>
    </Box>
  );
});

export default React.memo(ListItem);
