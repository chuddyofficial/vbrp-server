import { createStyles } from '@mantine/core';
import { useEffect, useState } from 'react';
import { useNuiEvent } from '../../hooks/useNuiEvent';
import { fetchNui } from '../../utils/fetchNui';
import LibIcon from '../../components/LibIcon';
import {
  applyTheme,
  contrastGrade,
  contrastRatio,
  DEFAULT_SETTINGS,
  inkOnHex,
  NotifyPosition,
  PRESETS,
  resolveVars,
  sanitize,
  ThemeSettings,
} from '../../theme/apex';

/*
  /oxlibsettings — janela CENTRAL retangular (padrão do design system Apex):
  navegação à esquerda, conteúdo, preview vivo à direita, acções no rodapé.
  Como TODA a interface lê var(--apx-*), o live-apply é literalmente a UI
  inteira do servidor a mudar enquanto se arrasta um slider.
*/

type Tab = 'themes' | 'colors' | 'interface' | 'styles' | 'notifications' | 'server';

interface CustomTheme extends ThemeSettings {
  id: string;
  label: string;
}

const CUSTOM_KEY = 'apx_oxlib_custom_themes_v1';

const readCustom = (): CustomTheme[] => {
  try {
    const raw = window.localStorage.getItem(CUSTOM_KEY);
    const list = raw ? JSON.parse(raw) : [];
    return Array.isArray(list) ? list.slice(0, 15) : [];
  } catch {
    return [];
  }
};

const writeCustom = (list: CustomTheme[]) => {
  try {
    window.localStorage.setItem(CUSTOM_KEY, JSON.stringify(list.slice(0, 15)));
  } catch {
    /* sem storage */
  }
};

const SWATCHES = [
  '#1F5EFF', '#4E9CE5', '#7DD3FC', '#22D3EE', '#2DD4A7', '#34C77B',
  '#A3E635', '#C8FF00', '#FACC15', '#E5A93C', '#FF7A45', '#E5564B',
  '#F4718B', '#E5468F', '#A66DF0', '#7C86FF', '#F4F4F5', '#8B8B8D',
];

const NOTIFY_POSITIONS: { id: NotifyPosition; label: string; col: number; row: number }[] = [
  { id: 'top-left', label: 'Top left', col: 1, row: 1 },
  { id: 'top', label: 'Top', col: 2, row: 1 },
  { id: 'top-right', label: 'Top right', col: 3, row: 1 },
  { id: 'center-left', label: 'Left', col: 1, row: 2 },
  { id: 'center-right', label: 'Right', col: 3, row: 2 },
  { id: 'bottom-left', label: 'Bottom left', col: 1, row: 3 },
  { id: 'bottom', label: 'Bottom', col: 2, row: 3 },
  { id: 'bottom-right', label: 'Bottom right', col: 3, row: 3 },
];

const useStyles = createStyles(() => ({
  overlay: {
    position: 'fixed',
    inset: 0,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    /* sem backdrop-filter — CEF pinta a preto */
    background: 'rgba(6, 6, 7, 0.68)',
    zIndex: 100,
    fontFamily: 'Geist, system-ui, sans-serif',
    color: 'rgb(var(--apx-text-1))',
  },
  window: {
    width: 980,
    maxWidth: '94vw',
    height: 660,
    maxHeight: '92vh',
    display: 'flex',
    flexDirection: 'column',
    background: 'rgb(var(--apx-bg))',
    border: '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius-lg)',
    boxShadow:
      'var(--apx-inner-light), inset 0 0 0 1px rgba(255,255,255,0.03), var(--apx-shadow-xl), 0 0 90px -28px rgba(var(--apx-accent), 0.16)',
    overflow: 'hidden',
  },
  head: {
    flexShrink: 0,
    display: 'flex',
    alignItems: 'center',
    gap: 12,
    padding: '13px 16px',
    background: 'rgba(var(--apx-s1), 0.7)',
    borderBottom: '1px solid rgb(var(--apx-line-1))',
  },
  headMark: {
    width: 34,
    height: 34,
    flexShrink: 0,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    background: 'rgba(var(--apx-accent), 0.12)',
    border: '1px solid rgba(var(--apx-accent), 0.28)',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'var(--apx-glow-soft)',
    color: 'rgb(var(--apx-accent-bright))',
    fontSize: 14,
  },
  headText: {
    flex: 1,
    minWidth: 0,
    '> p': {
      fontSize: 8.5,
      fontWeight: 700,
      letterSpacing: '0.16em',
      textTransform: 'uppercase',
      color: 'rgb(var(--apx-text-3))',
    },
    '> h1': {
      margin: 0,
      fontSize: 16,
      fontWeight: 750,
      letterSpacing: '-0.02em',
    },
  },
  dirtyChip: {
    display: 'inline-flex',
    alignItems: 'center',
    gap: 6,
    height: 24,
    padding: '0 10px',
    borderRadius: 999,
    background: 'rgba(var(--apx-accent), 0.12)',
    border: '1px solid rgba(var(--apx-accent), 0.30)',
    fontFamily: "'Geist Mono', monospace",
    fontSize: 9,
    fontWeight: 700,
    letterSpacing: '0.1em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-accent-soft))',
    '> i': {
      width: 6,
      height: 6,
      borderRadius: 999,
      background: 'rgb(var(--apx-accent-bright))',
      animation: 'apxLiveDot 1.6s ease-in-out infinite',
    },
  },
  closeBtn: {
    width: 28,
    height: 28,
    flexShrink: 0,
    display: 'inline-flex',
    alignItems: 'center',
    justifyContent: 'center',
    border: 'none',
    background: 'transparent',
    borderRadius: 'var(--apx-radius-sm)',
    color: 'rgb(var(--apx-text-3))',
    cursor: 'pointer',
    transition: 'background 130ms linear, color 130ms linear',
    '&:hover': { background: 'rgba(var(--apx-error), 0.14)', color: 'rgb(var(--apx-error))' },
  },
  body: { flex: 1, minHeight: 0, display: 'flex' },
  nav: {
    width: 176,
    flexShrink: 0,
    display: 'flex',
    flexDirection: 'column',
    gap: 3,
    padding: '12px 10px',
    background: 'rgba(var(--apx-s1), 0.5)',
    borderRight: '1px solid rgb(var(--apx-line-1))',
  },
  navBtn: {
    display: 'flex',
    alignItems: 'center',
    gap: 10,
    height: 37,
    padding: '0 11px',
    border: 'none',
    borderRadius: 'var(--apx-radius-sm)',
    background: 'transparent',
    color: 'rgb(var(--apx-text-2))',
    fontFamily: 'inherit',
    fontSize: 12,
    fontWeight: 600,
    cursor: 'pointer',
    transition: 'background 130ms linear, color 130ms linear',
    '> svg': { color: 'rgb(var(--apx-text-3))', width: 15 },
    '&:hover': { background: 'rgb(var(--apx-s2))', color: 'rgb(var(--apx-text-1))' },
    '&[data-active="true"]': {
      background: 'rgba(var(--apx-accent), 0.13)',
      boxShadow: 'inset 2px 0 0 rgb(var(--apx-accent)), inset 0 1px 0 rgba(255,255,255,0.04)',
      color: 'rgb(var(--apx-text-1))',
      '> svg': { color: 'rgb(var(--apx-accent-bright))' },
    },
  },
  navFoot: {
    marginTop: 'auto',
    padding: '10px 11px 0',
    borderTop: '1px solid rgb(var(--apx-line-1))',
    fontFamily: "'Geist Mono', monospace",
    fontSize: 9,
    fontWeight: 600,
    letterSpacing: '0.1em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-text-4))',
    lineHeight: 1.7,
    '> b': { color: 'rgb(var(--apx-accent-soft))' },
  },
  content: {
    flex: 1,
    minWidth: 0,
    overflowY: 'scroll',
    scrollbarGutter: 'stable',
    padding: '16px 18px 22px',
    maskImage: 'linear-gradient(180deg, #000 0%, #000 calc(100% - 22px), transparent 100%)',
  },
  pane: { display: 'flex', flexDirection: 'column', gap: 4 },
  sectionLabel: {
    display: 'flex',
    alignItems: 'center',
    gap: 9,
    fontSize: 9,
    fontWeight: 700,
    letterSpacing: '0.14em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-text-3))',
    margin: '16px 0 10px',
    '&:first-of-type': { marginTop: 0 },
    '&::after': { content: '""', flex: 1, height: 1, background: 'rgb(var(--apx-line-1))' },
  },
  presetGrid: { display: 'grid', gridTemplateColumns: 'repeat(5, 1fr)', gap: 7 },
  presetChip: {
    position: 'relative',
    display: 'flex',
    flexDirection: 'column',
    alignItems: 'center',
    gap: 6,
    padding: '8px 5px',
    background: 'rgb(var(--apx-s2))',
    border: '1px solid rgb(var(--apx-line-1))',
    borderRadius: 'var(--apx-radius-sm)',
    boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.03)',
    cursor: 'pointer',
    fontFamily: 'inherit',
    transition: 'border-color 130ms linear, background 130ms linear, box-shadow 130ms linear, transform 90ms ease',
    '&:hover': { background: 'rgb(var(--apx-s3))', borderColor: 'rgb(var(--apx-line-3))' },
    '&:active': { transform: 'scale(0.96)' },
    '&[data-active="true"]': {
      borderColor: 'rgb(var(--apx-accent))',
      boxShadow: '0 0 0 3px rgba(var(--apx-accent), 0.20), var(--apx-glow-soft)',
    },
    '> i': {
      position: 'relative',
      width: '100%',
      height: 30,
      borderRadius: 4,
      border: '1px solid rgba(255,255,255,0.08)',
      overflow: 'hidden',
      display: 'block',
      '> u': { position: 'absolute', inset: '6px 16px 6px 6px', borderRadius: 3, background: 'rgba(255,255,255,0.07)' },
      '> b': { position: 'absolute', left: 6, bottom: 5, width: 15, height: 4, borderRadius: 2, display: 'block' },
    },
    '> span': {
      maxWidth: '100%',
      fontSize: 9,
      fontWeight: 600,
      whiteSpace: 'nowrap',
      overflow: 'hidden',
      textOverflow: 'ellipsis',
      color: 'rgb(var(--apx-text-2))',
    },
  },
  deleteDot: {
    position: 'absolute',
    top: -6,
    right: -6,
    width: 18,
    height: 18,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 999,
    background: 'rgb(var(--apx-error))',
    color: '#fff',
    boxShadow: '0 2px 8px rgba(0,0,0,0.5)',
    opacity: 0,
    transition: 'opacity 130ms linear',
    zIndex: 2,
    fontSize: 9,
    '.apx-preset:hover &': { opacity: 1 },
  },
  inlineRow: { display: 'flex', gap: 8 },
  textInput: {
    flex: 1,
    minWidth: 0,
    height: 34,
    padding: '0 11px',
    background: 'rgb(var(--apx-s1))',
    border: '1px solid rgb(var(--apx-line-2))',
    borderRadius: 'var(--apx-radius-sm)',
    boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40)',
    color: 'rgb(var(--apx-text-1))',
    fontFamily: 'inherit',
    fontSize: 12,
    outline: 'none',
    transition: 'border-color 130ms linear, box-shadow 130ms linear',
    '&::placeholder': { color: 'rgb(var(--apx-text-4))' },
    '&:focus': {
      borderColor: 'rgb(var(--apx-accent))',
      boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40), 0 0 0 2px rgba(var(--apx-accent), 0.15)',
    },
  },
  softBtn: {
    flexShrink: 0,
    display: 'inline-flex',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 6,
    height: 34,
    padding: '0 13px',
    borderRadius: 'var(--apx-radius-sm)',
    background: 'rgba(var(--apx-accent), 0.12)',
    border: '1px solid rgba(var(--apx-accent), 0.30)',
    color: 'rgb(var(--apx-accent-soft))',
    fontFamily: 'inherit',
    fontSize: 11.5,
    fontWeight: 600,
    cursor: 'pointer',
    transition: 'background 130ms linear, border-color 130ms linear',
    '&:hover': { background: 'rgba(var(--apx-accent), 0.20)', borderColor: 'rgba(var(--apx-accent), 0.50)' },
    '&:disabled': { opacity: 0.4, cursor: 'not-allowed' },
  },
  hint: { fontSize: 11.5, lineHeight: 1.55, color: 'rgb(var(--apx-text-2))' },
  caption: {
    marginTop: 6,
    fontFamily: "'Geist Mono', monospace",
    fontSize: 9,
    letterSpacing: '0.06em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-text-4))',
  },
  swatchGrid: { display: 'grid', gridTemplateColumns: 'repeat(18, 1fr)', gap: 5, marginBottom: 8 },
  swatch: {
    width: '100%',
    paddingTop: '100%',
    height: 0,
    borderRadius: 999,
    border: '1px solid rgba(0,0,0,0.35)',
    cursor: 'pointer',
    transition: 'transform 180ms var(--apx-spring), box-shadow 130ms linear',
    '&:hover': { transform: 'scale(1.18)' },
    '&:active': { transform: 'scale(0.94)' },
    '&[data-active="true"]': {
      boxShadow: '0 0 0 2px rgb(var(--apx-bg)), 0 0 0 4px rgb(var(--apx-accent))',
    },
  },
  colorRow: {
    display: 'flex',
    alignItems: 'center',
    gap: 8,
    marginBottom: 8,
    '> label': {
      flex: 1,
      fontSize: 9,
      fontWeight: 700,
      letterSpacing: '0.12em',
      textTransform: 'uppercase',
      color: 'rgb(var(--apx-text-3))',
    },
    '> input[type="text"]': {
      width: 92,
      height: 32,
      padding: '0 10px',
      background: 'rgb(var(--apx-s1))',
      border: '1px solid rgb(var(--apx-line-2))',
      borderRadius: 'var(--apx-radius-sm)',
      boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40)',
      color: 'rgb(var(--apx-text-1))',
      fontFamily: "'Geist Mono', monospace",
      fontSize: 11,
      outline: 'none',
      '&:focus': {
        borderColor: 'rgb(var(--apx-accent))',
        boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40), 0 0 0 2px rgba(var(--apx-accent), 0.15)',
      },
    },
    '> input[type="color"]': {
      width: 38,
      height: 32,
      padding: 3,
      background: 'rgb(var(--apx-s1))',
      border: '1px solid rgb(var(--apx-line-2))',
      borderRadius: 'var(--apx-radius-sm)',
      cursor: 'pointer',
    },
  },
  contrastRow: { display: 'flex', gap: 8, marginTop: 4 },
  contrastCard: {
    flex: 1,
    padding: '10px 11px',
    background: 'rgb(var(--apx-s2))',
    borderRadius: 'var(--apx-radius)',
    '&[data-grade="LOW"]': { border: '1px solid rgba(var(--apx-error), 0.45)' },
    '&[data-grade="AA"], &[data-grade="AAA"]': { border: '1px solid rgba(var(--apx-success), 0.35)' },
    '> p': {
      fontSize: 8.5,
      fontWeight: 700,
      letterSpacing: '0.12em',
      textTransform: 'uppercase',
      color: 'rgb(var(--apx-text-3))',
    },
    '> b': {
      display: 'flex',
      alignItems: 'baseline',
      gap: 7,
      marginTop: 4,
      fontFamily: "'Geist Mono', monospace",
      fontVariantNumeric: 'tabular-nums',
      fontSize: 14,
      fontWeight: 700,
      '> em': { fontStyle: 'normal', fontSize: 9.5, fontWeight: 700, letterSpacing: '0.08em' },
    },
    '&[data-grade="LOW"] > b > em': { color: 'rgb(var(--apx-error))' },
    '&[data-grade="AA"] > b > em, &[data-grade="AAA"] > b > em': { color: 'rgb(var(--apx-success))' },
  },
  rampStrip: {
    display: 'flex',
    gap: 6,
    '> i': { flex: 1, height: 26, borderRadius: 4, border: '1px solid rgba(255,255,255,0.08)' },
  },
  sliderRow: {
    marginBottom: 14,
    '> p': {
      display: 'flex',
      justifyContent: 'space-between',
      alignItems: 'baseline',
      fontSize: 9,
      fontWeight: 700,
      letterSpacing: '0.12em',
      textTransform: 'uppercase',
      color: 'rgb(var(--apx-text-3))',
      marginBottom: 9,
      '> b': {
        fontFamily: "'Geist Mono', monospace",
        fontVariantNumeric: 'tabular-nums',
        fontSize: 11,
        letterSpacing: 0,
        color: 'rgb(var(--apx-accent-bright))',
      },
    },
    '> input[type="range"]': {
      WebkitAppearance: 'none',
      appearance: 'none',
      width: '100%',
      height: 4,
      borderRadius: 999,
      background:
        'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgb(var(--apx-accent)) var(--fill, 50%), rgba(var(--apx-text-1), 0.13) var(--fill, 50%))',
      cursor: 'pointer',
      outline: 'none',
      '&::-webkit-slider-thumb': {
        WebkitAppearance: 'none',
        width: 15,
        height: 15,
        borderRadius: 999,
        background: 'rgb(var(--apx-text-1))',
        border: '3px solid rgb(var(--apx-accent))',
        boxShadow: 'var(--apx-shadow-sm)',
      },
    },
  },
  switchRow: {
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: 12,
    padding: '11px 13px',
    background: 'rgb(var(--apx-s2))',
    border: '1px solid rgb(var(--apx-line-1))',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.03)',
    marginBottom: 7,
    transition: 'border-color 130ms linear',
    '&:hover': { borderColor: 'rgb(var(--apx-line-3))' },
    '> div': {
      flex: 1,
      minWidth: 0,
      '> h3': { margin: 0, fontSize: 12.5, fontWeight: 700, letterSpacing: '-0.01em' },
      '> p': { fontSize: 11, lineHeight: 1.45, color: 'rgb(var(--apx-text-2))', marginTop: 3 },
    },
  },
  switch: {
    position: 'relative',
    width: 40,
    height: 22,
    flexShrink: 0,
    background: 'rgb(var(--apx-s3))',
    border: '1px solid rgb(var(--apx-line-2))',
    borderRadius: 999,
    cursor: 'pointer',
    transition: 'background 200ms ease, border-color 200ms ease',
    '> span': {
      position: 'absolute',
      top: '50%',
      left: 3,
      width: 14,
      height: 14,
      marginTop: -7,
      background: 'rgb(var(--apx-text-3))',
      borderRadius: 999,
      transition: 'transform 200ms var(--apx-emph), background 130ms linear',
    },
    '&[data-on="true"]': {
      background: 'rgb(var(--apx-accent))',
      borderColor: 'rgb(var(--apx-accent))',
      '> span': { transform: 'translateX(18px)', background: 'rgb(var(--apx-ink))' },
    },
    '&:disabled': { opacity: 0.45, cursor: 'not-allowed' },
  },
  /* Picker de posição — mini-ecrã com 8 células à volta */
  posGrid: {
    position: 'relative',
    display: 'grid',
    gridTemplateColumns: '1fr 1fr 1fr',
    gridTemplateRows: '1fr 1fr 1fr',
    gap: 6,
    height: 150,
    padding: 8,
    background: 'rgb(var(--apx-s1))',
    border: '1px solid rgb(var(--apx-line-2))',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40)',
  },
  posCell: {
    border: '1px dashed rgb(var(--apx-line-2))',
    borderRadius: 'var(--apx-radius-sm)',
    background: 'transparent',
    cursor: 'pointer',
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    transition: 'background 130ms linear, border-color 130ms linear',
    '&:hover': { background: 'rgb(var(--apx-s2))', borderColor: 'rgb(var(--apx-line-3))' },
    '&[data-active="true"]': {
      background: 'rgba(var(--apx-accent), 0.13)',
      border: '1px solid rgb(var(--apx-accent))',
      boxShadow: 'var(--apx-glow-soft)',
    },
    /* mini-toast dentro da célula ativa */
    '&[data-active="true"]::after': {
      content: '""',
      width: 26,
      height: 10,
      borderRadius: 3,
      background: 'rgb(var(--apx-accent))',
      boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.25)',
    },
  },
  posCenterLabel: {
    position: 'absolute',
    inset: 0,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    pointerEvents: 'none',
    fontFamily: "'Geist Mono', monospace",
    fontSize: 9,
    letterSpacing: '0.1em',
    textTransform: 'uppercase',
    color: 'rgb(var(--apx-text-4))',
  },
  badge: {
    display: 'inline-flex',
    alignItems: 'center',
    height: 20,
    padding: '0 9px',
    marginTop: 9,
    background: 'rgba(var(--apx-accent), 0.12)',
    border: '1px solid rgba(var(--apx-accent), 0.30)',
    borderRadius: 999,
    color: 'rgb(var(--apx-accent-soft))',
    fontSize: 9.5,
    fontWeight: 700,
    letterSpacing: '0.08em',
    textTransform: 'uppercase',
  },
  /* Preview vivo à direita */
  preview: {
    width: 268,
    flexShrink: 0,
    padding: 14,
    borderLeft: '1px solid rgb(var(--apx-line-1))',
    background: 'rgba(var(--apx-s1), 0.35)',
    display: 'flex',
    flexDirection: 'column',
    gap: 9,
    overflowY: 'auto',
    '> p': {
      display: 'flex',
      alignItems: 'center',
      gap: 7,
      fontSize: 8.5,
      fontWeight: 700,
      letterSpacing: '0.16em',
      textTransform: 'uppercase',
      color: 'rgb(var(--apx-text-3))',
      '> i': {
        width: 6,
        height: 6,
        borderRadius: 999,
        background: 'rgb(var(--apx-accent-bright))',
        animation: 'apxLiveDot 2.4s ease-in-out infinite',
      },
    },
  },
  /* base dos mocks do live preview — a ESTRUTURA vem do draft em JSX */
  pvCard: {
    position: 'relative',
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    border: '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'var(--apx-inner-light), var(--apx-shadow-sm)',
    overflow: 'hidden',
  },
  /* mock da fila de context menu */
  previewRow: {
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    border: '1px solid var(--apx-edge)',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'var(--apx-inner-light)',
    padding: '9px 10px',
    display: 'flex',
    alignItems: 'center',
    gap: 8,
    fontSize: 12,
    fontWeight: 600,
    '> em': {
      fontFamily: "'Geist Mono', monospace",
      fontStyle: 'normal',
      fontSize: 9.5,
      fontWeight: 700,
      color: 'rgb(var(--apx-text-4))',
    },
    '> i': {
      width: 16,
      flexShrink: 0,
      display: 'flex',
      justifyContent: 'center',
      color: 'rgb(var(--apx-text-2))',
      fontSize: 11,
    },
    '> svg:last-of-type': { marginLeft: 'auto', color: 'rgb(var(--apx-text-4))', width: 11 },
  },
  /* cartões de escolha de estilo por componente (tab Styles) */
  styleGrid: {
    display: 'grid',
    gridTemplateColumns: 'repeat(auto-fill, minmax(112px, 1fr))',
    gap: 8,
  },
  styleCard: {
    display: 'flex',
    flexDirection: 'column',
    gap: 8,
    padding: '10px 10px 9px',
    background: 'rgba(var(--apx-s2), var(--apx-alpha))',
    border: '1px solid rgb(var(--apx-line-1))',
    borderRadius: 'var(--apx-radius)',
    boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.03)',
    cursor: 'pointer',
    fontFamily: 'inherit',
    transition: 'border-color 130ms linear, background 130ms linear, transform 130ms ease, box-shadow 130ms linear',
    '&:hover': { borderColor: 'rgb(var(--apx-line-3))', transform: 'translateY(-1px)' },
    '&[data-active="true"]': {
      borderColor: 'rgba(var(--apx-accent), 0.55)',
      boxShadow: '0 0 0 1px rgba(var(--apx-accent), 0.55), var(--apx-glow-soft)',
      background: 'rgba(var(--apx-accent), 0.06)',
    },
    '> b': {
      fontSize: 11,
      fontWeight: 600,
      color: 'rgb(var(--apx-text-2))',
      textAlign: 'center',
      letterSpacing: '-0.005em',
    },
    '&[data-active="true"] > b': { color: 'rgb(var(--apx-text-1))' },
  },
  styleMock: {
    height: 46,
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    background: 'rgb(var(--apx-s1))',
    borderRadius: 'var(--apx-radius-sm)',
    boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.35)',
    overflow: 'hidden',
    padding: '0 9px',
  },
  foot: {
    flexShrink: 0,
    display: 'flex',
    alignItems: 'center',
    gap: 8,
    padding: '12px 16px',
    background: 'rgba(var(--apx-s1), 0.7)',
    borderTop: '1px solid rgb(var(--apx-line-1))',
    '> button': {
      minHeight: 36,
      display: 'inline-flex',
      alignItems: 'center',
      gap: 7,
      padding: '9px 16px',
      borderRadius: 'var(--apx-radius-sm)',
      border: '1px solid transparent',
      fontFamily: 'inherit',
      fontSize: 12.5,
      fontWeight: 600,
      cursor: 'pointer',
      transition: 'background 130ms linear, border-color 130ms linear, transform 130ms ease, box-shadow 130ms linear',
      '&:active': { transform: 'translateY(1px)' },
    },
  },
  ghostBtn: {
    marginRight: 'auto',
    background: 'transparent',
    color: 'rgb(var(--apx-accent-bright))',
    paddingLeft: '0 !important',
    '&:hover': { color: 'rgb(var(--apx-accent-soft))' },
  },
  secBtn: {
    background: 'rgba(var(--apx-s3), 0.85)',
    borderColor: 'rgb(var(--apx-line-2)) !important',
    color: 'rgb(var(--apx-text-1))',
    '&:hover': { background: 'rgb(var(--apx-s4))' },
  },
  priBtn: {
    minWidth: 104,
    justifyContent: 'center',
    background: 'rgb(var(--apx-accent))',
    borderColor: 'rgba(255,255,255,0.14) !important',
    color: 'rgb(var(--apx-ink))',
    fontWeight: 700,
    boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.18), var(--apx-glow)',
    '&:hover': { background: 'rgb(var(--apx-accent-hover))', transform: 'translateY(-1px)' },
  },
}));

const setFill = (el: HTMLInputElement) => {
  const min = Number(el.min);
  const max = Number(el.max);
  el.style.setProperty('--fill', `${((Number(el.value) - min) / (max - min)) * 100}%`);
};

const TABS: { id: Tab; label: string; icon: string }[] = [
  { id: 'themes', label: 'Themes', icon: 'palette' },
  { id: 'colors', label: 'Colors', icon: 'droplet' },
  { id: 'interface', label: 'Interface', icon: 'sliders' },
  { id: 'styles', label: 'Styles', icon: 'shapes' },
  { id: 'notifications', label: 'Notifications', icon: 'bell' },
  { id: 'server', label: 'Server', icon: 'shield-halved' },
];

const ApexSettings: React.FC = () => {
  const { classes } = useStyles();
  const [open, setOpen] = useState(false);
  const [tab, setTab] = useState<Tab>('themes');
  const [draft, setDraft] = useState<ThemeSettings>(DEFAULT_SETTINGS);
  const [saved, setSaved] = useState<ThemeSettings>(DEFAULT_SETTINGS);
  const [isAdmin, setIsAdmin] = useState(false);
  const [forcedActive, setForcedActive] = useState(false);
  const [adminMode, setAdminMode] = useState(false);
  const [customThemes, setCustomThemes] = useState<CustomTheme[]>([]);
  const [customName, setCustomName] = useState('');

  useNuiEvent('apxOpenSettings', (data: { settings?: Partial<ThemeSettings>; isAdmin?: boolean; forcedActive?: boolean }) => {
    const s = sanitize(data?.settings);
    setDraft(s);
    setSaved(s);
    setIsAdmin(!!data?.isAdmin);
    setForcedActive(!!data?.forcedActive);
    setAdminMode(!!data?.isAdmin && !!data?.forcedActive);
    setCustomThemes(readCustom());
    setCustomName('');
    setTab('themes');
    setOpen(true);
  });

  /* live-apply: como tudo lê var(--apx-*), isto muda a UI INTEIRA.
     Functional update — cliques em catadupa no mesmo tick compõem em vez
     de o último apagar os anteriores (closures partilhavam o draft). */
  const update = (patch: Partial<ThemeSettings>) => {
    setDraft((prev) => {
      const next = sanitize({ ...prev, ...patch });
      applyTheme(next);
      return next;
    });
  };

  const cancel = () => {
    applyTheme(saved);
    setOpen(false);
    fetchNui('apxThemeClose');
  };

  const save = () => {
    setSaved(draft);
    setOpen(false);
    fetchNui('apxThemeSave', {
      settings: draft,
      admin: isAdmin && adminMode,
      clearForced: isAdmin && !adminMode && forcedActive,
    });
  };

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') cancel();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, saved]);

  useEffect(() => {
    document.querySelectorAll<HTMLInputElement>('#apx-oxsettings input[type=range]').forEach(setFill);
  });

  if (!open) return null;

  const saveCustom = () => {
    const label = customName.trim();
    if (!label) return;
    const next: CustomTheme[] = [
      { ...sanitize(draft), id: `${label}-${customThemes.length}`, label },
      ...customThemes.filter((t) => t.label !== label),
    ].slice(0, 15);
    setCustomThemes(next);
    writeCustom(next);
    setCustomName('');
  };

  const removeCustom = (id: string) => {
    const next = customThemes.filter((t) => t.id !== id);
    setCustomThemes(next);
    writeCustom(next);
  };

  const isPresetActive = (accent: string, bg: string) =>
    draft.accent.toUpperCase() === accent.toUpperCase() && draft.bg.toUpperCase() === bg.toUpperCase();

  /* dispara uma notificação REAL — vê-se a posição e o estilo ao vivo */
  const testNotify = (type: 'success' | 'error' | 'inform') => {
    window.dispatchEvent(
      new MessageEvent('message', {
        data: {
          action: 'notify',
          data: {
            title: type === 'success' ? 'Payment received' : type === 'error' ? 'Action failed' : 'New message',
            description: 'This is how your notifications will look.',
            type,
            position: draft.notifyPosition,
            duration: 3500,
          },
        },
      })
    );
  };

  const vars = resolveVars(draft);
  const textRatio = contrastRatio(draft.text, draft.bg);
  const inkRatio = contrastRatio(inkOnHex(draft.accent), draft.accent);
  const dirty = JSON.stringify(draft) !== JSON.stringify(saved);

  return (
    <div className={classes.overlay} id="apx-oxsettings">
      <div className={`${classes.window} apx-in-modal`}>
        <div className={classes.head}>
          <div className={classes.headMark}>
            <LibIcon icon="palette" fixedWidth />
          </div>
          <div className={classes.headText}>
            <p>ox_lib · UI</p>
            <h1>Interface Settings</h1>
          </div>
          {dirty && (
            <span className={classes.dirtyChip}>
              <i />
              Unsaved
            </span>
          )}
          <button type="button" className={classes.closeBtn} onClick={cancel} title="Close">
            <LibIcon icon="xmark" fixedWidth />
          </button>
        </div>
        <div className={classes.body}>
          <div className={classes.nav}>
            {TABS.map((t) => (
              <button key={t.id} type="button" className={classes.navBtn} data-active={tab === t.id} onClick={() => setTab(t.id)}>
                <LibIcon icon={t.icon as any} fixedWidth />
                {t.label}
              </button>
            ))}
            <div className={classes.navFoot}>
              ox_lib · Apex
              <br />
              Theme <b>{PRESETS.find((p) => isPresetActive(p.accent, p.bg))?.label ?? 'Custom'}</b>
            </div>
          </div>
          <div className={classes.content}>
            <div className={`${classes.pane} apx-pane`} key={tab}>
              {tab === 'themes' && (
                <>
                  <div>
                    <p className={classes.sectionLabel}>Presets</p>
                    <div className={classes.presetGrid}>
                      {PRESETS.map((preset) => (
                        <button
                          key={preset.id}
                          type="button"
                          className={classes.presetChip}
                          data-active={isPresetActive(preset.accent, preset.bg)}
                          onClick={() => update({ accent: preset.accent, bg: preset.bg })}
                        >
                          <i style={{ background: preset.bg }}>
                            <u />
                            <b style={{ background: preset.accent }} />
                          </i>
                          <span>{preset.label}</span>
                        </button>
                      ))}
                    </div>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>My themes</p>
                    <div className={classes.inlineRow}>
                      <input
                        type="text"
                        className={classes.textInput}
                        maxLength={18}
                        placeholder="Name this theme..."
                        value={customName}
                        onChange={(e) => setCustomName(e.target.value)}
                        onKeyDown={(e) => e.key === 'Enter' && saveCustom()}
                      />
                      <button type="button" className={classes.softBtn} onClick={saveCustom} disabled={!customName.trim()}>
                        <LibIcon icon="plus" fixedWidth />
                        Save current
                      </button>
                    </div>
                  </div>
                  {customThemes.length > 0 ? (
                    <div className={classes.presetGrid} style={{ marginTop: 8 }}>
                      {customThemes.map((t) => (
                        <button
                          key={t.id}
                          type="button"
                          className={`${classes.presetChip} apx-preset`}
                          data-active={isPresetActive(t.accent, t.bg)}
                          onClick={() => update({ ...t })}
                        >
                          <span
                            className={classes.deleteDot}
                            onClick={(e) => {
                              e.stopPropagation();
                              removeCustom(t.id);
                            }}
                          >
                            <LibIcon icon="trash" fixedWidth />
                          </span>
                          <i style={{ background: t.bg }}>
                            <u />
                            <b style={{ background: t.accent }} />
                          </i>
                          <span>{t.label}</span>
                        </button>
                      ))}
                    </div>
                  ) : (
                    <p className={classes.hint} style={{ marginTop: 8 }}>
                      Tune the colors and interface to your taste, then save the result here to switch between your own
                      themes in one click.
                    </p>
                  )}
                </>
              )}

              {tab === 'colors' && (
                <>
                  <div>
                    <p className={classes.sectionLabel}>Accent</p>
                    <div className={classes.swatchGrid}>
                      {SWATCHES.map((c) => (
                        <button
                          key={c}
                          type="button"
                          title={c}
                          className={classes.swatch}
                          data-active={draft.accent.toUpperCase() === c.toUpperCase()}
                          style={{ background: c }}
                          onClick={() => update({ accent: c })}
                        />
                      ))}
                    </div>
                    <div className={classes.colorRow}>
                      <label>Accent</label>
                      <input
                        type="text"
                        value={draft.accent.toUpperCase()}
                        maxLength={7}
                        onChange={(e) => update({ accent: e.target.value.startsWith('#') ? e.target.value : `#${e.target.value}` })}
                      />
                      <input type="color" value={draft.accent} onChange={(e) => update({ accent: e.target.value })} />
                    </div>
                    <div className={classes.colorRow}>
                      <label>Background</label>
                      <input
                        type="text"
                        value={draft.bg.toUpperCase()}
                        maxLength={7}
                        onChange={(e) => update({ bg: e.target.value.startsWith('#') ? e.target.value : `#${e.target.value}` })}
                      />
                      <input type="color" value={draft.bg} onChange={(e) => update({ bg: e.target.value })} />
                    </div>
                    <div className={classes.colorRow}>
                      <label>Text</label>
                      <input
                        type="text"
                        value={draft.text.toUpperCase()}
                        maxLength={7}
                        onChange={(e) => update({ text: e.target.value.startsWith('#') ? e.target.value : `#${e.target.value}` })}
                      />
                      <input type="color" value={draft.text} onChange={(e) => update({ text: e.target.value })} />
                    </div>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Legibility</p>
                    <div className={classes.contrastRow}>
                      <div className={classes.contrastCard} data-grade={contrastGrade(textRatio)}>
                        <p>Text on background</p>
                        <b>
                          {textRatio.toFixed(1)}
                          <em>{contrastGrade(textRatio)}</em>
                        </b>
                      </div>
                      <div className={classes.contrastCard} data-grade={contrastGrade(inkRatio)}>
                        <p>Label on accent</p>
                        <b>
                          {inkRatio.toFixed(1)}
                          <em>{contrastGrade(inkRatio)}</em>
                        </b>
                      </div>
                    </div>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Derived ramp</p>
                    <div className={classes.rampStrip}>
                      <i style={{ background: `rgb(${vars['--apx-accent-hover']})` }} />
                      <i style={{ background: `rgb(${vars['--apx-accent']})` }} />
                      <i style={{ background: `rgb(${vars['--apx-accent-bright']})` }} />
                      <i style={{ background: `rgb(${vars['--apx-accent-soft']})` }} />
                    </div>
                    <p className={classes.caption}>Hover · Base · Bright · Soft — generated from your accent</p>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Surfaces</p>
                    <div className={classes.rampStrip}>
                      <i style={{ background: `rgb(${vars['--apx-bg']})` }} />
                      <i style={{ background: `rgb(${vars['--apx-s1']})` }} />
                      <i style={{ background: `rgb(${vars['--apx-s2']})` }} />
                      <i style={{ background: `rgb(${vars['--apx-s3']})` }} />
                      <i style={{ background: `rgb(${vars['--apx-s4']})` }} />
                    </div>
                    <p className={classes.caption}>Canvas · Sidebar · Card · Raised · Selected</p>
                  </div>
                </>
              )}

              {tab === 'interface' && (
                <>
                  <div>
                    <p className={classes.sectionLabel}>Shape</p>
                    <div className={classes.sliderRow}>
                      <p>
                        <span>Corner radius</span>
                        <b>{draft.radius}px</b>
                      </p>
                      <input
                        type="range"
                        min={0}
                        max={16}
                        step={1}
                        value={draft.radius}
                        onInput={(e) => setFill(e.currentTarget)}
                        onChange={(e) => update({ radius: Number(e.target.value) })}
                      />
                    </div>
                    <div className={classes.sliderRow}>
                      <p>
                        <span>Panel opacity</span>
                        <b>{Math.round(draft.alpha * 100)}%</b>
                      </p>
                      <input
                        type="range"
                        min={60}
                        max={100}
                        step={2}
                        value={Math.round(draft.alpha * 100)}
                        onInput={(e) => setFill(e.currentTarget)}
                        onChange={(e) => update({ alpha: Number(e.target.value) / 100 })}
                      />
                    </div>
                    <div className={classes.sliderRow}>
                      <p>
                        <span>Glow intensity</span>
                        <b>{Math.round(draft.glow * 100)}%</b>
                      </p>
                      <input
                        type="range"
                        min={0}
                        max={100}
                        step={5}
                        value={Math.round(draft.glow * 100)}
                        onInput={(e) => setFill(e.currentTarget)}
                        onChange={(e) => update({ glow: Number(e.target.value) / 100 })}
                      />
                    </div>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Motion</p>
                    <div className={classes.switchRow}>
                      <div>
                        <h3>Animations</h3>
                        <p>Entrances, hover lifts and duration bars. Turn off for an instant, static interface.</p>
                      </div>
                      <button type="button" className={classes.switch} data-on={draft.motion} onClick={() => update({ motion: !draft.motion })}>
                        <span />
                      </button>
                    </div>
                  </div>
                </>
              )}

              {tab === 'styles' && (
                <>
                  <div>
                    <p className={classes.sectionLabel}>Notifications</p>
                    <div className={classes.styleGrid}>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.notifyStyle === 'ticket'}
                        onClick={() => update({ notifyStyle: 'ticket' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ display: 'flex', alignItems: 'center', gap: 6, width: '100%' }}>
                            <span style={{ width: 16, height: 16, flexShrink: 0, borderRadius: 3, background: 'rgba(var(--apx-accent), 0.14)', border: '1px solid rgba(var(--apx-accent), 0.4)' }} />
                            <span style={{ flex: 1, minWidth: 0 }}>
                              <span style={{ display: 'block', width: '38%', height: 3, borderRadius: 2, background: 'rgb(var(--apx-accent))', marginBottom: 3 }} />
                              <span style={{ display: 'block', width: '82%', height: 4, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.55)', marginBottom: 3 }} />
                              <span style={{ display: 'block', width: '60%', height: 3, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.25)' }} />
                            </span>
                          </span>
                        </span>
                        <b>Ticket</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.notifyStyle === 'seam'}
                        onClick={() => update({ notifyStyle: 'seam' })}
                      >
                        <span className={classes.styleMock} style={{ position: 'relative' }}>
                          <span style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: 2, background: 'rgb(var(--apx-accent))' }} />
                          <span style={{ display: 'flex', alignItems: 'center', gap: 6, width: '100%' }}>
                            <span style={{ width: 16, height: 16, flexShrink: 0, borderRadius: 3, background: 'rgba(var(--apx-accent), 0.14)', border: '1px solid rgba(var(--apx-accent), 0.4)' }} />
                            <span style={{ flex: 1, minWidth: 0 }}>
                              <span style={{ display: 'block', width: '82%', height: 4, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.55)', marginBottom: 3 }} />
                              <span style={{ display: 'block', width: '60%', height: 3, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.25)' }} />
                            </span>
                          </span>
                        </span>
                        <b>Seam</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.notifyStyle === 'compact'}
                        onClick={() => update({ notifyStyle: 'compact' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ display: 'flex', alignItems: 'center', gap: 5 }}>
                            <span style={{ width: 12, height: 12, flexShrink: 0, borderRadius: 3, background: 'rgba(var(--apx-accent), 0.14)', border: '1px solid rgba(var(--apx-accent), 0.4)' }} />
                            <span style={{ width: 52, height: 4, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.5)' }} />
                          </span>
                        </span>
                        <b>Compact</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.notifyStyle === 'flood'}
                        onClick={() => update({ notifyStyle: 'flood' })}
                      >
                        <span className={classes.styleMock} style={{ background: 'rgba(var(--apx-accent), 0.16)', boxShadow: 'inset 0 0 0 1px rgba(var(--apx-accent), 0.35)' }}>
                          <span style={{ display: 'flex', alignItems: 'center', gap: 6, width: '100%' }}>
                            <span style={{ width: 16, height: 16, flexShrink: 0, borderRadius: 3, background: 'rgb(var(--apx-accent))' }} />
                            <span style={{ flex: 1, minWidth: 0 }}>
                              <span style={{ display: 'block', width: '82%', height: 4, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.6)', marginBottom: 3 }} />
                              <span style={{ display: 'block', width: '60%', height: 3, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.3)' }} />
                            </span>
                          </span>
                        </span>
                        <b>Flood</b>
                      </button>
                    </div>
                    <p className={classes.caption}>
                      Ticket adds a type label; Seam keeps the color as an edge line; Compact is a slim one-liner;
                      Flood washes the whole card in the color.
                    </p>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Progress bar</p>
                    <div className={classes.styleGrid}>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.progressStyle === 'blades'}
                        onClick={() => update({ progressStyle: 'blades' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ position: 'relative', width: '100%', height: 8, transform: 'skewX(-14deg)' }}>
                            <span style={{ position: 'absolute', inset: 0, background: 'rgb(var(--apx-s3))', WebkitMaskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 4px, transparent 4px, transparent 6.5px)', maskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 4px, transparent 4px, transparent 6.5px)' }} />
                            <span style={{ position: 'absolute', inset: 0, width: '60%', background: 'rgb(var(--apx-accent))', WebkitMaskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 4px, transparent 4px, transparent 6.5px)', maskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 4px, transparent 4px, transparent 6.5px)' }} />
                          </span>
                        </span>
                        <b>Blade rail</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.progressStyle === 'classic'}
                        onClick={() => update({ progressStyle: 'classic' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ width: '100%', height: 6, borderRadius: 999, background: 'rgb(var(--apx-s3))', overflow: 'hidden' }}>
                            <span style={{ display: 'block', width: '60%', height: '100%', borderRadius: 999, background: 'rgb(var(--apx-accent))' }} />
                          </span>
                        </span>
                        <b>Classic</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.progressStyle === 'slim'}
                        onClick={() => update({ progressStyle: 'slim' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ width: '100%', height: 3, borderRadius: 999, background: 'rgb(var(--apx-s3))', overflow: 'hidden' }}>
                            <span style={{ display: 'block', width: '60%', height: '100%', borderRadius: 999, background: 'rgb(var(--apx-accent))' }} />
                          </span>
                        </span>
                        <b>Slim</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.progressStyle === 'pips'}
                        onClick={() => update({ progressStyle: 'pips' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ display: 'flex', gap: 3, width: '100%' }}>
                            {Array.from({ length: 9 }, (_, i) => (
                              <span key={i} style={{ flex: 1, height: 8, borderRadius: 2.5, background: i < 6 ? 'rgb(var(--apx-accent))' : 'rgb(var(--apx-s3))' }} />
                            ))}
                          </span>
                        </span>
                        <b>Pips</b>
                      </button>
                    </div>
                    <p className={classes.caption}>
                      Blade rail shows a big percent counter; Classic is a clean card; Slim is chromeless; Pips light
                      up segment by segment.
                    </p>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Progress circle</p>
                    <div className={classes.styleGrid}>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.circleStyle === 'ticks'}
                        onClick={() => update({ circleStyle: 'ticks' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ width: 24, height: 24, borderRadius: '50%', border: '2px dashed rgb(var(--apx-accent))' }} />
                        </span>
                        <b>Ticks</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.circleStyle === 'solid'}
                        onClick={() => update({ circleStyle: 'solid' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ width: 24, height: 24, borderRadius: '50%', border: '3px solid rgb(var(--apx-accent))', borderBottomColor: 'rgb(var(--apx-s4))' }} />
                        </span>
                        <b>Solid</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.circleStyle === 'thin'}
                        onClick={() => update({ circleStyle: 'thin' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ width: 24, height: 24, borderRadius: '50%', border: '1.5px solid rgb(var(--apx-accent))', borderBottomColor: 'rgb(var(--apx-s4))' }} />
                        </span>
                        <b>Thin</b>
                      </button>
                    </div>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Interaction prompt</p>
                    <div className={classes.styleGrid}>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.textUIStyle === 'keycap'}
                        onClick={() => update({ textUIStyle: 'keycap' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                            <span style={{ width: 16, height: 16, borderRadius: 4, background: 'linear-gradient(180deg, rgb(var(--apx-accent-bright)), rgb(var(--apx-accent)))', boxShadow: '0 2px 0 rgb(var(--apx-accent-deep))', color: 'rgb(var(--apx-ink))', fontSize: 8, fontWeight: 700, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', fontFamily: "'Geist Mono', monospace" }}>
                              E
                            </span>
                            <span style={{ width: 44, height: 4, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.5)' }} />
                          </span>
                        </span>
                        <b>Keycap</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.textUIStyle === 'minimal'}
                        onClick={() => update({ textUIStyle: 'minimal' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ width: 60, height: 4, borderRadius: 2, background: 'rgba(var(--apx-text-1), 0.5)' }} />
                        </span>
                        <b>Minimal</b>
                      </button>
                      <button
                        type="button"
                        className={classes.styleCard}
                        data-active={draft.textUIStyle === 'accent'}
                        onClick={() => update({ textUIStyle: 'accent' })}
                      >
                        <span className={classes.styleMock}>
                          <span style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '5px 9px', borderRadius: 6, background: 'linear-gradient(180deg, rgb(var(--apx-accent-bright)), rgb(var(--apx-accent)))', boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.25)' }}>
                            <span style={{ width: 12, height: 12, borderRadius: 3, background: 'rgba(255,255,255,0.25)' }} />
                            <span style={{ width: 36, height: 4, borderRadius: 2, background: 'rgba(var(--apx-ink), 0.75)' }} />
                          </span>
                        </span>
                        <b>Accent</b>
                      </button>
                    </div>
                    <p className={classes.caption}>
                      Keycap turns the [E] in any script's text into a real key. Choices apply live — try a notification
                      or progress bar to see them.
                    </p>
                  </div>
                </>
              )}

              {tab === 'notifications' && (
                <>
                  <div>
                    <p className={classes.sectionLabel}>Default position</p>
                    <div className={classes.posGrid}>
                      {NOTIFY_POSITIONS.map((p) => (
                        <button
                          key={p.id}
                          type="button"
                          title={p.label}
                          className={classes.posCell}
                          data-active={draft.notifyPosition === p.id}
                          style={{ gridColumn: p.col, gridRow: p.row }}
                          onClick={() => update({ notifyPosition: p.id })}
                        />
                      ))}
                      <span className={classes.posCenterLabel}>Screen</span>
                    </div>
                    <p className={classes.caption}>
                      Applies when a script does not ask for a specific position. Uses the same setting as /ox_lib.
                    </p>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Sound</p>
                    <div className={classes.switchRow}>
                      <div>
                        <h3>Notification sound</h3>
                        <p>Play a short sound when a notification arrives.</p>
                      </div>
                      <button
                        type="button"
                        className={classes.switch}
                        data-on={draft.notifyAudio}
                        onClick={() => update({ notifyAudio: !draft.notifyAudio })}
                      >
                        <span />
                      </button>
                    </div>
                  </div>
                  <div>
                    <p className={classes.sectionLabel}>Try it</p>
                    <div className={classes.inlineRow}>
                      <button type="button" className={classes.softBtn} onClick={() => testNotify('success')}>
                        <LibIcon icon="circle-check" fixedWidth />
                        Success
                      </button>
                      <button type="button" className={classes.softBtn} onClick={() => testNotify('inform')}>
                        <LibIcon icon="circle-info" fixedWidth />
                        Info
                      </button>
                      <button type="button" className={classes.softBtn} onClick={() => testNotify('error')}>
                        <LibIcon icon="circle-xmark" fixedWidth />
                        Error
                      </button>
                    </div>
                    <p className={classes.caption}>Fires a real notification at the chosen position.</p>
                  </div>
                </>
              )}

              {tab === 'server' && (
                <>
                  <p className={classes.sectionLabel}>Server theme</p>
                  <div className={classes.switchRow}>
                    <div>
                      <h3>Admin mode</h3>
                      <p>
                        When saved, this theme is applied to every player on the server. Turn it off and save to restore
                        individual themes.
                      </p>
                      {!isAdmin && <span className={classes.badge}>No admin permission</span>}
                      {forcedActive && <span className={classes.badge}>Global theme active</span>}
                    </div>
                    <button
                      type="button"
                      className={classes.switch}
                      data-on={adminMode}
                      disabled={!isAdmin}
                      onClick={() => isAdmin && setAdminMode((v) => !v)}
                    >
                      <span />
                    </button>
                  </div>
                  <p className={classes.hint}>
                    Permission comes from the ace <code>ox_lib.themeadmin</code> or framework admin groups. Personal
                    themes are stored per player; the global theme is broadcast to everyone and wins until cleared.
                  </p>
                </>
              )}
            </div>
          </div>
          <div className={classes.preview}>
            <p>
              <i />
              Live preview
            </p>

            {/* NOTIFICAÇÃO — segue draft.notifyStyle e a brand color */}
            {draft.notifyStyle === 'compact' ? (
              <div className={classes.pvCard} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '7px 10px 9px', width: 'fit-content' }}>
                <span style={{ width: 22, height: 22, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', borderRadius: 'var(--apx-radius-sm)', background: 'rgba(var(--apx-accent), 0.12)', border: '1px solid rgba(var(--apx-accent), 0.28)', color: 'rgb(var(--apx-accent-bright))', fontSize: 10 }}>
                  <LibIcon icon="circle-info" fixedWidth />
                </span>
                <b style={{ fontSize: 11.5, fontWeight: 700 }}>Payment received</b>
                <span style={{ position: 'absolute', left: 0, bottom: 0, width: '60%', height: 2, background: 'rgb(var(--apx-accent))', boxShadow: '0 0 8px rgba(var(--apx-accent), 0.8)' }} />
              </div>
            ) : (
              <div
                className={classes.pvCard}
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: 9,
                  padding: '8px 10px 11px',
                  ...(draft.notifyStyle === 'flood'
                    ? { background: 'linear-gradient(180deg, rgba(var(--apx-accent), 0.20) 0%, rgba(var(--apx-accent), 0.10) 100%), rgba(var(--apx-s2), var(--apx-alpha))', borderColor: 'rgba(var(--apx-accent), 0.40)' }
                    : {}),
                }}
              >
                {draft.notifyStyle === 'seam' && (
                  <span style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: 2, background: 'rgb(var(--apx-accent))' }} />
                )}
                <span
                  style={{
                    width: 28,
                    height: 28,
                    flexShrink: 0,
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    borderRadius: 'var(--apx-radius-sm)',
                    background: draft.notifyStyle === 'flood' ? 'rgb(var(--apx-accent))' : 'rgba(var(--apx-accent), 0.12)',
                    border: draft.notifyStyle === 'flood' ? '1px solid rgba(255,255,255,0.22)' : '1px solid rgba(var(--apx-accent), 0.28)',
                    color: draft.notifyStyle === 'flood' ? 'rgb(var(--apx-ink))' : 'rgb(var(--apx-accent-bright))',
                    fontSize: 11,
                  }}
                >
                  <LibIcon icon="circle-info" fixedWidth />
                </span>
                <span style={{ minWidth: 0 }}>
                  {draft.notifyStyle === 'ticket' && (
                    <em style={{ display: 'block', fontFamily: "'Geist Mono', monospace", fontStyle: 'normal', fontSize: 8, fontWeight: 700, letterSpacing: '0.16em', textTransform: 'uppercase', color: 'rgb(var(--apx-accent-bright))', marginBottom: 1 }}>
                      Notice
                    </em>
                  )}
                  <b style={{ display: 'block', fontSize: 12, fontWeight: 700 }}>Payment received</b>
                  <span style={{ display: 'block', fontSize: 11, color: 'rgb(var(--apx-text-2))' }}>You received $2,500</span>
                </span>
                <span style={{ position: 'absolute', left: 0, bottom: 0, width: '60%', height: 2, background: 'rgb(var(--apx-accent))', boxShadow: '0 0 8px rgba(var(--apx-accent), 0.8)' }} />
              </div>
            )}

            {/* TEXTUI — segue draft.textUIStyle */}
            <div
              className={classes.pvCard}
              style={{
                display: 'flex',
                alignItems: 'center',
                gap: 7,
                padding: '7px 11px 8px',
                width: 'fit-content',
                fontSize: 11.5,
                fontWeight: 600,
                ...(draft.textUIStyle === 'accent'
                  ? { background: 'linear-gradient(180deg, rgb(var(--apx-accent-bright)) 0%, rgb(var(--apx-accent)) 100%)', border: '1px solid rgba(255,255,255,0.20)', color: 'rgb(var(--apx-ink))', boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.25)' }
                  : {}),
              }}
            >
              {draft.textUIStyle !== 'minimal' && (
                <kbd
                  style={{
                    display: 'inline-flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    minWidth: 20,
                    height: 20,
                    padding: '0 5px',
                    borderRadius: 5,
                    fontFamily: "'Geist Mono', monospace",
                    fontSize: 10,
                    fontWeight: 700,
                    color: 'rgb(var(--apx-ink))',
                    background:
                      draft.textUIStyle === 'accent'
                        ? 'rgba(255,255,255,0.20)'
                        : 'linear-gradient(180deg, rgb(var(--apx-accent-bright)) 0%, rgb(var(--apx-accent)) 100%)',
                    border: draft.textUIStyle === 'accent' ? '1px solid rgba(255,255,255,0.35)' : '1px solid rgba(255,255,255,0.16)',
                    boxShadow:
                      draft.textUIStyle === 'accent'
                        ? 'inset 0 1px 0 rgba(255,255,255,0.30), 0 2px 0 rgba(0,0,0,0.25)'
                        : 'inset 0 1px 0 rgba(255,255,255,0.28), 0 2px 0 rgb(var(--apx-accent-deep))',
                    textShadow: '0 1px 1px rgba(0,0,0,0.25)',
                  }}
                >
                  E
                </kbd>
              )}
              {draft.textUIStyle === 'minimal' ? '[E] Press to interact' : 'Press to interact'}
              {draft.textUIStyle === 'keycap' && (
                <span style={{ position: 'absolute', left: 0, right: '40%', bottom: 0, height: 2, background: 'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgba(var(--apx-accent), 0) 100%)' }} />
              )}
            </div>

            {/* PROGRESS BAR — segue draft.progressStyle */}
            {draft.progressStyle === 'slim' ? (
              <div style={{ padding: '2px 4px', textAlign: 'center' }}>
                <p style={{ marginBottom: 6, fontSize: 11.5, fontWeight: 600, textShadow: '0 1px 2px rgba(0,0,0,0.9)' }}>Repairing engine...</p>
                <div style={{ height: 4, borderRadius: 999, background: 'rgba(var(--apx-s4), 0.85)', overflow: 'hidden' }}>
                  <span style={{ display: 'block', width: '62%', height: '100%', borderRadius: 999, background: 'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgb(var(--apx-accent-bright)) 100%)', boxShadow: '0 0 8px rgba(var(--apx-accent), 0.8)' }} />
                </div>
              </div>
            ) : (
              <div className={classes.pvCard} style={{ padding: '9px 12px 11px' }}>
                <p
                  style={{
                    display: 'flex',
                    alignItems: 'baseline',
                    justifyContent: 'space-between',
                    marginBottom: 7,
                    ...(draft.progressStyle === 'blades'
                      ? { fontFamily: "'Geist Mono', monospace", fontSize: 9, fontWeight: 700, letterSpacing: '0.14em', textTransform: 'uppercase', color: 'rgb(var(--apx-text-3))' }
                      : { fontSize: 11.5, fontWeight: 600, color: 'rgb(var(--apx-text-1))' }),
                  }}
                >
                  Repairing engine
                  <b style={{ fontFamily: "'Geist Mono', monospace", fontSize: draft.progressStyle === 'blades' ? 13 : 10.5, letterSpacing: 0, color: draft.progressStyle === 'blades' ? 'rgb(var(--apx-text-1))' : 'rgb(var(--apx-text-3))', fontVariantNumeric: 'tabular-nums' }}>
                    62%
                  </b>
                </p>
                {draft.progressStyle === 'blades' ? (
                  <div style={{ position: 'relative', height: 10, transform: 'skewX(-14deg)', margin: '0 4px' }}>
                    <span style={{ position: 'absolute', inset: 0, background: 'rgb(var(--apx-s1))', boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.45)', WebkitMaskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 5px, transparent 5px, transparent 8px)', maskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 5px, transparent 5px, transparent 8px)' }} />
                    <span style={{ position: 'absolute', inset: 0, width: '62%', background: 'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgb(var(--apx-accent-bright)) 100%)', WebkitMaskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 5px, transparent 5px, transparent 8px)', maskImage: 'repeating-linear-gradient(90deg, #000 0px, #000 5px, transparent 5px, transparent 8px)' }} />
                  </div>
                ) : draft.progressStyle === 'pips' ? (
                  <div style={{ display: 'flex', gap: 3 }}>
                    {Array.from({ length: 12 }, (_, i) => (
                      <span
                        key={i}
                        style={{
                          flex: 1,
                          height: 8,
                          borderRadius: 2.5,
                          background: i < 8 ? 'linear-gradient(180deg, rgb(var(--apx-accent-bright)) 0%, rgb(var(--apx-accent)) 100%)' : 'rgb(var(--apx-s1))',
                          boxShadow: i < 8 ? '0 0 6px rgba(var(--apx-accent), 0.5)' : 'inset 0 1px 2px rgba(0,0,0,0.4)',
                        }}
                      />
                    ))}
                  </div>
                ) : (
                  <div style={{ height: 6, borderRadius: 999, background: 'rgb(var(--apx-s1))', boxShadow: 'inset 0 1px 2px rgba(0,0,0,0.40)', overflow: 'hidden' }}>
                    <span style={{ display: 'block', width: '62%', height: '100%', borderRadius: 999, background: 'rgb(var(--apx-accent))', boxShadow: '0 0 10px rgba(var(--apx-accent), 0.70)' }} />
                  </div>
                )}
              </div>
            )}

            {/* CIRCLE + CONTEXT ROW lado a lado */}
            <div style={{ display: 'flex', gap: 9, alignItems: 'stretch' }}>
              <div className={classes.pvCard} style={{ flexShrink: 0, width: 74, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 8 }}>
                <span style={{ position: 'relative', width: 46, height: 46, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  <svg width={46} height={46} style={{ position: 'absolute', inset: 0 }}>
                    <circle cx={23} cy={23} r={18} fill="none" stroke="rgb(var(--apx-s3))" strokeWidth={draft.circleStyle === 'thin' ? 2.5 : 5} strokeDasharray={draft.circleStyle === 'ticks' ? '2.6 2' : undefined} />
                    <circle cx={23} cy={23} r={18} fill="none" stroke="rgb(var(--apx-accent))" strokeWidth={draft.circleStyle === 'thin' ? 2.5 : 5} strokeDasharray={draft.circleStyle === 'ticks' ? '2.6 2' : '71 42'} strokeDashoffset={draft.circleStyle === 'ticks' ? 42 : 0} strokeLinecap={draft.circleStyle === 'thin' ? 'round' : undefined} transform="rotate(-90 23 23)" style={{ filter: 'drop-shadow(0 0 4px rgba(var(--apx-accent), 0.55))' }} />
                  </svg>
                  <b style={{ fontFamily: "'Geist Mono', monospace", fontSize: 9.5, fontWeight: 700, fontVariantNumeric: 'tabular-nums' }}>62%</b>
                </span>
              </div>
              <div className={classes.previewRow} style={{ flex: 1 }}>
                <i>
                  <LibIcon icon="car" fixedWidth />
                </i>
                Vehicle options
                <LibIcon icon="chevron-right" fixedWidth />
              </div>
            </div>

            {/* DIALOG — botões e header em miniatura */}
            <div className={classes.pvCard} style={{ padding: 0 }}>
              <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 7, padding: '8px 10px 7px' }}>
                <span style={{ width: 20, height: 20, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', borderRadius: 'var(--apx-radius-sm)', background: 'rgba(var(--apx-accent), 0.12)', border: '1px solid rgba(var(--apx-accent), 0.28)', color: 'rgb(var(--apx-accent-bright))', fontSize: 9 }}>
                  <LibIcon icon="circle-exclamation" fixedWidth />
                </span>
                <b style={{ fontSize: 11, fontWeight: 700 }}>Delete vehicle?</b>
                <span style={{ position: 'absolute', left: 0, right: '30%', bottom: 0, height: 1.5, background: 'linear-gradient(90deg, rgb(var(--apx-accent)) 0%, rgba(var(--apx-accent), 0) 100%)' }} />
              </div>
              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 6, padding: '7px 9px 8px', background: 'rgba(var(--apx-s1), 0.6)', borderTop: '1px solid rgb(var(--apx-line-1))' }}>
                <span style={{ padding: '3px 9px', borderRadius: 'var(--apx-radius-sm)', background: 'rgba(var(--apx-s3), 0.85)', border: '1px solid rgb(var(--apx-line-2))', fontSize: 9.5, fontWeight: 600 }}>CANCEL</span>
                <span style={{ padding: '3px 9px', borderRadius: 'var(--apx-radius-sm)', background: 'rgb(var(--apx-accent))', border: '1px solid rgba(255,255,255,0.14)', color: 'rgb(var(--apx-ink))', fontSize: 9.5, fontWeight: 700, boxShadow: 'inset 0 1px 0 rgba(255,255,255,0.18)' }}>CONFIRM</span>
              </div>
            </div>
          </div>
        </div>
        <div className={classes.foot}>
          <button type="button" className={classes.ghostBtn} onClick={() => update({ ...DEFAULT_SETTINGS })}>
            Reset to default
          </button>
          <button type="button" className={classes.secBtn} onClick={cancel}>
            Cancel
          </button>
          <button type="button" className={classes.priBtn} onClick={save}>
            <LibIcon icon="floppy-disk" fixedWidth />
            Save
          </button>
        </div>
      </div>
    </div>
  );
};

export default ApexSettings;
