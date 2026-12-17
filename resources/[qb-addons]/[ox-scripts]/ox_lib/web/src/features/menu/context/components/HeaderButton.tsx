import { Button, createStyles } from '@mantine/core';
import { IconProp } from '@fortawesome/fontawesome-svg-core';
import LibIcon from '../../../../components/LibIcon';

interface Props {
  icon: IconProp;
  canClose?: boolean;
  iconSize: number;
  handleClick: () => void;
}

const useStyles = createStyles((theme, params: { canClose?: boolean }) => ({
  button: {
    borderRadius: 'var(--apx-radius)',
    flex: '1 15%',
    alignSelf: 'stretch',
    height: 'auto',
    textAlign: 'center',
    justifyContent: 'center',
    padding: 2,
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    border: '1px solid var(--apx-edge)',
    boxShadow: 'var(--apx-inner-light), var(--apx-shadow-sm)',
    '&:hover': {
      background: 'rgb(var(--apx-s3))',
      borderColor: 'rgb(var(--apx-line-3))',
    },
  },
  root: {
    border: 'none',
  },
  label: {
    color: params.canClose === false ? 'rgb(var(--apx-text-4))' : 'rgb(var(--apx-text-2))',
  },
}));

const HeaderButton: React.FC<Props> = ({ icon, canClose, iconSize, handleClick }) => {
  const { classes } = useStyles({ canClose });

  return (
    <Button
      variant="default"
      className={classes.button}
      classNames={{ label: classes.label, root: classes.root }}
      disabled={canClose === false}
      onClick={handleClick}
    >
      <LibIcon icon={icon} fontSize={iconSize} fixedWidth />
    </Button>
  );
};

export default HeaderButton;
