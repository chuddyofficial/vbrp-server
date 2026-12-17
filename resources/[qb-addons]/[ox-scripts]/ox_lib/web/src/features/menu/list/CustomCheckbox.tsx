import { Checkbox, createStyles } from '@mantine/core';

const useStyles = createStyles(() => ({
  root: {
    display: 'flex',
    alignItems: 'center',
  },
  input: {
    backgroundColor: 'rgb(var(--apx-s1))',
    border: '1px solid rgb(var(--apx-line-2))',
    boxShadow: 'inset 0 1px 2px rgba(0, 0, 0, 0.40)',
    '&:checked': {
      backgroundColor: 'rgb(var(--apx-accent))',
      borderColor: 'rgba(255, 255, 255, 0.14)',
      boxShadow: 'inset 0 1px 0 rgba(255, 255, 255, 0.18), var(--apx-glow-soft)',
    },
  },
  inner: {
    '> svg > path': {
      fill: 'rgb(var(--apx-ink))',
    },
  },
}));

const CustomCheckbox: React.FC<{ checked: boolean }> = ({ checked }) => {
  const { classes } = useStyles();
  return (
    <Checkbox
      checked={checked}
      size="md"
      classNames={{ root: classes.root, input: classes.input, inner: classes.inner }}
    />
  );
};

export default CustomCheckbox;
