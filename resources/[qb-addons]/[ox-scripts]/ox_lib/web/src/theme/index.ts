import { MantineThemeOverride } from '@mantine/core';

/*
  Mantine → Apex.
  Uma passagem global que pinta TODOS os componentes internos (modais, inputs,
  selects, sliders, datas, checkboxes) com as custom properties do tema.
  Cores passadas como strings var(--apx-*) — o emotion serializa uma vez e as
  mudanças de tema são só o browser a re-resolver variáveis.

  A escala `dark` leva os neutros Apex reais como fallback para qualquer
  interno do Mantine que faça contas com cores (rgba(theme.colors...)).
*/

const withAlpha = (v: string, a: number) => `rgba(${v}, ${a})`;

const ACCENT = 'var(--apx-accent)';

export const theme: MantineThemeOverride = {
  colorScheme: 'dark',
  fontFamily: "Geist, system-ui, -apple-system, 'Segoe UI', sans-serif",
  fontFamilyMonospace: "'Geist Mono', Consolas, monospace",
  primaryColor: 'apex',
  primaryShade: 5,
  defaultRadius: 'md',
  radius: { xs: 4, sm: 5, md: 8, lg: 10, xl: 14 },
  shadows: {
    xs: '0 2px 8px rgba(0, 0, 0, 0.40)',
    sm: '0 2px 8px rgba(0, 0, 0, 0.40)',
    md: '0 8px 24px -6px rgba(0, 0, 0, 0.55), 0 2px 6px rgba(0, 0, 0, 0.35)',
    lg: '0 20px 50px -12px rgba(0, 0, 0, 0.65), 0 4px 12px rgba(0, 0, 0, 0.40)',
    xl: '0 44px 96px -20px rgba(0, 0, 0, 0.78), 0 8px 24px -8px rgba(0, 0, 0, 0.55)',
  },
  colors: {
    /* rampa apex estática (fallback p/ internals que calculam tons) */
    apex: [
      '#D6DFFF', '#B0C1FF', '#859BFF', '#5C7AFF', '#3D68FF',
      '#1F5EFF', '#0048F0', '#003FD1', '#0035AF', '#002B8E',
    ],
    /* neutros Apex no lugar da escala dark do Mantine */
    dark: [
      '#F4F4F5', // 0 texto primário
      '#B2B2B3', // 1
      '#8B8B8D', // 2 texto secundário
      '#636366', // 3 faint
      '#38383C', // 4 line-3
      '#2A2A2D', // 5 line-2 / s4
      '#1A1A1B', // 6 cartão
      '#131314', // 7 sidebar
      '#0A0A0B', // 8 canvas
      '#060607', // 9
    ],
  },
  components: {
    Modal: {
      styles: {
        root: { fontFamily: 'Geist, system-ui, sans-serif' },
        overlay: {
          /* sem blur — só tinta (CEF!) */
          background: 'rgba(6, 6, 7, 0.68) !important',
        },
        modal: {
          background: `rgba(var(--apx-s2), var(--apx-alpha))`,
          border: '1px solid var(--apx-edge)',
          borderRadius: 'var(--apx-radius-lg)',
          boxShadow: 'var(--apx-inner-light), var(--apx-shadow-xl)',
          /* sem padding aqui — os dialogs são full-bleed (header/rodapé
             próprios) e passam padding={0} no componente */
          overflow: 'hidden',
        },
        header: { marginBottom: 12 },
        title: {
          width: '100%',
          color: 'rgb(var(--apx-text-1))',
          fontWeight: 700,
          fontSize: 15,
          letterSpacing: '-0.018em',
        },
      },
    },
    Button: {
      /* O Mantine não expõe data-variant no DOM — o variant só chega nos
         params da função de styles, por isso tem de ser função. */
      styles: (_theme: any, params: any) => {
        const brand = params?.variant === 'light';
        return {
          root: {
            border: brand ? '1px solid rgba(255,255,255,0.14)' : '1px solid rgb(var(--apx-line-2))',
            borderRadius: 'var(--apx-radius-sm)',
            backgroundColor: brand ? `rgb(${ACCENT})` : withAlpha('var(--apx-s3)', 0.85),
            boxShadow: brand
              ? 'inset 0 1px 0 rgba(255,255,255,0.18), var(--apx-glow)'
              : 'inset 0 1px 0 rgba(255,255,255,0.04)',
            color: brand ? 'rgb(var(--apx-ink))' : 'rgb(var(--apx-text-1))',
            fontWeight: brand ? 700 : 600,
            fontSize: 12.5,
            letterSpacing: '-0.005em',
            transition: 'background 130ms linear, border-color 130ms linear, transform 130ms ease, box-shadow 130ms linear',
            '&:hover': brand
              ? { backgroundColor: 'rgb(var(--apx-accent-hover))', transform: 'translateY(-1px)' }
              : { backgroundColor: 'rgb(var(--apx-s4))', borderColor: 'rgb(var(--apx-line-3))' },
            '&:active': { transform: 'translateY(1px)' },
          },
        };
      },
    },
    /* Inputs — poço recuado, focus brand com anel (regra Apex) */
    Input: {
      styles: {
        input: {
          backgroundColor: 'rgb(var(--apx-s1))',
          border: '1px solid rgb(var(--apx-line-2))',
          borderRadius: 'var(--apx-radius-sm)',
          boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40)',
          color: 'rgb(var(--apx-text-1))',
          transition: 'border-color 130ms linear, box-shadow 130ms linear',
          '&::placeholder': { color: 'rgb(var(--apx-text-4))' },
          '&:focus, &:focus-within': {
            borderColor: `rgb(${ACCENT})`,
            boxShadow: `inset 0 1px 2px rgba(0,0,0,0.40), 0 0 0 2px ${withAlpha(ACCENT, 0.15)}`,
          },
        },
        icon: { color: 'rgb(var(--apx-text-3))' },
      },
    },
    InputWrapper: {
      styles: {
        label: {
          color: 'rgb(var(--apx-text-3))',
          fontSize: 10,
          fontWeight: 700,
          letterSpacing: '0.12em',
          textTransform: 'uppercase',
          marginBottom: 6,
        },
        description: { color: 'rgb(var(--apx-text-3))', fontSize: 11.5 },
        error: { color: 'rgb(var(--apx-error))' },
        required: { color: 'rgb(var(--apx-accent-bright))' },
      },
    },
    Select: {
      styles: {
        dropdown: {
          backgroundColor: 'rgb(var(--apx-s2))',
          border: '1px solid rgb(var(--apx-line-2))',
          borderRadius: 'var(--apx-radius)',
          boxShadow: 'var(--apx-shadow-lg)',
        },
        item: {
          borderRadius: 'var(--apx-radius-sm)',
          color: 'rgb(var(--apx-text-1))',
          fontSize: 12.5,
          '&[data-hovered]': { backgroundColor: 'rgb(var(--apx-s3))' },
          '&[data-selected]': {
            backgroundColor: withAlpha(ACCENT, 0.12),
            color: 'rgb(var(--apx-text-1))',
            boxShadow: `inset 2px 0 0 rgb(${ACCENT})`,
            '&:hover': { backgroundColor: withAlpha(ACCENT, 0.18) },
          },
        },
      },
    },
    MultiSelect: {
      styles: {
        dropdown: {
          backgroundColor: 'rgb(var(--apx-s2))',
          border: '1px solid rgb(var(--apx-line-2))',
          borderRadius: 'var(--apx-radius)',
          boxShadow: 'var(--apx-shadow-lg)',
        },
        item: {
          borderRadius: 'var(--apx-radius-sm)',
          color: 'rgb(var(--apx-text-1))',
          '&[data-hovered]': { backgroundColor: 'rgb(var(--apx-s3))' },
          '&[data-selected]': { backgroundColor: withAlpha(ACCENT, 0.12) },
        },
        value: {
          backgroundColor: withAlpha(ACCENT, 0.12),
          border: `1px solid ${withAlpha(ACCENT, 0.3)}`,
          color: 'rgb(var(--apx-accent-soft))',
        },
      },
    },
    Slider: {
      styles: {
        track: { backgroundColor: 'rgba(var(--apx-text-1), 0.13)', height: 4 },
        bar: { backgroundColor: `rgb(${ACCENT})`, boxShadow: `0 0 8px ${withAlpha(ACCENT, 0.65)}` },
        thumb: {
          width: 14,
          height: 14,
          backgroundColor: 'rgb(var(--apx-text-1))',
          border: `3px solid rgb(${ACCENT})`,
          boxShadow: 'var(--apx-shadow-sm)',
        },
        label: {
          backgroundColor: 'rgb(var(--apx-s3))',
          border: '1px solid rgb(var(--apx-line-2))',
          color: 'rgb(var(--apx-text-1))',
          fontFamily: "'Geist Mono', monospace",
          fontSize: 10.5,
        },
        markLabel: { color: 'rgb(var(--apx-text-4))', fontSize: 10 },
      },
    },
    Checkbox: {
      styles: {
        input: {
          backgroundColor: 'rgb(var(--apx-s1))',
          border: '1px solid rgb(var(--apx-line-2))',
          borderRadius: 4,
          '&:checked': { backgroundColor: `rgb(${ACCENT})`, borderColor: `rgb(${ACCENT})` },
        },
        label: { color: 'rgb(var(--apx-text-1))', fontSize: 12.5 },
      },
    },
    ColorInput: {
      styles: {
        dropdown: {
          backgroundColor: 'rgb(var(--apx-s2))',
          border: '1px solid rgb(var(--apx-line-2))',
          boxShadow: 'var(--apx-shadow-lg)',
        },
      },
    },
    Tooltip: {
      styles: {
        tooltip: {
          backgroundColor: 'rgb(var(--apx-s3))',
          border: '1px solid rgb(var(--apx-line-2))',
          borderRadius: 'var(--apx-radius-sm)',
          boxShadow: 'var(--apx-shadow-md)',
          color: 'rgb(var(--apx-text-1))',
          fontSize: 11.5,
        },
      },
    },
    Progress: {
      styles: {
        root: { backgroundColor: 'rgb(var(--apx-s1))', boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40)' },
        bar: { backgroundColor: `rgb(${ACCENT})` },
      },
    },
    Divider: {
      styles: { root: { borderTopColor: 'rgb(var(--apx-line-1)) !important' } },
    },
  },
};
