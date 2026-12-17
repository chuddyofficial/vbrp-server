import Notifications from './features/notifications/NotificationWrapper';
import CircleProgressbar from './features/progress/CircleProgressbar';
import Progressbar from './features/progress/Progressbar';
import TextUI from './features/textui/TextUI';
import InputDialog from './features/dialog/InputDialog';
import ContextMenu from './features/menu/context/ContextMenu';
import { useNuiEvent } from './hooks/useNuiEvent';
import { setClipboard } from './utils/setClipboard';
import { fetchNui } from './utils/fetchNui';
import AlertDialog from './features/dialog/AlertDialog';
import ListMenu from './features/menu/list';
import Dev from './features/dev';
import { isEnvBrowser } from './utils/misc';
import SkillCheck from './features/skillcheck';
import RadialMenu from './features/menu/radial';
import ApexSettings from './features/settings';
import { applyTheme, ThemeSettings } from './theme/apex';
import { theme } from './theme';
import { MantineProvider } from '@mantine/core';
import { useConfig } from './providers/ConfigProvider';

const App: React.FC = () => {
  const { config } = useConfig();

  useNuiEvent('setClipboard', (data: string) => {
    setClipboard(data);
  });

  /* Tema Apex — o Lua empurra o guardado/forçado no arranque e em
     broadcasts; aplicar é só trocar CSS vars, nunca re-renderiza nada. */
  useNuiEvent<Partial<ThemeSettings>>('apxTheme', (data) => {
    applyTheme(data);
  });

  fetchNui('init');
  /* pede o tema guardado ao Lua (à prova de reload do NUI) */
  fetchNui('apxThemeReady').catch(() => {});

  return (
    <MantineProvider withNormalizeCSS withGlobalStyles theme={{ ...theme, ...config }}>
      <Progressbar />
      <CircleProgressbar />
      <Notifications />
      <TextUI />
      <InputDialog />
      <AlertDialog />
      <ContextMenu />
      <ListMenu />
      <RadialMenu />
      <SkillCheck />
      {/* clicável — montada DEPOIS dos wrappers full-screen, senão ficam por
          cima do rato (lição do redesign anterior) */}
      <ApexSettings />
      {isEnvBrowser() && <Dev />}
    </MantineProvider>
  );
};

export default App;
