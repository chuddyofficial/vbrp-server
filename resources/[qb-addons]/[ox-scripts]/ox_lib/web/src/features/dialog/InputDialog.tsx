import { Box, Button, Group, Modal, Stack } from '@mantine/core';
import React from 'react';
import LibIcon from '../../components/LibIcon';
import { useNuiEvent } from '../../hooks/useNuiEvent';
import { useLocales } from '../../providers/LocaleProvider';
import { fetchNui } from '../../utils/fetchNui';
import type { InputProps } from '../../typings';
import { OptionValue } from '../../typings';
import InputField from './components/fields/input';
import CheckboxField from './components/fields/checkbox';
import SelectField from './components/fields/select';
import NumberField from './components/fields/number';
import SliderField from './components/fields/slider';
import { useFieldArray, useForm } from 'react-hook-form';
import ColorField from './components/fields/color';
import DateField from './components/fields/date';
import TextareaField from './components/fields/textarea';
import TimeField from './components/fields/time';
import dayjs from 'dayjs';

export type FormValues = {
  test: {
    value: any;
  }[];
};

const InputDialog: React.FC = () => {
  const [fields, setFields] = React.useState<InputProps>({
    heading: '',
    rows: [{ type: 'input', label: '' }],
  });
  const [visible, setVisible] = React.useState(false);
  const { locale } = useLocales();
  const closeTimeout = React.useRef<number | null>(null);

  const form = useForm<{ test: { value: any }[] }>({});
  const fieldForm = useFieldArray({
    control: form.control,
    name: 'test',
  });

  useNuiEvent<InputProps>('openDialog', (data) => {
    if (closeTimeout.current) {
      clearTimeout(closeTimeout.current);
      closeTimeout.current = null;
    }
    form.reset();
    fieldForm.remove();

    setFields(data);
    setVisible(true);
    data.rows.forEach((row, index) => {
      fieldForm.insert(
        index,
        {
          value:
            row.type !== 'checkbox'
              ? row.type === 'date' || row.type === 'date-range' || row.type === 'time'
                ? // Set date to current one if default is set to true
                  row.default === true
                  ? new Date().getTime()
                  : Array.isArray(row.default)
                  ? row.default.map((date) => new Date(date).getTime())
                  : row.default && new Date(row.default).getTime()
                : row.default
              : row.checked,
        } || { value: null }
      );
      // Backwards compat with new Select data type
      if (row.type === 'select' || row.type === 'multi-select') {
        row.options = row.options.map((option) =>
          !option.label ? { ...option, label: option.value } : option
        ) as Array<OptionValue>;
      }
    });
  });

  useNuiEvent('closeInputDialog', () => handleClose(true));

  const handleClose = (dontPost?: boolean) => {
    setVisible(false);
    if (closeTimeout.current) {
      clearTimeout(closeTimeout.current);
    }
    closeTimeout.current = window.setTimeout(() => {
      form.reset();
      fieldForm.remove();
      closeTimeout.current = null;
      if (!dontPost) {
        fetchNui('inputData');
      }
    }, 200);
  };

  const onSubmit = form.handleSubmit((data) => {
    setVisible(false);
    const values: any[] = [];
    for (let i = 0; i < fields.rows.length; i++) {
      const row = fields.rows[i];

      if ((row.type === 'date' || row.type === 'date-range') && row.returnString) {
        if (!data.test[i]) continue;
        data.test[i].value = dayjs(data.test[i].value).format(row.format || 'DD/MM/YYYY');
      }
    }
    Object.values(data.test).forEach((obj: { value: any }) => values.push(obj.value));
    if (closeTimeout.current) {
      clearTimeout(closeTimeout.current);
    }
    closeTimeout.current = window.setTimeout(() => {
      form.reset();
      fieldForm.remove();
      closeTimeout.current = null;
      fetchNui('inputData', values);
    }, 200);
  });

  return (
    <>
      <Modal
        opened={visible}
        onClose={handleClose}
        centered
        closeOnEscape={fields.options?.allowCancel !== false}
        closeOnClickOutside={false}
        size={fields.options?.size || 'xs'}
        withCloseButton={false}
        overlayOpacity={0.5}
        transition="fade"
        exitTransitionDuration={150}
        padding={0}
      >
        {/* cabeçalho — mesma identidade da janela de settings */}
        <Box
          sx={{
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
          }}
        >
          <Box
            sx={{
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
            }}
          >
            <LibIcon icon="pen-to-square" fixedWidth />
          </Box>
          <Box sx={{ flex: 1, minWidth: 0 }}>
            <Box
              sx={{
                fontFamily: "'Geist Mono', monospace",
                fontSize: 9,
                fontWeight: 700,
                letterSpacing: '0.16em',
                textTransform: 'uppercase',
                color: 'rgb(var(--apx-text-4))',
                lineHeight: 1.4,
              }}
            >
              ox_lib · Input
            </Box>
            <Box
              sx={{
                fontFamily: 'Geist, system-ui, sans-serif',
                fontSize: 14.5,
                fontWeight: 700,
                letterSpacing: '-0.015em',
                lineHeight: 1.25,
                color: 'rgb(var(--apx-text-1))',
              }}
            >
              {fields.heading}
            </Box>
          </Box>
        </Box>
        <form onSubmit={onSubmit}>
          <Stack sx={{ padding: '12px 16px 14px' }}>
            {fieldForm.fields.map((item, index) => {
              const row = fields.rows[index];
              return (
                <React.Fragment key={item.id}>
                  {row.type === 'input' && (
                    <InputField
                      register={form.register(`test.${index}.value`, { required: row.required })}
                      row={row}
                      index={index}
                    />
                  )}
                  {row.type === 'checkbox' && (
                    <CheckboxField
                      register={form.register(`test.${index}.value`, { required: row.required })}
                      row={row}
                      index={index}
                    />
                  )}
                  {(row.type === 'select' || row.type === 'multi-select') && (
                    <SelectField row={row} index={index} control={form.control} />
                  )}
                  {row.type === 'number' && <NumberField control={form.control} row={row} index={index} />}
                  {row.type === 'slider' && <SliderField control={form.control} row={row} index={index} />}
                  {row.type === 'color' && <ColorField control={form.control} row={row} index={index} />}
                  {row.type === 'time' && <TimeField control={form.control} row={row} index={index} />}
                  {row.type === 'date' || row.type === 'date-range' ? (
                    <DateField control={form.control} row={row} index={index} />
                  ) : null}
                  {row.type === 'textarea' && (
                    <TextareaField
                      register={form.register(`test.${index}.value`, { required: row.required })}
                      row={row}
                      index={index}
                    />
                  )}
                </React.Fragment>
              );
            })}
          </Stack>
          {/* rodapé — kbd hints à esquerda, ações à direita */}
          <Box
            sx={{
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              gap: 10,
              padding: '11px 16px',
              background: 'rgba(var(--apx-s1), 0.6)',
              borderTop: '1px solid rgb(var(--apx-line-1))',
              fontFamily: "'Geist Mono', monospace",
            }}
          >
            <Box
              sx={{
                display: 'flex',
                alignItems: 'center',
                gap: 10,
                fontSize: 9,
                fontWeight: 600,
                letterSpacing: '0.08em',
                textTransform: 'uppercase',
                color: 'rgb(var(--apx-text-4))',
                '& span.kbd': {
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
              }}
            >
              {/* só os chips — o modal xs não tem largura para labels */}
              {fields.options?.allowCancel !== false && <span className="kbd">ESC</span>}
              <span className="kbd">↵</span>
            </Box>
            <Group spacing={8} noWrap>
              <Button
                uppercase
                variant="default"
                onClick={() => handleClose()}
                disabled={fields.options?.allowCancel === false}
              >
                {locale.ui.cancel}
              </Button>
              <Button uppercase variant="light" type="submit">
                {locale.ui.confirm}
              </Button>
            </Group>
          </Box>
        </form>
      </Modal>
    </>
  );
};

export default InputDialog;
