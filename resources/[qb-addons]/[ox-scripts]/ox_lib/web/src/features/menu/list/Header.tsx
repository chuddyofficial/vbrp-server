import { Box, createStyles, Text } from '@mantine/core';
import React from 'react';

/* Cabeçalho do menu de teclado — eyebrow mono + título + posição "02/05"
   em chip mono à direita, com costura brand a fechar em baixo. */
const useStyles = createStyles(() => ({
  container: {
    position: 'relative',
    background: 'rgba(var(--apx-s1), var(--apx-alpha))',
    boxShadow: 'var(--apx-inner-light)',
    height: 52,
    width: '100%',
    display: 'flex',
    alignItems: 'center',
    gap: 10,
    padding: '0 12px 0 14px',
    overflow: 'hidden',
    fontFamily: 'Geist, system-ui, sans-serif',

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
  heading: {
    fontSize: 14.5,
    fontWeight: 700,
    letterSpacing: '-0.015em',
    lineHeight: 1.25,
    color: 'rgb(var(--apx-text-1))',
    overflow: 'hidden',
    textOverflow: 'ellipsis',
    whiteSpace: 'nowrap',
  },
}));

const Header: React.FC<{ title: string }> = ({ title }) => {
  const { classes } = useStyles();

  return (
    <Box className={classes.container}>
      <Box className={classes.headText}>
        <Text className={classes.eyebrow}>Menu</Text>
        <Text className={classes.heading}>{title}</Text>
      </Box>
    </Box>
  );
};

export default React.memo(Header);
