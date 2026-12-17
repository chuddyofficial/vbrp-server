import { Box, Slider, Text } from '@mantine/core';
import { ISlider } from '../../../../typings/dialog';
import { Control, useController } from 'react-hook-form';
import { FormValues } from '../../InputDialog';

interface Props {
  row: ISlider;
  index: number;
  control: Control<FormValues>;
}

const SliderField: React.FC<Props> = (props) => {
  const controller = useController({
    name: `test.${props.index}.value`,
    control: props.control,
    defaultValue: props.row.default ?? props.row.min ?? 0,
  });

  return (
    <Box>
      {/* mesmo estilo eyebrow dos labels do InputWrapper, para consistência */}
      <Text
        sx={{
          color: 'rgb(var(--apx-text-3))',
          fontSize: 10,
          fontWeight: 700,
          letterSpacing: '0.12em',
          textTransform: 'uppercase',
          marginBottom: 6,
        }}
      >
        {props.row.label}
      </Text>
      <Slider
        mb={10}
        value={controller.field.value}
        name={controller.field.name}
        ref={controller.field.ref}
        onBlur={controller.field.onBlur}
        onChange={controller.field.onChange}
        defaultValue={props.row.default ?? props.row.min ?? 0}
        min={props.row.min}
        max={props.row.max}
        step={props.row.step}
        disabled={props.row.disabled}
        marks={[
          // String() so a min of 0 stays truthy — Mantine skips the styled
          // markLabel for a falsy (0) label and dumps a raw, unstyled "0".
          { value: props.row.min ?? 0, label: String(props.row.min ?? 0) },
          { value: props.row.max ?? 100, label: String(props.row.max ?? 100) },
        ]}
      />
    </Box>
  );
};

export default SliderField;
