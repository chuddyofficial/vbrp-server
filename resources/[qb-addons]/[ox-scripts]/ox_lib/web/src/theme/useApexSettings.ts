import React from 'react';
import { getSettings, subscribeSettings, ThemeSettings } from './apex';

/* Hook para as variantes estruturais — só dispara re-render quando um
   ESTILO muda (cores são CSS vars e nunca passam por aqui). */
export const useApexSettings = (): ThemeSettings => {
  const [settings, setSettings] = React.useState<ThemeSettings>(getSettings());

  React.useEffect(() => subscribeSettings(setSettings), []);

  return settings;
};
