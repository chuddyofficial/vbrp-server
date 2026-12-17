'use strict';
/* ══════════════════════════════════════════════════════════════════════════
   apex_carradio · html/music.js                                      v3 · new
   ══════════════════════════════════════════════════════════════════════════
   VAULTLINE MUSIC — the whole audio side of the head unit.

   Written from nothing. Not a search box with a play button: a music app.
   Search gives you songs, albums, artists and playlists as things you can
   open, because the server talks to the real YouTube Music API rather than
   scraping a results page. You can like, build playlists, rename and reorder
   and recolour them, queue tracks, start a radio from anything, read lyrics,
   and every one of those survives a reconnect — they are kept by the server
   against the character, not by the browser against one PC.

   ── WHAT IS ACTUALLY HARD HERE, AND WHERE IT IS SOLVED ───────────────────
   1  CEF OPENS EVERY PAGE WITH THE AUTOPLAY GATE SHUT. An AudioContext built
      before the page has seen a real click stays `suspended` — and a
      suspended context still accepts connections and still reports the media
      element as playing. It simply never reaches a speaker. So nothing you
      need to HEAR is allowed to depend on WebAudio: media elements and the
      YouTube player carry the sound, and the WebAudio graph is a garnish that
      adds muffling when the browser permits it.                    (§4, §5)

   2  "PLAYING" AND "AUDIBLE" ARE DIFFERENT THINGS. A YouTube player will roll
      happily, clock advancing, at volume 0 or muted, and no API in the page
      can tell that no sound came out. So the volume is not merely sent, it is
      READ BACK and compared every tick; a player that will not take the
      number gets rebuilt, and a rebuilt one that still refuses is failed over
      rather than left lying about.                                      (§3)

   3  EVERY CAR IS A SEPARATE STEREO. What plays is broadcast per vehicle and
      every client near it plays it locally, at its own distance-and-doors
      volume, seeked to the same second. Only the client that pressed play
      advances the running order, or a driver and a passenger would both skip
      to the next song at the same moment.                           (§5, §6)

   4  A FIELD REBUILT ON EVERY KEYSTROKE LOSES FOCUS MID-WORD. The search
      input lives in index.html and is never re-created; only the results
      under it are.                                                      (§8)

   ── WHAT THE REST OF THE UNIT CALLS IN HERE ──────────────────────────────
     currentTrack()  renderNowPlaying()  renderNowPlayingLite()
     togglePlay()    muAdvance()         muPrev()      muPaint()
     applyAllVol()   applyMyVolume()     mediaUnlock() MEDIA.duck
     muLoad()        muOnOpen()          muNui()       soundCheck()
     muCloseMenu()   muCloseDialog()     muStart()     muPlayId()
     muPlayHome()    muPauseResume()     muStopMine()  muSong()  MU.lib
   ══════════════════════════════════════════════════════════════════════════ */

/* ══════════════════════════════════════════════════════════════════════════
   1 · CONSTANTS AND SMALL HELPERS
   ══════════════════════════════════════════════════════════════════════════ */

const MU_LOCAL       = '__local__';   // stream id for "no car to broadcast to"
const MU_EMBED_GRACE = 7000;          // ms an embed gets to make a sound
const MU_EMBED_STALL = 24000;         // …and the hard deadline while buffering
const MU_READY_GRACE = 15000;         // ms before "youtube.com is unreachable"
const MU_DRIFT       = 4.0;           // s of drift a passenger tolerates
const MU_SAVE_WAIT   = 1400;          // ms of quiet before the library is saved

const MU_NOART = 'linear-gradient(135deg,#2b2b34,#131318)';

/* playlist covers. An index into this, not a colour, so a playlist made today
   still looks right if the palette is ever retuned. */
const MU_ARTS = [
  'linear-gradient(135deg,#ff2d55,#7b1030)',
  'linear-gradient(135deg,#0088FF,#00c3d0)',
  'linear-gradient(135deg,#ff9230,#ff4245)',
  'linear-gradient(135deg,#34c759,#00c0e8)',
  'linear-gradient(135deg,#db34f2,#ff375f)',
  'linear-gradient(135deg,#64748b,#1e293b)',
  'linear-gradient(135deg,#facc15,#a16207)',
  'linear-gradient(135deg,#06b6d4,#4338ca)',
];
const muArtOf = i => MU_ARTS[(Number(i) || 0) % MU_ARTS.length];

const muNow = () => Date.now() / 1000;
const muPlural = (n, w) => L((n === 1 ? '1 ' : '{n} ') + w + (n === 1 ? '' : 's'), { n });

/* A rolling log the sound check reads back. Bounded, because a stall can
   otherwise produce a line a second for as long as the session lasts. */
function muLog() {
  const line = Array.prototype.slice.call(arguments).join(' ');
  MU.log.push(new Date().toLocaleTimeString('en-GB') + '  ' + line);
  if (MU.log.length > 90) MU.log.shift();
  console.log('[music]', line);
}

/* CSS background for anything with cover art. A URL when we have one, a stable
   gradient when we do not — stable so the same song is not a different colour
   every time it is drawn. */
function muArt(img, fallback) {
  if (typeof img === 'string' && img && /^(https?:|data:)/i.test(img)) {
    return 'url("' + img.replace(/"/g, '%22') + '") center / cover no-repeat';
  }
  return fallback || MU_NOART;
}
function muHashArt(key) {
  let h = 0;
  const s = String(key || '');
  for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) | 0;
  return muArtOf(Math.abs(h));
}

const muLen = s => (!s || s <= 0) ? '' : fmtTime(s);

/* ══════════════════════════════════════════════════════════════════════════
   2 · STATE
   ══════════════════════════════════════════════════════════════════════════ */

const MU = {
  /* the catalogue of everything we have ever seen, so a playlist only has to
     remember ids and a song is described in exactly one place */
  songs: new Map(),

  likes: [],        // ids, newest first
  lib: [],          // ids saved to "Your songs"
  playlists: [],    // { id, name, note, art, made, tracks: [id] }
  recents: [],      // ids, newest first
  queue: [],        // ids queued by hand — played before the running order

  now: null,        // the id that is playing
  order: [],        // the running order this track came from
  idx: -1,
  ctx: { k: 'lib', label: N('Your library'), id: null },

  /* screen */
  view: 'home',
  openPl: null,           // a playlist of the driver's
  page: null,             // a remote album/playlist page { kind, id, t, a, img, tracks }
  pageLoading: false,
  full: false,
  fullTab: 'next',
  lyrics: null,           // { vid, text, source } | { vid, none: true }

  /* search */
  q: '',
  results: null,
  searching: false,
  filter: 'all',
  sugg: [],
  suggPick: -1,

  /* the YouTube Music home feed */
  home: null,
  homeState: 'idle',      // idle | loading | ready | failed

  status: '',             // a line the body shows about playback
  log: [],
  audioMode: 'auto',
  cfg: { mode: 'auto', piped: [], invidious: [], quality: 'small', persist: true },
  radios: [],
  loaded: false,
  wired: false,
  seeded: false,          // the shipped tracks have been offered once
  saveTimer: null,
};

/* ══════════════════════════════════════════════════════════════════════════
   3 · THE LIBRARY
   ══════════════════════════════════════════════════════════════════════════
   One record per song, in `MU.songs`; everything else holds ids. A track that
   turns up in a playlist, in the likes and in the history is stored once, so
   renaming it or learning its real duration fixes it everywhere at once.

   Persistence is the SERVER's (see server/music.lua). localStorage is kept as
   well, but only as a first paint: it is what the app draws with in the tenth
   of a second before the server answers, and what it falls back to if the
   server has persistence switched off. */

const MU_KEY = 'cp_music_v4';

function muSong(id) { return MU.songs.get(id) || null; }

/* Take a track from anywhere (a search, a playlist, the shipped list) and put
   it in the catalogue, merging rather than replacing: a later sighting usually
   knows MORE (a real duration, better art) but occasionally knows less, and a
   blank field must never overwrite a good one. */
function muPut(raw) {
  if (!raw || !raw.id) return null;
  const id = String(raw.id);
  const old = MU.songs.get(id);
  const s = old || {
    id: id,
    kind: id.indexOf('yt:') === 0 ? 'yt' : (/^https?:/i.test(id) ? 'url' : 'file'),
    vid: id.indexOf('yt:') === 0 ? id.slice(3) : null,
    t: 'Unknown', a: '', alb: null, len: 0, img: null, grad: muHashArt(id),
  };
  if (raw.t) s.t = String(raw.t);
  if (raw.a) s.a = String(raw.a);
  if (raw.alb) s.alb = String(raw.alb);
  if (raw.len > 0) s.len = Math.round(Number(raw.len));
  if (raw.img) s.img = String(raw.img);
  if (raw.grad) s.grad = raw.grad;
  /* YouTube always has a thumbnail even when the search did not hand one over */
  if (!s.img && s.vid) s.img = 'https://i.ytimg.com/vi/' + s.vid + '/mqdefault.jpg';
  MU.songs.set(id, s);
  return s;
}

function muSongArt(s) { return s ? muArt(s.img, s.grad) : MU_NOART; }

/* The duration a track really turned out to be. Search results lie by omission
   all the time (0 for anything YouTube did not label), and a seek bar with no
   length is a seek bar you cannot use. */
function muSetDur(id, d) {
  const s = muSong(id);
  if (!s || !(d > 0)) return;
  const v = Math.round(d);
  if (s.len === v) return;
  s.len = v;
  muSaveSoon();
}

/* ── likes ─────────────────────────────────────────────────────────────── */
function muLiked(id) { return MU.likes.indexOf(id) >= 0; }
function muToggleLike(id) {
  if (!id) return;
  const i = MU.likes.indexOf(id);
  if (i >= 0) { MU.likes.splice(i, 1); say(L('Removed from liked songs')); }
  else { MU.likes.unshift(id); say(L('Added to liked songs'), 'success'); }
  muSaveSoon();
  muPaint();
}

/* ── your songs ────────────────────────────────────────────────────────── */
function muInLib(id) { return MU.lib.indexOf(id) >= 0; }
function muLibAdd(id, quiet) {
  if (!id || muInLib(id)) return;
  MU.lib.unshift(id);
  muSaveSoon();
  if (!quiet) say(L('Saved to your songs'), 'success');
  muPaint();
}
function muLibRemove(id) {
  const i = MU.lib.indexOf(id);
  if (i < 0) return;
  MU.lib.splice(i, 1);
  muSaveSoon();
  say(L('Removed from your songs'));
  muPaint();
}

/* ── playlists ─────────────────────────────────────────────────────────── */
function muPl(id) { return MU.playlists.find(p => p.id === id) || null; }

function muPlNew(name, note, art) {
  const p = {
    id: 'p' + Date.now().toString(36) + Math.floor(Math.random() * 1e4).toString(36),
    name: (name || 'New playlist').slice(0, 60),
    note: (note || '').slice(0, 160),
    art: art != null ? Number(art) : Math.floor(Math.random() * MU_ARTS.length),
    made: Math.floor(Date.now() / 1000),
    tracks: [],
  };
  MU.playlists.unshift(p);
  muSaveSoon();
  return p;
}

function muPlAdd(plId, songId, quiet) {
  const p = muPl(plId);
  if (!p || !songId) return;
  if (p.tracks.indexOf(songId) >= 0) { if (!quiet) say(L('Already in {name}', { name: p.name })); return; }
  p.tracks.push(songId);
  muSaveSoon();
  if (!quiet) say(L('Added to {name}', { name: p.name }), 'success');
  muPaint();
}

function muPlAddMany(plId, ids) {
  const p = muPl(plId);
  if (!p) return;
  let n = 0;
  ids.forEach(id => { if (p.tracks.indexOf(id) < 0) { p.tracks.push(id); n++; } });
  muSaveSoon();
  say(n ? (n === 1 ? L('Added 1 song to {name}', { name: p.name }) : L('Added {n} songs to {name}', { n, name: p.name })) : L('Already in {name}', { name: p.name }),
      n ? 'success' : 'inform');
  muPaint();
}

function muPlRemoveAt(plId, i) {
  const p = muPl(plId);
  if (!p || i < 0 || i >= p.tracks.length) return;
  p.tracks.splice(i, 1);
  muSaveSoon();
  muPaint();
}

function muPlMove(plId, i, dir) {
  const p = muPl(plId);
  if (!p) return;
  const j = i + dir;
  if (j < 0 || j >= p.tracks.length) return;
  const t = p.tracks[i];
  p.tracks[i] = p.tracks[j];
  p.tracks[j] = t;
  muSaveSoon();
  muPaint();
}

function muPlDelete(plId) {
  const i = MU.playlists.findIndex(p => p.id === plId);
  if (i < 0) return;
  const name = MU.playlists[i].name;
  MU.playlists.splice(i, 1);
  if (MU.openPl === plId) { MU.openPl = null; MU.view = 'home'; }
  muSaveSoon();
  say(L('Deleted {name}', { name }));
  muRender();
}

/* ── queue and history ─────────────────────────────────────────────────── */
function muQueueAdd(id, next) {
  if (!id) return;
  if (next) MU.queue.unshift(id); else MU.queue.push(id);
  muSaveSoon();
  say(next ? L('Playing next') : L('Added to the queue'), 'success');
  muPaint();
}
function muQueueClear() { MU.queue = []; muSaveSoon(); say(L('Queue cleared')); muPaint(); }

function muRecent(id) {
  if (!id) return;
  MU.recents = [id].concat(MU.recents.filter(x => x !== id)).slice(0, 60);
  muSaveSoon();
}

/* ── persistence ───────────────────────────────────────────────────────── */
/* Only the songs something still POINTS AT are written. Without this the
   catalogue grows by every search result a driver ever scrolled past, for
   ever, and the save payload eventually gets big enough to notice. */
function muPack() {
  const keep = new Set();
  const add = id => { if (id) keep.add(id); };
  MU.likes.forEach(add);
  MU.lib.forEach(add);
  MU.recents.forEach(add);
  MU.queue.forEach(add);
  MU.playlists.forEach(p => p.tracks.forEach(add));
  add(MU.now);

  const songs = {};
  keep.forEach(id => {
    const s = MU.songs.get(id);
    if (s) songs[id] = { id: s.id, vid: s.vid, t: s.t, a: s.a, alb: s.alb, len: s.len, img: s.img };
  });
  return {
    v: 4, songs: songs, seeded: !!MU.seeded,
    likes: MU.likes.slice(), lib: MU.lib.slice(), recents: MU.recents.slice(),
    queue: MU.queue.slice(),
    playlists: MU.playlists.map(p => ({
      id: p.id, name: p.name, note: p.note, art: p.art, made: p.made, tracks: p.tracks.slice(),
    })),
  };
}

function muUnpack(data) {
  if (!data || typeof data !== 'object') return false;
  Object.keys(data.songs || {}).forEach(id => muPut(data.songs[id]));
  MU.seeded = !!data.seeded;
  const ok = id => typeof id === 'string' && MU.songs.has(id);
  MU.likes   = (data.likes || []).filter(ok);
  MU.lib     = (data.lib || []).filter(ok);
  MU.recents = (data.recents || []).filter(ok);
  MU.queue   = (data.queue || []).filter(ok);
  MU.playlists = (data.playlists || []).map(p => ({
    id: String(p.id || ''),
    name: String(p.name || 'Playlist'),
    note: String(p.note || ''),
    art: Number(p.art) || 0,
    made: Number(p.made) || 0,
    tracks: (p.tracks || []).filter(ok),
  })).filter(p => p.id);
  return true;
}

/* Debounced hard. Reordering a playlist or dragging a slider produces a change
   every few milliseconds and not one of them is worth a round trip. */
function muSaveSoon() {
  if (MU.saveTimer) clearTimeout(MU.saveTimer);
  MU.saveTimer = setTimeout(muSaveNow, MU_SAVE_WAIT);
}
function muSaveNow() {
  MU.saveTimer = null;
  const packed = muPack();
  try {
    localStorage.setItem(MU_KEY, JSON.stringify(packed));
    /* whose library that is, so the next session can tell */
    if (MU.who) localStorage.setItem(MU_KEY + ':who', MU.who);
  } catch (e) { /* full or blocked */ }
  if (MU.cfg.persist !== false) post('mxSave', packed);
}

/* A character with nothing saved starts with nothing — not with whatever the
   last character on this PC left behind. */
function muResetLibrary() {
  MU.likes = []; MU.lib = []; MU.recents = []; MU.queue = []; MU.playlists = [];
  MU.seeded = false;
}

/* Called by app.js while the tablet is opening, and therefore SYNCHRONOUS: it
   fills the app from localStorage so the first paint has something in it, and
   asks the server in the background. The server's copy wins when it lands,
   because it is the one that followed the character here. */
function muLoad() {
  if (!MU.loaded) {
    try {
      const raw = localStorage.getItem(MU_KEY);
      if (raw) muUnpack(JSON.parse(raw));
    } catch (e) { /* nothing saved, or unreadable */ }
    MU.loaded = true;
  }
  if (MU.cfg.persist === false) return;
  post('mxLoad').then(data => {
    const who = data && data.who != null ? String(data.who) : null;
    /* whose library is in memory right now: the last load's, or on the first
       open of a session, whoever's the localStorage copy was saved for */
    let held = MU.who || null;
    if (!held) { try { held = localStorage.getItem(MU_KEY + ':who'); } catch (e) { held = null; } }
    if (!data || data === false || data.empty) {
      if (who && held && held !== who) {
        /* ⚠ ANOTHER CHARACTER'S LIBRARY. Multi-character servers keep the
           same browser across characters; migrating here handed one
           character's playlists to the next. */
        muResetLibrary();
        MU.who = who;
        muPaint();
        return;
      }
      /* nothing on the server yet — push what this browser had, so a driver
         who used the app before this update does not lose their playlists */
      if (who) MU.who = who;
      if (MU.playlists.length || MU.likes.length || MU.lib.length) muSaveNow();
      return;
    }
    muUnpack(data);
    if (who) MU.who = who;
    muPaint();
  });
}

/* ══════════════════════════════════════════════════════════════════════════
   4 · THE YOUTUBE PLAYER
   ══════════════════════════════════════════════════════════════════════════
   A real, off-screen YouTube player, one per audible car. Everything that used
   to go wrong is answered rather than worked around:

   THE IFRAME  is ours. It is built here with `allow="autoplay"` and `mute=0`
               in the URL and only then handed to the API, so the very first
               frame of playback is already unmuted — nothing has to un-mute it
               afterwards, and that is precisely the step that fails in silence.
               It is also in the DOM and loading before the API script has
               finished downloading, and keeps playing if it never arrives.
   AUTOPLAY    is asked for WITH SOUND, because the game's browser allows it. A
               muted restart is kept as a last resort but is deliberately LATE:
               a player that got permission only because it was muted may
               refuse to unmute again, so muting early buys a start and costs
               the audio.
   VOLUME      is read back, not merely sent. `getVolume()` and `isMuted()` are
               compared against what was asked for on every tick, because
               "playing" and "audible" are different things and the gap between
               them is a progress bar moving in total silence.
   FAILURE     is reported. A video that forbids embedding, was removed or went
               private says so and the queue moves on, instead of leaving the
               screen claiming to play.                                       */

const YTAPI = { state: 'idle', waiting: [] };

function ytFlush() { YTAPI.waiting.splice(0).forEach(fn => { try { fn(); } catch (e) { } }); }

function ytWhenReady(fn) {
  if (YTAPI.state === 'ready' || YTAPI.state === 'failed') { fn(); return; }
  YTAPI.waiting.push(fn);
  if (YTAPI.state !== 'idle') return;
  YTAPI.state = 'loading';
  /* ⚠ the API claims the global `YT`; ours is YTP, and never the two shall meet */
  window.onYouTubeIframeAPIReady = () => {
    YTAPI.state = 'ready';
    muLog('YouTube IFrame API ready');
    ytFlush();
  };
  const s = document.createElement('script');
  s.src = 'https://www.youtube.com/iframe_api';
  s.onerror = () => {
    if (YTAPI.state === 'ready') return;
    YTAPI.state = 'failed';
    muLog('the IFrame API would not load — falling back to the raw protocol');
    ytFlush();
  };
  document.head.appendChild(s);
  setTimeout(() => {
    if (YTAPI.state !== 'loading') return;
    YTAPI.state = 'failed';
    muLog('the IFrame API timed out — falling back to the raw protocol');
    ytFlush();
  }, 9000);
}
/* start it downloading now: by the time anybody presses play it is in memory */
ytWhenReady(() => { });

const YTP = { all: new Map(), seq: 0 };

function ytErrText(code) {
  if (code === 101 || code === 150) return L('the owner of that video blocks playback outside YouTube');
  if (code === 100) return L('that video was removed or is private');
  if (code === 2)   return L('that is not a valid YouTube id');
  if (code === 5)   return L('YouTube could not play that video in this browser');
  /* 153 means "I do not accept the page you are embedding me in" — a null or
     unusable origin. Every current FiveM build serves the NUI from
     https://cfx-nui-<resource>, which YouTube is happy with; seeing this at
     all means the game is on a build old enough to still use nui://, and the
     mirrors are the only way through. */
  if (code === 153) return L('YouTube would not accept this page as an embedder (error 153)');
  return L('YouTube refused that video (error {code})', { code });
}

function ytRaw(p, msg) {
  try { p.frame.contentWindow.postMessage(JSON.stringify(msg), '*'); } catch (e) { }
}

/* The real player object first; the raw postMessage protocol only when there
   is no object yet. Raw goes out BOTH with and without the widget id, because
   a player that distrusts a message simply drops it — and a dropped unMute is
   a video that plays with no sound. */
function ytCmd(p, func, args) {
  if (p.api && typeof p.api[func] === 'function') {
    try { p.api[func].apply(p.api, args || []); return true; } catch (e) { /* fall through */ }
  }
  if (!p.frame) return false;
  ytRaw(p, { event: 'command', func: func, args: args || [], id: p.key, channel: 'widget' });
  ytRaw(p, { event: 'command', func: func, args: args || [], channel: 'widget' });
  return true;
}

/* ⚠ SILENT MEANS MUTED, NOT "VOLUME 0", AND IT IS SAID IMMEDIATELY.
   A player that should not be heard at all is asked to MUTE, and it is asked
   before it is ready, because a command sent to a player that is still building
   itself is dropped while its first frame of audio is not. Volume 0 on its own
   is a number that only takes effect once the player is listening: until then
   the video is rolling at whatever YouTube starts it at. That is where the burst
   of somebody else's music on every car door came from. */
function ytSetVolume(p, v) {
  p.want = clamp(Math.round(v), 0, 100);
  /* ⚠ SAY IT, DO NOT GUESS IT. `p.muted` is what the player was last READ to
     be, and it is only read four times a second — so "unmute if I think it is
     muted" got the answer wrong for as long as half a second every time a car
     came into earshot, and the reverse for a car leaving it. Both directions are
     stated outright on every change instead; unMute and mute are idempotent, and
     the belief is updated so the pump's read-back can still catch a refusal. */
  if (p.want > 0) ytCmd(p, 'unMute'); else ytCmd(p, 'mute');
  p.muted = !(p.want > 0);
  if (!p.ready) return;
  ytCmd(p, 'setVolume', [p.want]);
}

function ytApplySeek(p) {
  const at = p.pendingSeek;
  p.pendingSeek = null;
  if (at == null) return;
  const d = p.dur > 0 ? p.dur : 0;
  /* past the end: let the video END instead of wrapping to the start. A stale
     track from a car nobody is driving used to loop for every passer-by. */
  if (d > 0 && at >= d - 0.5) { ytCmd(p, 'seekTo', [Math.max(0, d - 0.25), true]); return; }
  if (at > 1.5) ytCmd(p, 'seekTo', [at, true]);
}

function ytOnState(p, s) {
  if (typeof s !== 'number' || p.dead) return;
  p.state = s;
  if (s === 1) {                                   // PLAYING
    if (!p.sounded) { p.sounded = true; muLog('embed rolling · ' + p.vid); }
    p.kicks = 0;
    p.ended = false;
    /* the unmute rides this transition — the one Chrome always allows.
       setVolume goes out either way, so a player that came up far away and
       silent still holds the right number when it comes back into range.
       ⚠ And the mute rides it too: this is the first moment a player that
       started out of earshot can be silenced for certain. */
    if (p.want > 0) ytCmd(p, 'unMute'); else ytCmd(p, 'mute');
    ytCmd(p, 'setVolume', [p.want]);
    if (p.pendingSeek != null) ytApplySeek(p);
  } else if (s === 0) {                            // ENDED
    p.ended = true;
    if (p.onEnd) p.onEnd();
  } else if (s === 2 || s === 5) {                 // PAUSED / CUED
    if (!p.ended && !p.paused) ytCmd(p, 'playVideo');
  }
}

/* Four times a second: read the player, keep it rolling, decide whether it has
   failed. This is the only place that gets to decide that. */
function ytPump(p) {
  if (p.dead) return;
  if (p.api) {
    try {
      if (typeof p.api.getPlayerState === 'function') p.state = p.api.getPlayerState();
      if (typeof p.api.getCurrentTime === 'function') {
        const c = p.api.getCurrentTime();
        if (typeof c === 'number') p.cur = c;
      }
      if (typeof p.api.isMuted === 'function') p.muted = !!p.api.isMuted();
      if (typeof p.api.getDuration === 'function') {
        const d = p.api.getDuration();
        if (d > 0) p.dur = d;
      }
      if (p.state === 1 && !p.sounded) p.sounded = true;
    } catch (e) { /* still building itself */ }
  } else if (p.frame) {
    /* the raw protocol ignores every command until it has been told we are
       listening — and it is NOT listening when the iframe fires `load` */
    ytRaw(p, { event: 'listening', id: p.key, channel: 'widget' });
  }

  const age = Date.now() - p.born;

  if (!p.ready) {
    if (age > MU_READY_GRACE && !p.reported) {
      p.reported = true;
      if (p.onFail) p.onFail('no-connection', L('the game browser never reached youtube.com'));
    }
    return;
  }
  if (p.paused) { if (p.state === 1) ytCmd(p, 'pauseVideo'); return; }

  if (p.state === 1) {
    /* ⚠ A PLAYER THAT IS MEANT TO BE SILENT IS NOT A PLAYER THAT IS FAILING.
       Most of the players on screen belong to other people's cars, out of
       earshot, and asking for volume 0 is the correct state for them: the trap
       below would read the volume back, call it wrong, and eventually rebuild
       and then fail a stream that was doing exactly what it was told. All that
       is owed here is that the mute really is on. */
    if (p.want === 0) {
      p.volMiss = 0;
      if (p.muted === false) ytCmd(p, 'mute');
      if (p.pendingSeek != null) ytApplySeek(p);
      return;
    }
    /* ── the silence trap ──────────────────────────────────────────────────
       A player can roll with the clock advancing while muted or at volume 0,
       and nothing in the UI can tell. So the number is READ BACK and compared.
       If it does not match, ask again — and if it will not take the number for
       three seconds straight, rebuild the player from scratch. */
    let real = null;
    try { if (p.api && typeof p.api.getVolume === 'function') real = p.api.getVolume(); } catch (e) { }
    const wrong = (p.want > 0 && p.muted) || (real != null && Math.abs(real - p.want) > 2);
    if (wrong) {
      p.volMiss++;
      if (p.want > 0) ytCmd(p, 'unMute');
      ytCmd(p, 'setVolume', [p.want]);
      if (p.volMiss === 4) {
        muLog('rolling but reports muted=' + p.muted + ' volume=' + real +
              ' (asked for ' + p.want + ') · ' + p.vid);
      }
      if (p.volMiss > 12) {
        /* Escalate, and KEEP escalating. A rebuild that fails the same way used
           to be the end of the ladder — the flag was set, the branch stopped
           firing, and the player sat there refusing the volume for ever while
           the screen cheerfully claimed to be playing. */
        if (!p.rebuilt) {
          p.rebuilt = true;
          muLog('the player will not accept a volume — rebuilding it · ' + p.vid);
          ytRebuild(p);
        } else if (!p.reported) {
          p.reported = true;
          muLog('the rebuilt player will not accept a volume either · ' + p.vid);
          if (p.onFail) p.onFail('silent', L('the YouTube player is running but refuses to unmute'));
        }
      }
    } else {
      p.volMiss = 0;
      if (!p.audible) {
        p.audible = true;
        muLog('audible · ' + p.vid + ' — volume ' + (real != null ? real : p.want) + ', muted ' + p.muted);
      }
    }
    if (p.pendingSeek != null) ytApplySeek(p);
    return;
  }
  if (p.ended) return;

  /* BUFFERING is normally a good sign and is left alone — except that a player
     which cannot decode the stream at all sits in it for ever, perfectly
     content, making no sound and reporting no error. That is the exact shape of
     the silence this file exists to abolish, so it gets a deadline too. */
  if (p.state === 3) {
    if (!p.sounded && age > MU_EMBED_STALL && !p.reported) {
      p.reported = true;
      if (p.onFail) p.onFail('stalled', L('the video buffered but never played'));
    }
    return;
  }

  /* it should be playing and it is not */
  p.kicks++;
  ytCmd(p, 'playVideo');
  /* One muted restart, once, and LATE. Muted playback is allowed everywhere so
     it is a genuine last resort for a gate — but it is also the easiest way to
     end up with a video running in silence, because a player that only got
     permission BECAUSE it was muted may refuse to unmute again. So it does not
     fire on a slow start; it fires only when the thing plainly has not begun. */
  if (!p.triedMuted && !p.sounded && age > 5000) {
    p.triedMuted = true;
    muLog('will not start with sound — one muted retry · ' + p.vid);
    ytCmd(p, 'mute');
    ytCmd(p, 'playVideo');
  }
  if (!p.sounded && age > MU_EMBED_GRACE && !p.reported) {
    p.reported = true;
    if (p.onFail) p.onFail('no-start', L('the embedded player never started'));
  }
}

/* ── the iframe ──────────────────────────────────────────────────────────
   Built BY HAND, then handed to the API rather than letting the API build it.
   Two attributes are worth owning:

     `allow`  autoplay is a permissions-policy feature, and a cross-origin
              iframe only inherits it when the embedding element delegates it.
              Current API versions do set this themselves — but "current
              version of a script fetched at runtime from someone else's CDN"
              is not something to rest a car stereo on.
     `mute`   stated in the URL, so the FIRST FRAME of playback already has the
              right of it and nothing has to fix it afterwards. A stream that is
              meant to be heard starts unmuted (mute=0), and one that is not
              starts muted (mute=1).

   ⚠ THIS IS "YOU HEAR SOMEBODY ELSE'S MUSIC WHEN YOU GET IN OR OUT OF A CAR".
   Every car door asks the server for the whole list of what is playing, and each
   car nearby gets a player. Those players are created SILENT — volume 0 — but
   the URL said mute=0 and autoplay=1, so YouTube rolled the video with sound at
   its own default volume and kept it until our setVolume(0) landed, a quarter of
   a second later. A quarter of a second of a stranger's song, out of every car
   in the street, every time you opened a door.
   A player that comes up muted can still be unmuted when you walk over to it,
   and if it ever refuses, ytPump's ladder rebuilds it unmuted from frame one. */
function ytBuildIframe(p) {
  const f = document.createElement('iframe');
  f.id = 'ytFrame' + p.key;
  f.setAttribute('allow', 'autoplay; encrypted-media');
  f.setAttribute('frameborder', '0');
  f.setAttribute('scrolling', 'no');
  const q = ['autoplay=1', 'mute=' + (p.want > 0 ? '0' : '1'),
             'controls=0', 'disablekb=1', 'playsinline=1',
             'rel=0', 'fs=0', 'iv_load_policy=3', 'modestbranding=1',
             'enablejsapi=1', 'widgetid=' + p.key];
  /* only a real http(s) page may claim an origin; a build old enough to serve
     the NUI from nui:// has none YouTube will accept, and sending one anyway is
     what turns a playable video into error 153 */
  if (/^https?:/i.test(location.origin || '')) q.push('origin=' + encodeURIComponent(location.origin));
  f.src = 'https://www.youtube.com/embed/' + p.vid + '?' + q.join('&');
  return f;
}

/* Passing an existing element makes the API ADOPT it instead of replacing it,
   so the attributes above survive. */
function ytAttach(p) {
  if (p.dead || p.api) return;
  if (YTAPI.state !== 'ready' || !window.YT || !window.YT.Player) return;
  try {
    p.api = new window.YT.Player(p.frame, {
      events: {
        onReady: e => {
          if (p.dead) return;
          p.ready = true;
          if (MU.cfg.quality) ytCmd(p, 'setPlaybackQuality', [MU.cfg.quality]);
          /* ⚠ THE VOLUME BEFORE THE UNMUTE, AND NO UNMUTE AT ALL FOR A PLAYER
             THAT IS MEANT TO BE SILENT. This used to unMute() unconditionally,
             which handed a car on the other side of the street full volume for
             as long as it took the next command to arrive. */
          ytCmd(p, 'setVolume', [p.want]);
          if (p.want > 0) { try { e.target.unMute(); } catch (err) { } }
          else ytCmd(p, 'mute');
          ytCmd(p, 'playVideo');
          if (p.pendingSeek != null) ytApplySeek(p);
        },
        onStateChange: e => { p.ready = true; ytOnState(p, e.data); },
        onError: e => {
          p.err = Number(e.data) || 0;
          p.reported = true;
          muLog('embed error ' + p.err + ' · ' + p.vid);
          if (p.onFail) {
            p.onFail(p.err === 101 || p.err === 150 ? 'no-embed' : 'refused',
                     ytErrText(p.err), p.err);
          }
        },
      },
    });
  } catch (err) {
    muLog('YT.Player would not attach (' + err + ') — using the raw protocol');
  }
}

/* Last resort for a player that is demonstrably rolling and demonstrably
   silent: throw the iframe away and start again — with the mute the URL asks
   for settled on the first frame rather than argued about afterwards — resuming
   where the old one had got to. Once per stream: a rebuild loop would be worse
   than the silence. */
function ytRebuild(p) {
  if (p.dead) return;
  const at = p.cur || 0;
  try { if (p.api && typeof p.api.destroy === 'function') p.api.destroy(); } catch (e) { }
  try { if (p.frame) p.frame.remove(); } catch (e) { }
  p.api = null; p.ready = false; p.state = -1; p.muted = false;
  p.volMiss = 0; p.sounded = false; p.audible = false; p.kicks = 0;
  p.born = Date.now();
  p.pendingSeek = at > 1.5 ? at : null;
  p.frame = ytBuildIframe(p);
  ($('ytHost') || document.body).appendChild(p.frame);
  ytWhenReady(() => ytAttach(p));
}

/* opts: { vol, seek, onEnd, onFail } */
function ytOpen(videoId, opts) {
  opts = opts || {};
  const key = ++YTP.seq;                    // NUMBER — the widget id must be one
  const p = {
    key: key, vid: videoId, api: null, frame: null,
    state: -1, muted: false,
    want: clamp(Math.round(opts.vol != null ? opts.vol : 100), 0, 100),
    cur: 0, dur: 0,
    pendingSeek: (opts.seek != null && opts.seek > 1.5) ? opts.seek : null,
    ready: false, sounded: false, audible: false, ended: false, paused: false,
    triedMuted: false, rebuilt: false, volMiss: 0,
    reported: false, dead: false, err: 0, kicks: 0, born: Date.now(),
    onEnd: opts.onEnd || null, onFail: opts.onFail || null,
  };
  YTP.all.set(key, p);
  p.frame = ytBuildIframe(p);
  ($('ytHost') || document.body).appendChild(p.frame);
  ytWhenReady(() => ytAttach(p));
  p.timer = setInterval(() => ytPump(p), 250);
  return p;
}

function ytClose(p) {
  if (!p || p.dead) return;
  p.dead = true;
  if (p.timer) { clearInterval(p.timer); p.timer = null; }
  try { if (p.api && typeof p.api.destroy === 'function') p.api.destroy(); } catch (e) { }
  try { if (p.frame) p.frame.remove(); } catch (e) { }
  p.api = null; p.frame = null;
  YTP.all.delete(p.key);
}

function ytPause(p, on) {
  if (!p) return;
  p.paused = !!on;
  ytCmd(p, on ? 'pauseVideo' : 'playVideo');
}

function ytSeek(p, at) {
  if (!p) return;
  p.pendingSeek = at;
  p.cur = at;
  if (p.ready) ytApplySeek(p);
}

function ytStats(p) {
  if (!p) return null;
  const out = {
    vid: p.vid, want: p.want, state: p.state, ready: p.ready,
    sounded: p.sounded, audible: p.audible, muted: p.muted,
    cur: Math.round(p.cur || 0), dur: Math.round(p.dur || 0),
    err: p.err, rebuilt: p.rebuilt, volMiss: p.volMiss, vol: null,
  };
  try { if (p.api && typeof p.api.getVolume === 'function') out.vol = p.api.getVolume(); } catch (e) { }
  return out;
}

/* every message a raw (API-less) player sends lands here */
window.addEventListener('message', ev => {
  if (typeof ev.data !== 'string' || ev.data.charAt(0) !== '{') return;
  let d;
  try { d = JSON.parse(ev.data); } catch (e) { return; }
  if (!d || !d.event) return;
  let p = null;
  YTP.all.forEach(x => { if (x.frame && x.frame.contentWindow === ev.source) p = x; });
  if (!p || p.dead) return;

  if (d.event === 'onReady' || d.event === 'initialDelivery') {
    p.ready = true;
    if (p.want > 0) ytCmd(p, 'unMute');
    ytCmd(p, 'setVolume', [p.want]);
    ytCmd(p, 'playVideo');
    if (p.pendingSeek != null) ytApplySeek(p);
  }
  const info = d.info;
  if (info && typeof info === 'object') {
    if (typeof info.currentTime === 'number') p.cur = info.currentTime;
    if (typeof info.duration === 'number' && info.duration > 0) p.dur = info.duration;
    if (typeof info.muted === 'boolean') p.muted = info.muted;
    if (typeof info.playerState === 'number') ytOnState(p, info.playerState);
  }
  if (d.event === 'onStateChange') ytOnState(p, Number(d.info));
  if (d.event === 'onError') {
    p.err = Number(d.info) || 0;
    p.reported = true;
    if (p.onFail) {
      p.onFail(p.err === 101 || p.err === 150 ? 'no-embed' : 'refused', ytErrText(p.err), p.err);
    }
  }
});

/* ══════════════════════════════════════════════════════════════════════════
   5 · THE MIRROR PATH
   ══════════════════════════════════════════════════════════════════════════
   Only for a video whose owner has switched embedding off — those play NOWHERE
   outside youtube.com, so a Piped or Invidious instance that proxies the audio
   as an ordinary HTTP stream is the only way through. Third-party, unreliable
   and not our bandwidth to spend, which is exactly why it is the fallback and
   not the path. If the list is empty or all of it is down, the track says so
   and the queue moves on — the honest outcome. */

function muPipedAudio(base, vid) {
  return fetch(base.replace(/\/+$/, '') + '/streams/' + vid, { cache: 'no-store' })
    .then(r => r.ok ? r.json() : Promise.reject(new Error('http ' + r.status)))
    .then(j => {
      const list = (j && j.audioStreams) || [];
      if (!list.length) throw new Error('no audio streams');
      /* the best m4a we can get; audio-only, because a video stream through a
         third party is bandwidth nobody asked for */
      let best = null;
      list.forEach(s => {
        if (!s.url) return;
        const br = Number(s.bitrate) || 0;
        if (!best || br > best.br) best = { url: s.url, br: br };
      });
      if (!best) throw new Error('no usable stream');
      return best.url;
    });
}

function muMirrorPlan(vid) {
  const plan = [];
  (MU.cfg.piped || []).forEach(base => {
    plan.push({
      label: 'piped/' + base.replace(/^https?:\/\//, ''),
      get: () => muPipedAudio(base, vid),
    });
  });
  (MU.cfg.invidious || []).forEach(base => {
    /* `local=true` matters: without it the instance redirects to googlevideo,
       which is locked to the instance's own address and plays nowhere else */
    const u = base.replace(/\/+$/, '') + '/latest_version?id=' + vid + '&itag=140&local=true';
    plan.push({
      label: 'invidious/' + base.replace(/^https?:\/\//, ''),
      get: () => Promise.resolve(u),
    });
  });
  return plan;
}

/* ══════════════════════════════════════════════════════════════════════════
   6 · THE MEDIA ENGINE
   ══════════════════════════════════════════════════════════════════════════
   One stream per vehicle. Distance, open doors and open windows decide how
   loud it is; the source decides how it is played. Nothing about audibility is
   allowed to depend on WebAudio — the graph is a garnish that adds muffling
   when the browser permits it, and its absence must never be the difference
   between sound and silence. */

const MEDIA = { streams: new Map(), mine: null, duck: 1 };

/* the one place a stream's level is decided, so the slider, a duck, a distance
   tick and a brand-new stream all end up applying the same number */
function applyStreamVol(st) {
  if (!st) return;
  const duck = (st.mine || st.inside) ? MEDIA.duck : 1;
  const v = clamp((st.vol / 100) * (st.gain != null ? st.gain : 1) * duck, 0, 1);
  if (st.yt) { ytSetVolume(st.yt, st.far ? 0 : Math.round(v * 100)); return; }
  if (!st.el) return;
  if (st.node) { st.el.volume = 1; st.node.gain.value = v; }
  else st.el.volume = v;
  st.el.muted = !!st.far;
}
function applyAllVol() { MEDIA.streams.forEach(applyStreamVol); }

/* ═══ THE CABIN ═══════════════════════════════════════════════════════════
   ⚠ THIS IS "THE MUFFLED SOUND TURNS OFF AFTER A WHILE".

   How far away a car is (`st.near`) and how much of its cabin is open to the
   street (`st.open`) used to live nowhere: the 3D tick read them off the
   message, turned them into a volume and a lowpass frequency, and threw them
   away. Anything that then REBUILT the player, and three things do (the track
   changing, a mirror step, an embed giving up), came back with a brand-new
   filter wide open at 20 kHz, and the muffle was simply gone. It came back on
   the next tick, IF one arrived: a car sitting out of the streaming radius is
   still audible for five seconds and is no longer in the tick's list, so
   nothing ever closed the filter again. Now the numbers are kept on the stream
   and re-applied wherever the sound is re-plumbed.

   And the lowpass only exists at all for the files that SHIP with the resource.
   WebAudio may not touch a cross-origin stream (a mirror, a direct URL) and
   cannot reach inside a YouTube iframe, so for those the cabin can only be
   volume. Rather than let it sound identical to an open car, a sealed one is
   taken down further: the muffle is missing, so the attenuation stands in for
   it instead of nothing standing in for it. */
function muApply3D(st) {
  if (!st) return;
  /* ⚠ A STREAM THAT HAS NEVER BEEN TICKED STAYS SILENT. Only the car I am
     sitting in starts audible; every other one waits to be told where it is.
     That is what keeps a resync from being a burst of other people's music. */
  if (!st.inside && !st.ticked) {
    st.gain = 0; st.far = true;
    applyStreamVol(st);
    return;
  }
  if (st.inside) {
    st.gain = 1;
    st.far = false;
    if (st.filter) { try { st.filter.frequency.value = 20000; } catch (e) { } }
  } else {
    const near = clamp(st.near != null ? st.near : 1, 0, 1);
    const open = clamp(st.open != null ? st.open : 0, 0, 1);
    /* a sealed cabin leaks about a fifth of the sound, and less than that when
       there is no lowpass to muffle what leaks */
    const seal = st.filter ? 0.2 : 0.08;
    st.gain = near * (seal + (1 - seal) * open);
    st.far = st.gain < 0.012;
    if (st.filter) {
      /* the lowpass is the difference between "quieter" and "outside" */
      const f = 620 + open * 7200 + near * 3200;
      try { st.filter.frequency.value = clamp(f, 400, 20000); } catch (e) { }
    }
  }
  applyStreamVol(st);
}

/* my own car answers the slider instantly rather than on the next 250ms tick */
function applyMyVolume() {
  const st = muMyStream();
  if (st) { st.vol = S.vol; applyStreamVol(st); }
}
function muMyStream() {
  return MEDIA.mine != null ? (MEDIA.streams.get(MEDIA.mine) || null) : null;
}

/* the media engine reawakens on any real click: the one thing that can lift a
   gate an iframe never inherited from us */
function mediaUnlock() {
  YTP.all.forEach(p => {
    if (p.dead || p.paused) return;
    p.kicks = 0;
    /* a click lifts the gate; it does not make a car across the street audible */
    if (p.want > 0) ytCmd(p, 'unMute'); else ytCmd(p, 'mute');
    ytCmd(p, 'playVideo');
  });
}

/* Only the CONTROLLER — the client that actually pressed play — reacts to the
   end of a track or to a failure. Everyone else is a listener and must not
   advance anybody's running order. A run of tracks that all refuse to play must
   not become an infinite skip, so failures are counted and the run gives up. */
let muFailRun = 0;

/* ═══ NO ORPHANS ═══════════════════════════════════════════════════════════
   ⚠ THIS IS "TWO SONGS AT ONCE, AND ONLY ONE OF THEM STOPS".

   Every path that changes where a stream's sound comes from — a mirror step,
   an embed giving up, a forced switch, a new broadcast — used to ASSIGN the
   new element over `st.el`. The old <audio> was still playing and nothing
   referenced it any more, so no button in the unit could reach it: the
   player card stopped the one it knew about and the other one played on.

   Two rules fix it for good, and they are enforced here rather than at the
   call sites, because a call site is exactly the thing that forgets:
     · muDropEl is the ONLY way an element leaves a stream, and it stops it,
       clears its source and takes it out of the audio gate's replay set;
     · every element the engine makes is registered, and muSweepOrphans stops
       any that no live stream owns. If a new path ever forgets again, the
       sweep still catches it. */
const MU_ELS = new Set();

function muDropEl(st) {
  if (!st || !st.el) return;
  const a = st.el;
  st.el = null;
  st.node = null;
  st.filter = null;
  try { a.pause(); } catch (e) { }
  try { AU.pending.delete(a); } catch (e) { }
  try { a.removeAttribute('src'); a.load(); } catch (e) { }
  MU_ELS.delete(a);
}

function muSweepOrphans() {
  if (!MU_ELS.size) return;
  const live = new Set();
  MEDIA.streams.forEach(s => { if (s && s.el) live.add(s.el); });
  Array.from(MU_ELS).forEach(a => {
    if (live.has(a)) return;
    try { a.pause(); } catch (e) { }
    try { AU.pending.delete(a); } catch (e) { }
    try { a.removeAttribute('src'); a.load(); } catch (e) { }
    MU_ELS.delete(a);
    muLog('stopped an orphaned audio element');
  });
}

/* ── the <audio> path: shipped files, direct URLs, mirrored YouTube ─────── */
function muOpenElement(st, url) {
  /* whatever this stream was playing stops before the replacement exists */
  muDropEl(st);
  const a = new Audio();
  MU_ELS.add(a);
  /* NO crossOrigin. The shipped files are same-origin so it buys nothing, and
     on a remote stream whose host sends no CORS header it turns a track that
     would have played into a hard load error. */
  a.preload = 'auto';
  a.loop = false;
  a.src = url;
  st.el = a;
  st.node = null;
  st.filter = null;
  /* muApply3D, not applyStreamVol: a replacement element has to come back as
     muffled and as loud as the one it replaced, and with no filter yet it is
     the flat, quieter cabin until the graph below says otherwise */
  muApply3D(st);

  /* WebAudio needs CORS, so the muffling graph is local files only — and only
     once the gate is actually open. It is attached LAST, because
     createMediaElementSource hijacks the element's output: if anything after it
     threw, the track would be muted for good with no way back. */
  if (!/^https?:/i.test(url)) {
    const ctx = audioCtx();
    if (ctx && audioGraphReady()) {
      try {
        const filter = ctx.createBiquadFilter();
        filter.type = 'lowpass';
        filter.frequency.value = 20000;
        const gain = ctx.createGain();
        gain.gain.value = 0;
        const node = ctx.createMediaElementSource(a);
        node.connect(filter); filter.connect(gain); gain.connect(ctx.destination);
        st.filter = filter;
        st.node = gain;
        /* the filter exists now, so the cabin is re-derived WITH the lowpass in
           it instead of standing at the flat number chosen a moment ago */
        muApply3D(st);
      } catch (e) { st.node = null; st.filter = null; muApply3D(st); }
    }
  }

  /* `st.el === a` on every handler, not just `st.dead`. Walking the mirror list
     tears the previous element down, and clearing a src fires `error` — on the
     SAME stream object. Without this check that stale error would knock the
     replacement element straight off the mirror it had just found. */
  const live = () => !st.dead && st.el === a && MEDIA.streams.get(st.id) === st;

  a.addEventListener('loadedmetadata', () => {
    if (!live()) return;
    if (isFinite(a.duration) && a.duration > 0) {
      if (st.mine) muSetDur(st.songId, a.duration);
      const at = muStreamPos(st);
      /* past the end means the track is OVER, not "start it again" — wrapping
         it round replayed a finished song out of a parked car */
      if (at >= a.duration - 0.5) { muStreamOver(st); return; }
      if (at > 1.5) { try { a.currentTime = at; } catch (e) { } }
    }
  });
  a.addEventListener('ended', () => {
    if (!live()) return;
    if (muDrivesList(st)) muTrackEnded();
  });
  a.addEventListener('error', () => {
    AU.pending.delete(a);
    if (!live()) return;
    const code = (a.error && a.error.code) || 0;
    muLog('stream failed (media error ' + code + ') · ' + url);
    /* A mirrored URL that dies mid-flight goes back to the plan — and goes back
       even when the plan is EMPTY, because muTryMirror is the thing that knows
       how to say "every mirror failed". Reporting a dead mirror as "the file is
       missing" would send the driver looking in the wrong place. */
    if (st.plan) { muTryMirror(st); return; }
    muStreamFailed(st, code === 4
      ? L('That track could not be played. The file is missing, or it is in a format the browser refuses.')
      : L('that track could not be played'));
  });

  if (st.paused) { try { a.pause(); } catch (e) { } } else playEl(a);
  muSweepOrphans();
}

/* walk the mirror plan until one of them makes a sound */
function muTryMirror(st) {
  if (st.dead) return;
  muDropEl(st);
  /* the embed can never be left running underneath a mirror */
  if (st.yt) { ytClose(st.yt); st.yt = null; }
  /* ⚠ AND EVERY WALK ALREADY IN FLIGHT IS VOID. Two failures arriving close
     together started two resolutions carrying the SAME guard; both came back,
     both opened an element, and the first was orphaned still playing. */
  st.token++;
  const step = (st.plan || []).shift();
  if (!step) {
    muStreamFailed(st, L('No way to play that video from here. The embed was refused and every mirror failed.'));
    return;
  }
  muLog('trying ' + step.label + ' · ' + st.ytId);
  const guard = st.token;
  step.get().then(url => {
    if (st.dead || st.token !== guard) return;
    muOpenElement(st, url);
  }).catch(err => {
    if (st.dead || st.token !== guard) return;
    muLog(step.label + ' failed (' + err + ')');
    muTryMirror(st);
  });
}

/* Move a track that is ALREADY PLAYING off the YouTube player and onto a plain
   audio element, without losing its place.

   Why this has to be a human decision: no browser API can tell this page
   whether a cross-origin iframe's samples reached a speaker. The page can prove
   the player is rolling, prove it asked for volume 68 and prove the player
   agreed — and still be inaudible, because what happens to the samples after
   that is not observable from here. The only sensor for "it plays and I hear
   nothing" is the person in the chair, so there is a switch for them. */
function muForceMirror(st, why) {
  if (!st || st.dead || !st.ytId) return false;
  if (st.yt) { ytClose(st.yt); st.yt = null; }
  st.token++;                              // any mirror promise in flight is void
  st.plan = muMirrorPlan(st.ytId);
  muLog('switching to the mirror path (' + why + ') · ' + st.ytId);
  MU.status = L('Trying direct audio instead of the YouTube player…');
  muTryMirror(st);
  return true;
}

function muSetAudioMode(mode) {
  MU.audioMode = (mode === 'embed' || mode === 'mirror') ? mode : 'auto';
  const st = muMyStream();
  if (MU.audioMode === 'mirror' && st && st.ytId) {
    if (!muForceMirror(st, 'set by hand')) say(L('Nothing is playing to switch'), 'warning');
    else say(L('Direct audio. If a mirror answers you will hear it in a moment.'), 'inform');
  } else if (MU.audioMode === 'embed' && st && st.ytId) {
    muPlayId(MU.now);
    say(L('Back to the YouTube player'), 'inform');
  } else {
    say(L('Audio mode: {mode}', { mode: MU.audioMode }));
  }
  muPaint();
}

/* ── failure handling ──────────────────────────────────────────────────── */
function muEmbedFailed(st, reason, text, code) {
  if (st.dead) return;
  muLog('embed failed (' + reason + ') · ' + (st.ytId || '') + ' · ' + text);
  const canMirror = MU.audioMode !== 'embed' && MU.cfg.mode !== 'embed' &&
                    (st.plan == null) && muMirrorPlan(st.ytId).length > 0;
  if (st.yt) { ytClose(st.yt); st.yt = null; }
  if (canMirror) {
    st.token++;
    st.plan = muMirrorPlan(st.ytId);
    MU.status = L('That video will not embed. Trying a direct audio mirror…');
    muPaint();
    muTryMirror(st);
    return;
  }
  muStreamFailed(st, text);
}

function muStreamFailed(st, text) {
  if (st.dead) return;
  const wasCtrl = st.ctrl;
  muKill(st.id, true);
  if (!wasCtrl) return;                    // a listener never advances anybody
  MU.status = L(text);
  say(L(text), 'error');
  muFailRun++;
  if (muFailRun >= 3) {
    muFailRun = 0;
    MU.status = L('{text}. Three in a row, so the run has been stopped.', { text: L(text) });
    S.playing = false;
    muPaint();
    renderNowPlaying();
    return;
  }
  muPaint();
  setTimeout(() => muAdvance(1, true), 550);
}

/* ── where a stream should be right now ────────────────────────────────── */
function muStreamPos(st) {
  if (!st) return 0;
  if (!st.playing) return st.at || 0;
  return (st.at || 0) + (muNow() - (st.since || muNow()));
}

/* ── a broadcast arriving ──────────────────────────────────────────────── */
/* Only one stream advances the playlist: the one on my card that I started.
   A stereo I started in a car I have since left for another one is not it —
   its song ending must not skip whatever the card is showing now. */
function muDrivesList(st) {
  return !!(st && !st.dead && st.ctrl && MEDIA.mine === st.id);
}

/* A stream that arrived already past the end of its track. The controller
   moves the list on (to the car); everybody else simply hears nothing. */
function muStreamOver(st) {
  if (!st || st.dead) return;
  if (muDrivesList(st)) { muTrackEnded(); return; }
  muKill(st.id, !st.mine);
}

/* The card, the transport and the running order follow this stream. */
function muTakeScreen(st) {
  /* ⚠ ONE STEREO IS MINE AT A TIME. A vehicle that respawns comes back with
     a new network id, so its broadcast arrives as a NEW stream while the
     old one is still playing — two songs, and the card, which follows the
     new id, could only ever stop that one. Collect first: muKill deletes
     from the Map this is walking. */
  const stale = [];
  MEDIA.streams.forEach((other, oid) => { if (other !== st && other.mine) stale.push(oid); });
  stale.forEach(oid => muKill(oid, true));
  /* This is the stereo of the car I am sitting in, so the screen follows it
     WHETHER OR NOT I started it. A passenger whose bar still showed their own
     last track while the driver's song came out of the speakers had no way to
     tell what was playing — and the pause button appeared to do nothing to
     the thing they could hear. */
  MEDIA.mine = st.id;
  /* whether the list is running on a car or on the tablet's own stand-in —
     muPlayId needs to know which one a track that ended by itself came from */
  MU.onCar = st.id !== MU_LOCAL;
  muClearStandIn();
  st.vol = S.vol;
  MU.now = st.src;
  S.playing = st.playing;
  S.elapsed = muStreamPos(st);
  S.source = 'library';
  if (st.ctrl) {
    muRecent(st.src);
  } else {
    /* Somebody else's running order is not mine to walk. Pressing next takes
       the stereo over rather than jumping around a list I cannot see. */
    MU.order = [st.src];
    MU.idx = 0;
    MU.ctx = { k: 'car', label: L('This car'), id: null };
  }
}

/* ⚠ A RESYNC IS NOT A NEW TRACK. Every car door asks the server for the whole
   list again, and each entry used to go through muKill + a fresh player: the
   song you were already hearing restarted, and a stream that had been nicely
   muffled came back unmuffled until the next tick. Same car, same track: keep
   the player, update who it belongs to. */
function muAdopt(st, m) {
  st.ctrl = !!m.ctrl;
  if (m.inside != null) {
    /* getting IN is known here a quarter of a second before the tick would say
       so, and it is the one transition worth acting on immediately: sitting down
       in a car should not be a beat of muffled music */
    st.inside = !!m.inside;
    if (st.inside) { st.near = 1; st.open = 1; st.ticked = true; }
  }
  if (!st.ctrl) {
    const playing = m.playing !== false;
    if (playing !== st.playing) mseek(st.id, m.at || 0, playing);
    else { st.at = m.at || 0; st.since = muNow(); }   // the reference muDriftCheck measures against
  }
  if (m.mine && !st.mine) {
    st.mine = true;
    muTakeScreen(st);
    renderNowPlaying(); muPaint();
  } else if (!m.mine && st.mine) {
    st.mine = false;
    if (MEDIA.mine === st.id) { MEDIA.mine = null; S.playing = false; renderNowPlaying(); muPaint(); }
  }
  muApply3D(st);
}

function mplay(m) {
  const src = String(m.src || '');
  const prev = MEDIA.streams.get(m.id);
  if (m.sync && prev && !prev.dead && prev.src === src) { muAdopt(prev, m); return; }

  muKill(m.id, true);

  const ytId = src.indexOf('yt:') === 0 ? src.slice(3) : null;

  /* the broadcast carries enough to draw a screen even for a client that has
     never seen this track — which is the whole point of sending it */
  const song = muPut({
    id: src, t: m.title || 'Unknown', a: m.artist || '', img: m.img || null, len: m.len || 0,
  });

  /* ⚠ ONLY THE CAR I AM SITTING IN STARTS AUDIBLE. Everything else starts
     silent and the first 3D tick (a quarter of a second later) says how loud
     it really is. Starting other cars at 85% is what made a burst of somebody
     else's music play every time you got in or out of a vehicle. The local
     stand-in has no `inside` and is the tablet itself, so it counts as in. */
  const inside = m.inside != null ? !!m.inside : !!m.mine;
  const st = {
    id: m.id, src: src, songId: src, ytId: ytId,
    title: m.title || '', artist: m.artist || '', img: m.img || null,
    vol: m.vol != null ? m.vol : 60,
    at: m.at || 0, since: muNow(),
    playing: m.playing !== false,
    paused: m.playing === false,
    mine: !!m.mine, ctrl: !!m.ctrl,
    gain: inside ? 1 : 0, far: !inside, inside: inside,
    /* where the car is, as far as this page knows. A stream that has not been
       ticked yet is assumed to be a sealed cabin, so the first quarter of a
       second errs on the side of muffled rather than wide open. */
    near: 1, open: inside ? 1 : 0, ticked: inside,
    yt: null, el: null, node: null, filter: null,
    plan: null, token: 0, dead: false,
  };
  MEDIA.streams.set(m.id, st);
  if (st.mine) muTakeScreen(st);

  const wantMirror = MU.audioMode === 'mirror' || MU.cfg.mode === 'mirror';

  if (ytId && !wantMirror) {
    muOpenEmbed(st, ytId);
  } else if (ytId) {
    st.plan = muMirrorPlan(ytId);
    muTryMirror(st);
  } else if (/^https?:/i.test(src)) {
    muOpenElement(st, src);
  } else {
    muOpenElement(st, src);               // a file that ships with the resource
  }

  muApply3D(st);
  if (st.mine) { renderNowPlaying(); muPaint(); }
}

function muOpenEmbed(st, vid) {
  const guard = st.token;
  st.yt = ytOpen(vid, {
    vol: Math.round(clamp((st.vol / 100) * (st.gain != null ? st.gain : 1), 0, 1) * 100),
    seek: muStreamPos(st),
    onEnd: () => { if (st.token === guard && muDrivesList(st)) muTrackEnded(); },
    onFail: (reason, text, code) => {
      if (st.dead || st.token !== guard) return;
      muEmbedFailed(st, reason, text, code);
    },
  });
  if (st.paused) ytPause(st.yt, true);
}

function muKill(id, silent) {
  const st = MEDIA.streams.get(id);
  if (!st) return;
  st.dead = true;
  st.token++;
  if (st.yt) { ytClose(st.yt); st.yt = null; }
  muDropEl(st);
  MEDIA.streams.delete(id);
  muSweepOrphans();
  if (MEDIA.mine === id) {
    MEDIA.mine = null;
    if (!silent) { S.playing = false; renderNowPlaying(); muPaint(); }
  }
}

function mstop(id) { muKill(id, false); }

/* ═══ EVERYTHING OFF, NOW ══════════════════════════════════════════
   The hard stop, for when the car the stereo lives in has just been
   destroyed. Not a pause and not muStopMine(): every stream this page
   is rendering goes, including the ones belonging to OTHER cars, and
   the player card is emptied rather than left showing a track that is
   no longer playing anywhere.

   Iterating a copy of the key list matters — muKill() deletes from
   MEDIA.streams as it goes, and mutating a Map you are walking is how
   you leave one stream alive out of three. */
function muKillAll() {
  Array.from(MEDIA.streams.keys()).forEach(id => muKill(id, true));
  MEDIA.streams.clear();
  MEDIA.mine = null;
  MEDIA.duck = 1;
  S.playing = false;
  try { applyAllVol(); } catch (e) { /* volumes are moot with nothing playing */ }
  try { renderNowPlaying(); muPaint(); } catch (e) { /* the screen may not be built yet */ }
}

function mvol(id, vol) {
  const st = MEDIA.streams.get(id);
  if (!st) return;
  st.vol = vol;
  if (st.mine) { S.vol = vol; $('muVol').value = vol; $('muVolVal').textContent = vol; }
  applyStreamVol(st);
}

function mseek(id, at, playing) {
  const st = MEDIA.streams.get(id);
  if (!st) return;
  st.at = at;
  st.since = muNow();
  st.playing = playing;
  st.paused = !playing;
  if (st.yt) { ytSeek(st.yt, at); ytPause(st.yt, !playing); }
  else if (st.el) {
    try { if (isFinite(st.el.duration) && st.el.duration > 0) st.el.currentTime = at % st.el.duration; } catch (e) { }
    if (playing) playEl(st.el); else { try { st.el.pause(); } catch (e) { } }
  }
  if (st.mine) {
    S.playing = playing;
    S.elapsed = at;
    /* deliberately NOT muPaint(): pausing and scrubbing happen constantly, and
       rebuilding the whole body for either of them throws the driver's place in
       a long playlist away. The bar, the progress and the home card is all that
       actually changed. */
    renderNowPlaying();
    muPaintProgress();
  }
}

/* ── the 3D model ──────────────────────────────────────────────────────── */
/* Inside the car it is simply the stereo. Outside, distance rolls it off and
   the doors and windows decide how much of it escapes the cabin at all — a car
   with everything shut is a muffled thump, one with the windows down is the
   whole song. */
function mtick(list) {
  list.forEach(t => {
    const st = MEDIA.streams.get(t.id);
    if (!st) return;
    st.inside = !!t.i;
    if (st.inside) {
      st.near = 1;
      st.open = 1;
    } else {
      const d = t.d || 0;
      st.open = clamp(t.o || 0, 0, 1);
      /* full volume up to 3m, silent past 48m, smooth in between */
      st.near = d <= 3 ? 1 : (d >= 48 ? 0 : Math.pow(1 - (d - 3) / 45, 1.7));
    }
    /* the tick MEASURES; muApply3D decides. Everything that re-plumbs a
       stream's sound calls the same function with the same numbers, so a
       rebuilt player comes back exactly as muffled as the one it replaced. */
    st.ticked = true;
    muApply3D(st);
    muDriftCheck(st);
  });
}

/* A passenger's player and the driver's drift apart — different buffering,
   different start moments. Small drift is inaudible and re-seeking it would be
   worse than the problem; past a few seconds it is two people hearing two
   different parts of the same song in the same car. */
function muDriftCheck(st) {
  if (!st || st.ctrl || !st.playing || st.dead) return;
  const should = muStreamPos(st);
  let is = null;
  if (st.yt && st.yt.ready) is = st.yt.cur;
  else if (st.el && isFinite(st.el.currentTime)) is = st.el.currentTime;
  if (is == null) return;
  /* the driver's track has run out: there is nothing left to line up with,
     and seeking again would only replay the last second over and over */
  const dur = st.yt ? (st.yt.dur || 0) : (st.el && isFinite(st.el.duration) ? st.el.duration : 0);
  if ((st.yt && st.yt.ended) || (dur > 0 && should >= dur - 1)) return;
  if (Math.abs(is - should) < MU_DRIFT) return;
  if (st.yt) ytSeek(st.yt, should);
  else if (st.el) { try { st.el.currentTime = should; } catch (e) { } }
}

/* ── the stand-in ──────────────────────────────────────────────────────── */
/* Pressing play sends the track to the server, which broadcasts it back — that
   round trip is what keeps a car full of people on the same second. If it never
   comes back (no car, an unnetworked car, a server hiccup) the driver would
   otherwise get silence and a dead screen. So a local-only stream stands in. */
let muStandIn = null;

function muClearStandIn() {
  if (muStandIn) { clearTimeout(muStandIn); muStandIn = null; }
}

function muArmStandIn(song, why) {
  muClearStandIn();
  muStandIn = setTimeout(() => {
    muStandIn = null;
    if (MEDIA.mine != null) return;             // the broadcast arrived after all
    muLog('standing in locally · ' + why);
    mplay({
      id: MU_LOCAL, src: song.id, title: song.t, artist: song.a, img: song.img,
      len: song.len, vol: S.vol, at: 0, playing: true, mine: true, ctrl: true,
    });
    /* "no car" and "not networked" are both a DEFINITE no from the client —
       there is nothing to wait for, so stand in almost immediately. Anything
       else means the message did go out, and the broadcast deserves a couple of
       seconds to come back before a local player takes over from it. */
  }, (why === 'no car' || why === 'not networked') ? 60 : 2600);
}

/* ══════════════════════════════════════════════════════════════════════════
   7 · THE TRANSPORT
   ══════════════════════════════════════════════════════════════════════════ */

function muShuffled(list, first) {
  const rest = list.filter(x => x !== first);
  for (let i = rest.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    const t = rest[i]; rest[i] = rest[j]; rest[j] = t;
  }
  return first ? [first].concat(rest) : rest;
}

/* Start a list. Everything that plays more than one track goes through here, so
   there is exactly one place that knows what "the running order" means. */
function muStart(list, ctx, startId, auto) {
  const ids = (list || []).filter(id => MU.songs.has(id));
  if (!ids.length) { say(L('Nothing to play there'), 'warning'); return; }
  const first = startId && ids.indexOf(startId) >= 0 ? startId : ids[0];
  MU.order = S.shuffle ? muShuffled(ids, first) : ids.slice();
  MU.idx = MU.order.indexOf(first);
  MU.ctx = ctx || { k: 'lib', label: L('Your library'), id: null };
  muFailRun = 0;
  muPlayId(first, auto);
}

/* `auto` = the list moved on by itself (a track ended or failed), not a
   button. Such a play goes to the car the last track was playing in, and is
   never stood in for locally: a driver who walked away from their car must not
   find the next song following them down the street at full volume. */
function muPlayId(id, auto) {
  const s = muSong(id);
  if (!s) return;
  /* a list playing on the tablet's own stand-in (on foot, no car) keeps
     playing there — `auto` is only about a car's stereo */
  auto = !!auto && MU.onCar === true;
  unlockAudio();
  MU.now = id;
  if (MU.order.indexOf(id) < 0) { MU.order = [id]; MU.idx = 0; }
  else MU.idx = MU.order.indexOf(id);
  MU.status = '';
  MU.lyrics = null;
  S.source = 'library';
  S.stationIdx = -1;
  S.elapsed = 0;
  S.playing = true;
  muRecent(id);

  /* Tear the old stream down FIRST. Leaving it up while the new one starts is
     two songs playing at once for as long as the round trip takes. */
  if (MEDIA.mine != null) muKill(MEDIA.mine, true);
  muClearStandIn();

  post('mxPlay', {
    src: s.id, title: s.t, artist: s.a, img: s.img, len: s.len, vol: S.vol, auto: !!auto,
  }).then(res => {
    if (auto) {
      /* no car to carry it (it is gone, or out of reach): the run just stops */
      if (res === 'nocar' || res === 'nonet') {
        S.playing = false;
        MU.status = '';
        renderNowPlaying();
      }
    } else if (res === 'nocar') {
      MU.status = L('You are not in a vehicle, so this is only playing on your own tablet.');
      muArmStandIn(s, 'no car');
    } else if (res === 'nonet') {
      MU.status = L('This vehicle is not networked, so nobody else can hear it.');
      muArmStandIn(s, 'not networked');
    } else {
      /* it went out; if it does not come back, stand in rather than sit silent */
      muArmStandIn(s, 'no broadcast');
    }
    muPaint();
  });

  renderNowPlaying();
  muPaint();
}

/* Stop the sound but KEEP the card: `MU.now` is left alone on purpose, so the
   player bar still shows what was last on and pressing play resumes it rather
   than dumping the driver back at an empty screen. */
function muStopMine() {
  muClearStandIn();
  if (MEDIA.mine != null) muKill(MEDIA.mine, true);
  post('mxStop');
  S.playing = false;
  renderNowPlaying();
  muPaint();
}

function muPauseResume() {
  const st = muMyStream();
  if (!st) { if (MU.now) muPlayId(MU.now); else muPlayHome(); return; }
  unlockAudio();
  const playing = !st.playing;
  const at = muStreamPos(st);
  mseek(st.id, at, playing);
  /* the server is told, so a passenger's screen and everyone's audio agree */
  post('mxSeek', { pos: at, playing: playing });
}

function muSeekTo(t) {
  const st = muMyStream();
  const s = MU.now ? muSong(MU.now) : null;
  const dur = (st && st.yt && st.yt.dur) || (s && s.len) || 0;
  const at = clamp(t, 0, dur > 0 ? dur : t);
  S.elapsed = at;
  if (st) {
    mseek(st.id, at, st.playing);
    post('mxSeek', { pos: at, playing: st.playing });
  }
  muPaintProgress();
}

/* dir is +1 or -1. `auto` marks the end of a track rather than a button. */
function muAdvance(dir, auto) {
  /* a hand-queued track always wins, and only going forwards */
  if (dir > 0 && MU.queue.length) {
    const id = MU.queue.shift();
    muSaveSoon();
    if (MU.order.indexOf(id) < 0) { MU.order = MU.order.slice(0, MU.idx + 1).concat([id]); }
    MU.idx = MU.order.indexOf(id);
    muPlayId(id, auto);
    return;
  }
  if (!MU.order.length) { muPlayHome(); return; }

  if (auto && S.repeat === 'one') { muPlayId(MU.now, true); return; }

  let i = MU.idx + dir;
  if (i >= MU.order.length) {
    if (S.repeat === 'all') i = 0;
    else if (auto) { muAutoContinue(); return; }
    else i = 0;
  }
  if (i < 0) i = MU.order.length - 1;
  MU.idx = i;
  muPlayId(MU.order[i], auto);
}

/* Pressing previous within the first few seconds means "the one before"; after
   that it means "start this one again", the way every music player behaves. */
function muPrev() {
  if (S.elapsed > 4) { muSeekTo(0); return; }
  muAdvance(-1, false);
}

/* The list ran out and nobody asked for repeat. Rather than stopping dead, do
   what YouTube Music does: keep the car playing with a radio built from the
   last track. */
function muAutoContinue() {
  const last = MU.now;
  const s = last ? muSong(last) : null;
  if (!s || !s.vid) { S.playing = false; renderNowPlaying(); muPaint(); return; }
  MU.status = L('End of the list. Starting a radio from {title}…', { title: s.t });
  muPaint();
  post('mxRadio', { vid: s.vid }).then(list => {
    const ids = (list || []).map(t => { const x = muPut(t); return x && x.id; }).filter(Boolean);
    if (!ids.length) {
      MU.status = '';
      S.playing = false;
      renderNowPlaying();
      muPaint();
      return;
    }
    MU.status = '';
    muStart([last].concat(ids), { k: 'radio', label: L('Radio · {title}', { title: s.t }), id: s.vid }, ids[0], true);
  });
}

function muTrackEnded() {
  const s = MU.now ? muSong(MU.now) : null;
  if (s && S.elapsed > 2) muSetDur(MU.now, S.elapsed);
  muAdvance(1, true);
}

function muHomeList() {
  if (MU.lib.length) return MU.lib.slice();
  if (MU.likes.length) return MU.likes.slice();
  return MU.recents.slice();
}
function muPlayHome() {
  const list = muHomeList();
  if (!list.length) { say(L('Search for something first'), 'inform'); muGo('search'); return; }
  muStart(list, { k: 'lib', label: L('Your library'), id: null });
}

function muSetShuffle(on) {
  S.shuffle = !!on;
  if (S.shuffle && MU.order.length > 1) {
    MU.order = muShuffled(MU.order, MU.now);
    MU.idx = 0;
  }
  say(S.shuffle ? L('Shuffle on') : L('Shuffle off'));
  muPaintBar();
  muPaint();
}

function muCycleRepeat() {
  S.repeat = S.repeat === 'off' ? 'all' : (S.repeat === 'all' ? 'one' : 'off');
  say(S.repeat === 'off' ? L('Repeat off') : (S.repeat === 'all' ? L('Repeat all') : L('Repeat one')));
  muPaintBar();
}

/* the play/pause button anywhere in the unit */
function togglePlay() {
  unlockAudio();
  if (S.source === 'radio') {
    S.playing = !S.playing;
    if (!S.playing) { post('mxGameRadioOff'); S.source = 'library'; S.stationIdx = -1; }
    renderNowPlaying();
    muPaint();
    return;
  }
  if (muMyStream()) { muPauseResume(); return; }
  if (MU.now) muPlayId(MU.now); else muPlayHome();
}

/* Start a YouTube radio from any track — the app's "I like this, give me more". */
function muStartRadio(id) {
  const s = muSong(id);
  if (!s || !s.vid) { say(L('A radio can only start from a YouTube track'), 'warning'); return; }
  say(L('Building a radio…'), 'inform');
  post('mxRadio', { vid: s.vid }).then(list => {
    const ids = (list || []).map(t => { const x = muPut(t); return x && x.id; }).filter(Boolean);
    if (!ids.length) { say(L('YouTube had nothing to follow that with'), 'warning'); return; }
    muStart([id].concat(ids), { k: 'radio', label: L('Radio · {title}', { title: s.t }), id: s.vid }, id);
  });
}

/* ══════════════════════════════════════════════════════════════════════════
   8 · WHAT THE REST OF THE UNIT READS
   ══════════════════════════════════════════════════════════════════════════ */

function currentTrack() {
  const s = MU.now ? muSong(MU.now) : null;
  return s
    ? { t: s.t, a: s.a || '—', s: s.len || 0, art: muSongArt(s), src: s.id, yt: s.vid }
    : { t: '—', a: '—', s: 0, art: MU_NOART };
}

function renderNowPlaying() {
  if (!$('npTitle')) return;
  if (S.source === 'radio' && S.stationIdx >= 0) {
    const st = S.radios[S.stationIdx];
    $('npTitle').textContent = st ? st.n : L('Radio');
    $('npArtist').textContent = L('Game Radio');
    $('npArt').style.background = 'linear-gradient(135deg,#00c0e8,#6d7cff)';
    $('npFill').style.width = '100%';
    $('npElapsed').textContent = L('LIVE');
    $('npLen').textContent = '';
  } else {
    const tr = currentTrack();
    $('npTitle').textContent = tr.t;
    $('npArtist').textContent = tr.a;
    $('npArt').style.background = tr.art;
    $('npFill').style.width = (tr.s ? clamp(S.elapsed / tr.s * 100, 0, 100) : 0) + '%';
    $('npElapsed').textContent = fmtTime(S.elapsed);
    $('npLen').textContent = fmtTime(tr.s);
  }
  $('npPlayIcon').setAttribute('href', S.playing ? '#i-pause' : '#i-play');
  muPaintBar();
  renderDock();
  renderHomeWidgets();
  /* the corner island captions whatever the stereo is doing — it has to hear
     about a track change here, not a second later off the HUD's interval */
  if (typeof veraPaintNp === 'function') veraPaintNp();
}

function renderNowPlayingLite() {
  if (!$('npFill')) return;
  const tr = currentTrack();
  $('npFill').style.width = (tr.s ? clamp(S.elapsed / tr.s * 100, 0, 100) : 0) + '%';
  $('npElapsed').textContent = fmtTime(S.elapsed);
}

/* one second, the whole time: where the track really is */
setInterval(() => {
  if (!S.playing || S.source !== 'library') return;
  const st = muMyStream();
  if (!st || st.paused) return;
  if (st.el) {
    S.elapsed = st.el.currentTime || 0;
    if (isFinite(st.el.duration)) muSetDur(MU.now, st.el.duration);
  } else if (st.yt) {
    S.elapsed = st.yt.cur || 0;
    if (st.yt.dur) muSetDur(MU.now, st.yt.dur);
  }
  /* Keep the shared clock honest so a late joiner lands in the right place —
     but ONLY when this client is the one driving the stereo.

     ⚠ For a passenger, `st.at`/`st.since` are the DRIVER's position, sent with
     the broadcast, and they are the reference muDriftCheck measures against.
     Writing the local player's own position over them makes the reference
     equal to the measurement, so the drift is always zero and a passenger who
     has fallen ten seconds behind never re-syncs. */
  if (st.ctrl) {
    st.at = S.elapsed;
    st.since = muNow();
  }
  /* a track that has genuinely played for a few seconds clears the
     "everything is failing" counter and any warning still on screen */
  if (S.elapsed > 3) {
    muFailRun = 0;
    if (MU.status) { MU.status = ''; if (S.app === 'music') muRenderBody(); }
  }
  if (S.open) {
    if (S.app === 'music') muPaintProgress();
    renderNowPlayingLite();
  }
}, 1000);

/* ══════════════════════════════════════════════════════════════════════════
   9 · THE CATALOGUE — search, browse, suggest, lyrics
   ══════════════════════════════════════════════════════════════════════════ */

/* Everything the server hands back is a track (it has `vid`) or a card (it has
   `kind`) — `muPut` adopts the first, `muOpenPage` opens the second, and
   nothing past this point knows the difference between a YouTube Music row and
   a plain youtube.com video.

   Group a shelf by what is actually IN it rather than by its title — the title
   is localised and would break the moment somebody sets Config.Music.Language */
function muShelfGroup(shelf) {
  const items = shelf.items || [];
  if (!items.length) return 'other';
  let track = 0, album = 0, playlist = 0, artist = 0;
  items.forEach(it => {
    if (it.vid) track++;
    else if (it.kind === 'album') album++;
    else if (it.kind === 'artist') artist++;
    else playlist++;
  });
  const max = Math.max(track, album, playlist, artist);
  if (max === track) return 'songs';
  if (max === album) return 'albums';
  if (max === artist) return 'artists';
  return 'playlists';
}

let muSearchSeq = 0;

function muSearch(q) {
  q = String(q == null ? $('vmQ').value : q).trim();
  MU.q = q;
  MU.view = 'search';
  MU.suggPick = -1;
  muHideSugg();
  if (!q) { MU.results = null; MU.searching = false; muRender(); return; }

  const seq = ++muSearchSeq;
  MU.searching = true;
  MU.results = null;
  muRender();

  post('mxSearch', { q: q }).then(res => {
    if (seq !== muSearchSeq) return;                 // a newer search overtook it
    MU.searching = false;
    const shelves = (res && res.shelves) || [];
    shelves.forEach(sh => (sh.items || []).forEach(it => { if (it.vid) muPut(it); }));
    if (res && res.top && res.top.vid) muPut(res.top);
    MU.results = {
      q: q,
      top: (res && res.top) || null,
      shelves: shelves.map(sh => ({ title: sh.title, items: sh.items || [], group: muShelfGroup(sh) })),
    };
    MU.filter = 'all';
    muRender();
  });
}

let muSuggTimer = null;

function muSuggest(q) {
  if (muSuggTimer) clearTimeout(muSuggTimer);
  q = String(q || '').trim();
  if (q.length < 2) { muHideSugg(); return; }
  muSuggTimer = setTimeout(() => {
    post('mxSuggest', { q: q }).then(list => {
      /* the field moved on while we were asking — a stale list under a
         half-typed word is worse than none */
      if ($('vmQ').value.trim() !== q) return;
      MU.sugg = list || [];
      MU.suggPick = -1;
      muRenderSugg();
    });
  }, 190);
}

function muHideSugg() {
  MU.sugg = [];
  MU.suggPick = -1;
  const box = $('vmSugg');
  if (box) { box.classList.remove('on'); box.innerHTML = ''; }
}

function muRenderSugg() {
  const box = $('vmSugg');
  if (!box) return;
  box.innerHTML = '';
  if (!MU.sugg.length) { box.classList.remove('on'); return; }
  MU.sugg.forEach((s, i) => {
    const b = el('button', 'vm-suggitem' + (i === MU.suggPick ? ' on' : ''),
      '<svg width="14" height="14"><use href="#i-search"/></svg><span>' + esc(s) + '</span>');
    b.onmousedown = e => { e.preventDefault(); $('vmQ').value = s; muSearch(s); };
    box.appendChild(b);
  });
  box.classList.add('on');
}

/* open an album / playlist / artist that lives on YouTube */
function muOpenPage(kind, id, title, img) {
  MU.view = 'page';
  MU.page = { kind: kind, id: id, t: title || L('Loading…'), a: '', img: img || null, tracks: [] };
  MU.pageLoading = true;
  muRender();
  post('mxBrowse', { id: id, kind: kind }).then(res => {
    /* the driver navigated away while it was loading */
    if (MU.view !== 'page' || !MU.page || MU.page.id !== id) return;
    MU.pageLoading = false;
    if (!res || res === false) {
      MU.page.t = title || L('Not available');
      MU.page.err = L('YouTube would not open that one.');
      muRender();
      return;
    }
    const ids = (res.tracks || []).map(t => { const s = muPut(t); return s && s.id; }).filter(Boolean);
    MU.page = {
      kind: kind, id: id,
      t: res.t || title || 'Playlist',
      a: res.a || '',
      img: res.img || img || null,
      tracks: ids,
    };
    muRender();
  });
}

function muLoadHome(force) {
  if (MU.homeState === 'loading') return;
  if (MU.homeState === 'ready' && !force) return;
  MU.homeState = 'loading';
  post('mxHome').then(res => {
    const shelves = (res && res.shelves) || [];
    shelves.forEach(sh => (sh.items || []).forEach(it => { if (it.vid) muPut(it); }));
    MU.home = shelves.map(sh => ({ title: sh.title, items: sh.items || [], group: muShelfGroup(sh) }));
    MU.homeState = shelves.length ? 'ready' : 'failed';
    if (S.app === 'music' && MU.view === 'home') muRenderBody();
  });
}

function muLoadLyrics(vid) {
  if (!vid) return;
  if (MU.lyrics && MU.lyrics.vid === vid) return;
  MU.lyrics = { vid: vid, loading: true };
  muRenderFullPane();
  post('mxLyrics', { vid: vid }).then(res => {
    if (!MU.lyrics || MU.lyrics.vid !== vid) return;
    MU.lyrics = (res && res !== false && res.text)
      ? { vid: vid, text: res.text, source: res.source }
      : { vid: vid, none: true };
    muRenderFullPane();
  });
}

/* ══════════════════════════════════════════════════════════════════════════
   10 · RENDERING
   ══════════════════════════════════════════════════════════════════════════ */

function muPaint() {
  muPaintBar();
  if (S.open && S.app === 'music') muRender();
}
function renderMusic() { if (S.open && S.app === 'music') muRender(); }
SCREEN_RENDER.music = function () { muLoadHome(false); muRender(); };

function muRender() {
  muRenderRail();
  muRenderBody();
  muRenderFull();
  muPaintBar();
  muPaintProgress();
  muPaintBg();
}

function muGo(v) {
  MU.view = v;
  if (v !== 'pl') MU.openPl = null;
  if (v !== 'page') MU.page = null;
  const body = $('vmBody');
  if (body) body.scrollTop = 0;
  muRender();
}

function muOpenPl(id) {
  MU.view = 'pl';
  MU.openPl = id;
  const body = $('vmBody');
  if (body) body.scrollTop = 0;
  muRender();
}

/* ── the blurred backdrop ──────────────────────────────────────────────── */
function muPaintBg() {
  const s = MU.now ? muSong(MU.now) : null;
  const art = s ? muSongArt(s) : '';
  const bg = $('vmBg');
  if (bg) { bg.style.background = art; bg.style.opacity = s ? '.34' : '0'; }
  const fbg = $('vmFullBg');
  if (fbg) fbg.style.background = art;
}

/* ── the rail ──────────────────────────────────────────────────────────── */
/* No "Sound check" entry: the diagnostics are still there, but they belong
   to `/carradiosound` rather than to a permanent tab in a music app. */
const MU_NAV = [
  ['home',   'i-home',   N('Home')],
  ['search', 'i-search', N('Search')],
  ['lib',    'i-lib',    N('Your songs')],
  ['liked',  'i-heart',  N('Liked songs')],
  ['recent', 'i-clock',  N('History')],
  ['radio',  'i-signal', N('Car radio')],
];

function muRenderRail() {
  const nav = $('vmNav');
  if (!nav) return;
  nav.innerHTML = '';
  MU_NAV.forEach(([id, icon, label]) => {
    const b = el('button', 'vm-navbtn' + (MU.view === id ? ' on' : ''),
      '<svg width="17" height="17"><use href="#' + icon + '"/></svg><span>' + esc(L(label)) + '</span>');
    b.onclick = () => {
      if (id === 'search') { muGo('search'); const q = $('vmQ'); if (q) q.focus(); return; }
      muGo(id);
    };
    nav.appendChild(b);
  });

  const wrap = $('vmPls');
  wrap.innerHTML = '';
  if (!MU.playlists.length) {
    wrap.appendChild(el('div', 'vm-plempty',
      esc(L('No playlists yet. Make one, then add anything you find with the ⋮ menu on a track.'))));
    return;
  }
  MU.playlists.forEach(p => {
    const b = el('button', 'vm-plbtn' + (MU.view === 'pl' && MU.openPl === p.id ? ' on' : ''));
    const art = el('span', 'vm-plart');
    art.style.background = muPlArt(p);
    if (!muPlCover(p)) art.innerHTML = '<svg width="13" height="13"><use href="#i-music"/></svg>';
    const meta = el('span', 'vm-plmeta',
      '<span class="vm-plname">' + esc(p.name) + '</span>' +
      '<span class="vm-plcount">' + esc(p.tracks.length === 1 ? L('1 song') : L('{n} songs', { n: p.tracks.length })) + '</span>');
    b.appendChild(art);
    b.appendChild(meta);
    b.onclick = () => muOpenPl(p.id);
    b.oncontextmenu = e => { e.preventDefault(); muPlMenu(p.id, b); };
    wrap.appendChild(b);
  });
}

/* a playlist wears the cover of its first track, and its colour when empty */
function muPlCover(p) {
  const first = p.tracks.find(id => { const s = muSong(id); return s && s.img; });
  const s = first ? muSong(first) : null;
  return s ? s.img : null;
}
function muPlArt(p) { return muArt(muPlCover(p), muArtOf(p.art)); }

/* ── the player bar ────────────────────────────────────────────────────── */
function muPaintBar() {
  if (!$('vmTitle')) return;
  const radio = S.source === 'radio' && S.stationIdx >= 0;
  const s = MU.now ? muSong(MU.now) : null;

  if (radio) {
    const st = S.radios[S.stationIdx];
    $('vmTitle').textContent = st ? st.n : L('Radio');
    $('vmArtist').textContent = L('Game radio · live');
    $('vmCover').style.background = 'linear-gradient(135deg,#00c0e8,#6d7cff)';
  } else if (s) {
    $('vmTitle').textContent = s.t;
    $('vmArtist').textContent = s.a || '—';
    $('vmCover').style.background = muSongArt(s);
  } else {
    $('vmTitle').textContent = L('Nothing playing');
    $('vmArtist').textContent = L('Pick something to get the car moving');
    $('vmCover').style.background = MU_NOART;
  }

  $('vmPlayIcon').setAttribute('href', S.playing ? '#i-pause' : '#i-play');
  $('vmLike').classList.toggle('on', !!(s && muLiked(s.id)));
  $('vmLike').style.visibility = s ? 'visible' : 'hidden';
  $('vmShuf').classList.toggle('on', !!S.shuffle);
  $('vmRep').classList.toggle('on', S.repeat !== 'off');
  $('vmRepIcon').setAttribute('href', S.repeat === 'one' ? '#i-repeat1' : '#i-repeat');
  $('vmCtx').textContent = radio ? L('Game radio') : (MU.ctx.label ? L(MU.ctx.label) : L('Library'));
  $('muVolIcon').setAttribute('href', S.vol > 0 ? '#i-voice' : '#i-voiceoff');

  /* where the sound is actually going — a passenger with the tablet open in
     somebody else's car should not think the buttons are broken */
  const where = $('vmWhere');
  if (where) {
    const text = $('vmWhereText');
    const st = muMyStream();
    if (st && st.id === MU_LOCAL) {
      where.className = 'vm-where warn';
      text.textContent = L('Local only. You are not in a vehicle.');
    } else if (st && !st.ctrl) {
      where.className = 'vm-where';
      text.textContent = L('Someone else is driving the stereo');
    } else {
      where.className = 'vm-where';
      text.textContent = L('Plays on the car speakers');
    }
  }
}

function muPaintProgress() {
  if (!$('vmSeekFill')) return;
  /* a finger is on the scrubber — the once-a-second repaint would drag the
     handle back out from under it */
  if (S.seeking) return;
  const s = MU.now ? muSong(MU.now) : null;
  const st = muMyStream();
  const dur = (st && st.yt && st.yt.dur) || (s && s.len) || 0;
  const pct = dur > 0 ? clamp(S.elapsed / dur * 100, 0, 100) : 0;
  $('vmSeekFill').style.width = pct + '%';
  $('vmSeekDot').style.left = pct + '%';
  $('vmElapsed').textContent = fmtTime(S.elapsed || 0);
  $('vmLen').textContent = dur > 0 ? fmtTime(dur) : '—:—';
}

/* ── reusable pieces ───────────────────────────────────────────────────── */

function muHead(body, title, sub, extra) {
  const h = el('div', 'vm-head');
  h.appendChild(el('span', 'vm-headtitle', esc(title)));
  if (sub) h.appendChild(el('span', 'vm-headsub', esc(sub)));
  h.appendChild(el('span', 'vm-headspring'));
  if (extra) h.appendChild(extra);
  body.appendChild(h);
  return h;
}

function muCards(body) { const w = el('div', 'vm-cards'); body.appendChild(w); return w; }
function muList(body) { const w = el('div', 'vm-list'); body.appendChild(w); return w; }

/* One track row. `opts` decides which of the extras it wears:
     idx      show a running number instead of nothing
     onPlay   what pressing it does (defaults to playing that one track)
     menu     extra entries for the ⋮ menu
     remove   a remove handler, which also adds the entry to the menu
     move     a (dir) handler for reordering inside a playlist          */
function muRow(id, opts) {
  opts = opts || {};
  const s = muSong(id);
  if (!s) return null;
  const isNow = MU.now === id;
  const row = el('button', 'vm-row' + (isNow ? ' on' : ''));

  const idx = el('span', 'vm-rowidx');
  if (isNow) {
    idx.innerHTML = '<span class="vm-eq' + (S.playing ? '' : ' paused') + '"><i></i><i></i><i></i></span>';
  } else {
    idx.textContent = opts.idx != null ? String(opts.idx) : '';
  }
  row.appendChild(idx);

  const art = el('span', 'vm-rowart');
  art.style.background = muSongArt(s);
  row.appendChild(art);

  row.appendChild(el('span', 'vm-rowmid',
    '<span class="vm-rowtitle">' + esc(s.t) + '</span>' +
    '<span class="vm-rowsub">' + esc([s.a, s.alb].filter(Boolean).join(' · ') || '—') + '</span>'));

  row.appendChild(el('span', 'vm-rowlen', muLen(s.len)));

  const btns = el('span', 'vm-rowbtns');

  const like = el('button', 'vm-rowbtn' + (muLiked(id) ? ' lit' : ''),
    '<svg width="16" height="16"><use href="#i-heart"/></svg>');
  like.title = L('Like');
  like.onclick = e => { e.stopPropagation(); muToggleLike(id); };
  btns.appendChild(like);

  if (opts.move) {
    const up = el('button', 'vm-rowbtn', '<svg width="15" height="15"><use href="#i-up"/></svg>');
    up.title = L('Move up');
    up.onclick = e => { e.stopPropagation(); opts.move(-1); };
    const down = el('button', 'vm-rowbtn', '<svg width="15" height="15"><use href="#i-down"/></svg>');
    down.title = L('Move down');
    down.onclick = e => { e.stopPropagation(); opts.move(1); };
    btns.appendChild(up);
    btns.appendChild(down);
  }

  const dots = el('button', 'vm-rowbtn', '<svg width="16" height="16"><use href="#i-dots"/></svg>');
  dots.title = L('More');
  dots.onclick = e => { e.stopPropagation(); muMenu(id, dots, opts); };
  btns.appendChild(dots);

  row.appendChild(btns);

  row.onclick = () => { if (opts.onPlay) opts.onPlay(); else muStart([id], opts.ctx || MU.ctx, id); };
  row.oncontextmenu = e => { e.preventDefault(); muMenu(id, dots, opts); };
  return row;
}

/* One square card — an album, a playlist, an artist, or a song in a carousel */
function muCard(item) {
  const isTrack = !!item.vid;
  const card = el('button', 'vm-card' + (item.kind === 'artist' ? ' round' : ''));
  const art = el('span', 'vm-cardart');
  art.style.background = muArt(item.img, muHashArt(item.id || item.t));

  const play = el('button', 'vm-cardplay', '<svg width="15" height="15"><use href="#i-play"/></svg>');
  play.onclick = e => {
    e.stopPropagation();
    if (isTrack) { const s = muPut(item); if (s) muStart([s.id], { k: 'yt', label: 'YouTube' }, s.id); }
    else muOpenPage(item.kind, item.id, item.t, item.img);
  };
  art.appendChild(play);
  card.appendChild(art);

  card.appendChild(el('span', 'vm-cardtitle', esc(item.t)));
  card.appendChild(el('span', 'vm-cardsub',
    esc(item.a || (item.kind ? L(item.kind[0].toUpperCase() + item.kind.slice(1)) : ''))));

  card.onclick = () => {
    if (isTrack) { const s = muPut(item); if (s) muStart([s.id], { k: 'yt', label: 'YouTube' }, s.id); }
    else muOpenPage(item.kind, item.id, item.t, item.img);
  };
  if (isTrack) {
    card.oncontextmenu = e => {
      e.preventDefault();
      const s = muPut(item);
      if (s) muMenu(s.id, card, {});
    };
  }
  return card;
}

function muEmpty(body, icon, title, text, action) {
  const w = el('div', 'vm-empty');
  w.appendChild(el('span', 'vm-emptyic', '<svg width="24" height="24"><use href="#' + icon + '"/></svg>'));
  w.appendChild(el('span', 'vm-emptytitle', esc(title)));
  if (text) w.appendChild(el('span', 'vm-emptytext', esc(text)));
  if (action) w.appendChild(action);
  body.appendChild(w);
}

/* the Music app used to draw its own 22px red ring at a fixed 56px from the
   top of a 500px pane. It uses the unit-wide loader now — same ring as the
   Store and everywhere else, and CENTRED in whatever it is dropped into. */
function muLoading(body, text) {
  const w = el('div', 'ld vm-ld');
  w.innerHTML = spinner() + '<span class="ld-txt">' + esc(text || L('Loading…')) + '</span>';
  body.appendChild(w);
}

function muNote(body) {
  if (!MU.status) return;
  const n = el('div', 'vm-note',
    '<svg width="15" height="15"><use href="#i-sos"/></svg><span>' + esc(L(MU.status)) + '</span>');
  body.appendChild(n);
}

/* ── the body ──────────────────────────────────────────────────────────── */
function muRenderBody() {
  const body = $('vmBody');
  if (!body) return;
  /* The body is rebuilt from scratch on every repaint, and a repaint can be
     triggered by something the driver did not do — a track ending, a like
     syncing in. Without this, scrolling halfway down a long playlist and
     waiting three minutes silently teleports you back to the top.
     muGo() zeroes scrollTop before rendering, so navigation still lands at the
     top the way it should. */
  const keepScroll = body.scrollTop;
  body.innerHTML = '';

  const back = $('vmBack');
  if (back) back.hidden = !(MU.view === 'pl' || MU.view === 'page');

  const q = $('vmQ');
  if (q) {
    $('vmQX').classList.toggle('on', !!q.value);
    if (MU.view !== 'search' && q.value !== MU.q) { /* leave what the driver typed */ }
  }

  muNote(body);

  const V = {
    home: muViewHome, search: muViewSearch, lib: muViewLib, liked: muViewLiked,
    recent: muViewRecent, radio: muViewRadio,
    pl: muViewPl, page: muViewPage,
  };
  (V[MU.view] || muViewHome)(body);
  if (keepScroll) body.scrollTop = keepScroll;
}

function muGreeting() {
  const t = S.t;
  const h = t ? t.clockH : new Date().getHours();
  if (h < 5) return L('Still out there');
  if (h < 12) return L('Good morning');
  if (h < 18) return L('Good afternoon');
  return L('Good evening');
}

function muTotal(ids) {
  let n = 0;
  ids.forEach(id => { const s = muSong(id); if (s) n += s.len || 0; });
  if (!n) return '';
  const h = Math.floor(n / 3600);
  const m = Math.round((n % 3600) / 60);
  return h ? L('{h} hr {m} min', { h, m }) : L('{m} min', { m });
}

/* HOME ─────────────────────────────────────────────────────────────────── */
function muViewHome(body) {
  const quick = MU.recents.slice(0, 8);
  muHead(body, muGreeting(), quick.length ? 'Pick up where you left off' : 'Search for anything on YouTube');

  if (quick.length) {
    const w = muCards(body);
    quick.forEach(id => {
      const s = muSong(id);
      if (!s) return;
      w.appendChild(muCard({ id: s.id, t: s.t, a: s.a, img: s.img, vid: s.vid }));
    });
  } else {
    const b = el('button', 'vm-btn', '<svg width="15" height="15"><use href="#i-search"/></svg><span>Search YouTube</span>');
    b.onclick = () => { muGo('search'); const q = $('vmQ'); if (q) q.focus(); };
    muEmpty(body, 'i-music', 'Nothing played yet',
      'Search for a song, an album or an artist and it comes out of the car speakers for everyone nearby.', b);
  }

  if (MU.playlists.length) {
    muHead(body, 'Your playlists', muPlural(MU.playlists.length, 'playlist'));
    const w = muCards(body);
    MU.playlists.slice(0, 12).forEach(p => {
      const card = el('button', 'vm-card');
      const art = el('span', 'vm-cardart');
      art.style.background = muPlArt(p);
      const play = el('button', 'vm-cardplay', '<svg width="15" height="15"><use href="#i-play"/></svg>');
      play.onclick = e => {
        e.stopPropagation();
        muStart(p.tracks, { k: 'pl', label: p.name, id: p.id });
      };
      art.appendChild(play);
      card.appendChild(art);
      card.appendChild(el('span', 'vm-cardtitle', esc(p.name)));
      card.appendChild(el('span', 'vm-cardsub', muPlural(p.tracks.length, 'song')));
      card.onclick = () => muOpenPl(p.id);
      card.oncontextmenu = e => { e.preventDefault(); muPlMenu(p.id, card); };
      w.appendChild(card);
    });
  }

  /* YouTube Music's own home feed, so there is something to browse before
     anybody has searched for anything */
  if (MU.homeState === 'loading') {
    muHead(body, 'From YouTube Music');
    muLoading(body, 'Fetching what is popular right now…');
  } else if (MU.home && MU.home.length) {
    MU.home.forEach(sh => {
      if (!sh.items.length) return;
      muHead(body, sh.title);
      const w = muCards(body);
      sh.items.slice(0, 12).forEach(it => w.appendChild(muCard(it)));
    });
  }
}

/* SEARCH ───────────────────────────────────────────────────────────────── */
const MU_FILTERS = [
  ['all', 'All'], ['songs', 'Songs'], ['albums', 'Albums'],
  ['playlists', 'Playlists'], ['artists', 'Artists'],
];

function muViewSearch(body) {
  if (MU.searching) { muLoading(body, 'Searching YouTube…'); return; }
  if (!MU.results) {
    muEmpty(body, 'i-search', 'Search YouTube',
      'Songs, albums, artists and playlists. All of it plays through the car stereo for everyone nearby.');
    return;
  }
  const R = MU.results;
  const groups = {};
  R.shelves.forEach(sh => { groups[sh.group] = true; });

  const chips = el('div', 'vm-chips');
  MU_FILTERS.forEach(([id, label]) => {
    if (id !== 'all' && !groups[id]) return;
    const c = el('button', 'vm-chip' + (MU.filter === id ? ' on' : ''), esc(label));
    c.onclick = () => { MU.filter = id; muRenderBody(); };
    chips.appendChild(c);
  });
  body.appendChild(chips);

  const shown = R.shelves.filter(sh => MU.filter === 'all' || sh.group === MU.filter);

  if (R.top && MU.filter === 'all') {
    muHead(body, 'Top result');
    const w = muCards(body);
    w.appendChild(muCard(R.top));
  }

  if (!shown.length) {
    muEmpty(body, 'i-search', 'Nothing here', 'YouTube found nothing matching “' + R.q + '”.');
    return;
  }

  shown.forEach(sh => {
    muHead(body, sh.title);
    if (sh.group === 'songs') {
      const list = muList(body);
      const ids = sh.items.filter(i => i.vid).map(i => { const s = muPut(i); return s && s.id; }).filter(Boolean);
      ids.forEach((id, i) => {
        const row = muRow(id, {
          idx: i + 1,
          ctx: { k: 'search', label: 'Search · ' + R.q, id: null },
          onPlay: () => muStart(ids, { k: 'search', label: 'Search · ' + R.q, id: null }, id),
        });
        if (row) list.appendChild(row);
      });
    } else {
      const w = muCards(body);
      sh.items.forEach(it => w.appendChild(muCard(it)));
    }
  });
}

/* YOUR SONGS · LIKED · HISTORY ─────────────────────────────────────────── */
function muSimpleList(body, ids, ctx, opts) {
  opts = opts || {};
  const list = muList(body);
  ids.forEach((id, i) => {
    const row = muRow(id, {
      idx: i + 1,
      ctx: ctx,
      onPlay: () => muStart(ids, ctx, id),
      remove: opts.remove ? () => opts.remove(id, i) : null,
      removeLabel: opts.removeLabel,
    });
    if (row) list.appendChild(row);
  });
}

function muPageHead(body, opts) {
  const head = el('div', 'vm-phead');
  const art = el('div', 'vm-pheadart');
  art.style.background = opts.art;
  if (opts.icon) art.innerHTML = '<svg width="44" height="44"><use href="#' + opts.icon + '"/></svg>';
  head.appendChild(art);

  const meta = el('div', 'vm-pheadmeta');
  meta.appendChild(el('span', 'vm-pkind', esc(opts.kind)));
  meta.appendChild(el('span', 'vm-ptitle' + (String(opts.title).length > 28 ? ' long' : ''), esc(opts.title)));
  if (opts.note) meta.appendChild(el('span', 'vm-pnote', esc(opts.note)));
  if (opts.stats) meta.appendChild(el('span', 'vm-pstats', esc(opts.stats)));

  const btns = el('div', 'vm-pbtns');
  (opts.buttons || []).forEach(b => btns.appendChild(b));
  meta.appendChild(btns);

  head.appendChild(meta);
  body.appendChild(head);
}

function muPlayBtn(label, fn) {
  const b = el('button', 'vm-btn play', '<svg width="15" height="15"><use href="#i-play"/></svg><span>' + esc(label) + '</span>');
  b.onclick = fn;
  return b;
}
function muGhostBtn(label, icon, fn) {
  const b = el('button', 'vm-btn ghost',
    (icon ? '<svg width="15" height="15"><use href="#' + icon + '"/></svg>' : '') + '<span>' + esc(label) + '</span>');
  b.onclick = fn;
  return b;
}

function muViewLib(body) {
  const ids = MU.lib;
  const ctx = { k: 'lib', label: L('Your songs'), id: null };
  muPageHead(body, {
    kind: L('Library'), title: L('Your songs'),
    art: ids.length ? muSongArt(muSong(ids[0])) : MU_ARTS[1],
    icon: ids.length ? null : 'i-music',
    stats: ids.length ? ((ids.length === 1 ? L('1 song') : L('{n} songs', { n: ids.length })) + (muTotal(ids) ? ' · ' + muTotal(ids) : '')) : L('Empty'),
    buttons: ids.length ? [
      muPlayBtn(L('Play'), () => muStart(ids, ctx)),
      muGhostBtn(L('Shuffle'), 'i-shuffle', () => { S.shuffle = true; muPaintBar(); muStart(muShuffled(ids), ctx); }),
    ] : [],
  });
  if (!ids.length) {
    muEmpty(body, 'i-music', L('No saved songs yet'),
      L('Anything you find can be saved here from the ⋮ menu on a track.'));
    return;
  }
  muSimpleList(body, ids, ctx, { remove: id => muLibRemove(id), removeLabel: L('Remove from your songs') });
}

function muViewLiked(body) {
  const ids = MU.likes;
  const ctx = { k: 'liked', label: L('Liked songs'), id: null };
  muPageHead(body, {
    kind: L('Playlist'), title: L('Liked songs'),
    art: ids.length ? muSongArt(muSong(ids[0])) : MU_ARTS[0],
    icon: ids.length ? null : 'i-heart',
    stats: ids.length ? ((ids.length === 1 ? L('1 song') : L('{n} songs', { n: ids.length })) + (muTotal(ids) ? ' · ' + muTotal(ids) : '')) : L('Nothing liked yet'),
    buttons: ids.length ? [
      muPlayBtn(L('Play'), () => muStart(ids, ctx)),
      muGhostBtn(L('Shuffle'), 'i-shuffle', () => { S.shuffle = true; muPaintBar(); muStart(muShuffled(ids), ctx); }),
    ] : [],
  });
  if (!ids.length) {
    muEmpty(body, 'i-heart', L('Nothing liked yet'), L('Tap the heart on any track and it lands here.'));
    return;
  }
  muSimpleList(body, ids, ctx, { remove: id => muToggleLike(id), removeLabel: L('Unlike') });
}

function muViewRecent(body) {
  const ids = MU.recents;
  const ctx = { k: 'recent', label: L('History'), id: null };
  muHead(body, L('History'), ids.length ? (ids.length === 1 ? L('1 track') : L('{n} tracks', { n: ids.length })) : '',
    ids.length ? muGhostBtn(L('Clear'), 'i-trash', () => {
      MU.recents = [];
      muSaveSoon();
      muRender();
    }) : null);
  if (!ids.length) {
    muEmpty(body, 'i-clock', L('Nothing played yet'), L('Everything you play shows up here.'));
    return;
  }
  muSimpleList(body, ids, ctx, {
    remove: (id, i) => { MU.recents.splice(i, 1); muSaveSoon(); muRender(); },
    removeLabel: L('Remove from history'),
  });
}

/* A PLAYLIST OF THE DRIVER'S ───────────────────────────────────────────── */
function muViewPl(body) {
  const p = muPl(MU.openPl);
  if (!p) { muGo('home'); return; }
  const ctx = { k: 'pl', label: p.name, id: p.id };

  muPageHead(body, {
    kind: L('Playlist'), title: p.name, note: p.note,
    art: muPlArt(p),
    icon: muPlCover(p) ? null : 'i-music',
    stats: (p.tracks.length === 1 ? L('1 song') : L('{n} songs', { n: p.tracks.length })) + (muTotal(p.tracks) ? ' · ' + muTotal(p.tracks) : ''),
    buttons: [
      p.tracks.length ? muPlayBtn(L('Play'), () => muStart(p.tracks, ctx)) : null,
      p.tracks.length ? muGhostBtn(L('Shuffle'), 'i-shuffle',
        () => { S.shuffle = true; muPaintBar(); muStart(muShuffled(p.tracks), ctx); }) : null,
      muGhostBtn(L('Edit'), 'i-pencil', () => muPlDialog(p.id)),
      muGhostBtn(L('Delete'), 'i-trash', () => muConfirm(
        L('Delete “{name}”?', { name: p.name }),
        L('The songs stay in your library. Only the playlist goes.'),
        () => muPlDelete(p.id))),
    ].filter(Boolean),
  });

  if (!p.tracks.length) {
    const b = el('button', 'vm-btn', '<svg width="15" height="15"><use href="#i-search"/></svg><span>' + esc(L('Find something')) + '</span>');
    b.onclick = () => { muGo('search'); const q = $('vmQ'); if (q) q.focus(); };
    muEmpty(body, 'i-plus', L('This playlist is empty'),
      L('Search for a track, then use the ⋮ menu → Add to playlist.'), b);
    return;
  }

  const list = muList(body);
  p.tracks.forEach((id, i) => {
    const row = muRow(id, {
      idx: i + 1,
      ctx: ctx,
      onPlay: () => muStart(p.tracks, ctx, id),
      move: dir => muPlMove(p.id, i, dir),
      remove: () => muPlRemoveAt(p.id, i),
      removeLabel: L('Remove from this playlist'),
    });
    if (row) list.appendChild(row);
  });
}

/* AN ALBUM OR PLAYLIST THAT LIVES ON YOUTUBE ───────────────────────────── */
function muViewPage(body) {
  const pg = MU.page;
  if (!pg) { muGo('home'); return; }
  const ctx = { k: 'page', label: pg.t, id: pg.id };

  muPageHead(body, {
    kind: pg.kind === 'album' ? L('Album') : (pg.kind === 'artist' ? L('Artist') : L('Playlist')),
    title: pg.t,
    note: pg.a,
    art: muArt(pg.img, muHashArt(pg.id)),
    icon: pg.img ? null : 'i-music',
    stats: pg.tracks.length
      ? ((pg.tracks.length === 1 ? L('1 song') : L('{n} songs', { n: pg.tracks.length })) + (muTotal(pg.tracks) ? ' · ' + muTotal(pg.tracks) : ''))
      : (MU.pageLoading ? L('Loading…') : ''),
    buttons: pg.tracks.length ? [
      muPlayBtn(L('Play'), () => muStart(pg.tracks, ctx)),
      muGhostBtn(L('Shuffle'), 'i-shuffle',
        () => { S.shuffle = true; muPaintBar(); muStart(muShuffled(pg.tracks), ctx); }),
      muGhostBtn(L('Save as playlist'), 'i-save', () => {
        const p = muPlNew(pg.t, pg.kind === 'album' ? ('Album · ' + (pg.a || '')) : 'Saved from YouTube');
        muPlAddMany(p.id, pg.tracks);
        muRenderRail();
      }),
    ] : [],
  });

  if (MU.pageLoading) { muLoading(body, L('Opening it on YouTube…')); return; }
  if (!pg.tracks.length) {
    muEmpty(body, 'i-yt', pg.err ? L('Could not open that') : L('Nothing playable in there'),
      pg.err ? L(pg.err) : L('YouTube listed no tracks for this one.'));
    return;
  }

  const list = muList(body);
  pg.tracks.forEach((id, i) => {
    const row = muRow(id, {
      idx: i + 1,
      ctx: ctx,
      onPlay: () => muStart(pg.tracks, ctx, id),
    });
    if (row) list.appendChild(row);
  });
}

/* THE GAME'S OWN RADIO ─────────────────────────────────────────────────── */
function muViewRadio(body) {
  muHead(body, L('Car radio'), L('The stations built into the car'));
  if (!S.radios || !S.radios.length) {
    muEmpty(body, 'i-signal', L('No stations'), L('Config.RadioStations is empty.'));
    return;
  }
  const note = el('div', 'vm-note ok',
    '<svg width="15" height="15"><use href="#i-signal"/></svg>' +
    '<span>' + esc(L('These are the game\'s own stations. Tuning one stops whatever the head unit is playing — the two would otherwise play over each other.')) +
    '</span>');
  body.appendChild(note);

  const w = muCards(body);
  S.radios.forEach((r, i) => {
    const card = el('button', 'vm-card');
    const art = el('span', 'vm-cardart');
    art.style.background = muArtOf(i + 2);
    art.innerHTML = '<span style="position:absolute;inset:0;display:grid;place-items:center;color:#fff">' +
                    '<svg width="30" height="30" style="stroke:currentColor;fill:none"><use href="#i-signal"/></svg></span>';
    const play = el('button', 'vm-cardplay', '<svg width="15" height="15"><use href="#i-play"/></svg>');
    play.onclick = e => { e.stopPropagation(); muTuneRadio(i); };
    art.appendChild(play);
    card.appendChild(art);
    card.appendChild(el('span', 'vm-cardtitle', esc(r.n)));
    card.appendChild(el('span', 'vm-cardsub',
      esc(S.source === 'radio' && S.stationIdx === i ? L('Playing') : L('Game radio'))));
    card.onclick = () => muTuneRadio(i);
    w.appendChild(card);
  });

  if (S.source === 'radio') {
    const off = el('button', 'vm-btn ghost', '<svg width="15" height="15"><use href="#i-x"/></svg><span>' + esc(L('Turn the radio off')) + '</span>');
    off.style.marginTop = '18px';
    off.onclick = () => {
      post('mxGameRadioOff');
      S.source = 'library';
      S.stationIdx = -1;
      S.playing = false;
      renderNowPlaying();
      muRender();
    };
    body.appendChild(off);
  }
}

function muTuneRadio(i) {
  muStopMine();
  post('mxGameRadio', { i: S.radios[i].i });
  S.source = 'radio';
  S.stationIdx = i;
  S.playing = true;
  MU.now = null;
  renderNowPlaying();
  muRender();
}

/* The Sound Check VIEW is gone from the app — a music player should not
   have a diagnostics tab sitting next to Liked Songs. What it did lives
   on in `/carradiosound`, which runs the same tests and reports them in
   chat and the F8 console, and in `/carradioaudio` for the escape hatch. */


/* the full check, run from /carradiosound */
function soundCheck() {
  muLog('--- sound check ---');
  const a = new Audio('music/underpass.wav');
  a.volume = clamp(S.vol / 100, 0, 1);
  let localOk = false;
  const done = () => {
    const st = muMyStream();
    const y = (st && st.yt) ? ytStats(st.yt) : null;
    fetch('https://www.youtube.com/favicon.ico', { mode: 'no-cors', cache: 'no-store' })
      .then(() => true).catch(() => false)
      .then(net => {
        post('mxDiag', {
          localOk: localOk,
          ctx: AU.ctx ? AU.ctx.state : 'none',
          pending: AU.pending.size,
          net: !!net,
          vol: S.vol,
          embedOk: !!(y && y.sounded),
          embedErr: y ? y.err : 0,
          audible: !!(y && y.audible),
          level: st ? Math.round(clamp((st.vol / 100) * (st.gain != null ? st.gain : 1), 0, 1) * 100) : null,
          log: MU.log.slice(-24),
        });
      });
  };
  const p = a.play();
  if (p && p.catch) {
    p.then(() => { localOk = true; }).catch(() => { localOk = false; });
  }
  setTimeout(() => { try { a.pause(); } catch (e) { } done(); }, 4200);
}

/* ── the full-screen player ────────────────────────────────────────────── */
function muRenderFull() {
  const full = $('vmFull');
  if (!full) return;
  full.classList.toggle('on', !!MU.full);
  if (!MU.full) return;

  const s = MU.now ? muSong(MU.now) : null;
  $('vmFullArt').style.background = s ? muSongArt(s) : MU_NOART;
  $('vmFullTitle').textContent = s ? s.t : '—';
  $('vmFullArtist').textContent = s ? (s.a || '—') : '—';
  $('vmFullFrom').textContent = L(MU.ctx.label || 'Library');

  const tabs = $('vmFullTabs');
  tabs.innerHTML = '';
  [['next', L('Up next')], ['lyrics', L('Lyrics')]].forEach(([id, label]) => {
    const b = el('button', 'vm-fulltab' + (MU.fullTab === id ? ' on' : ''), esc(label));
    b.onclick = () => {
      MU.fullTab = id;
      if (id === 'lyrics' && s && s.vid) muLoadLyrics(s.vid);
      muRenderFull();
    };
    tabs.appendChild(b);
  });
  muRenderFullPane();
}

function muRenderFullPane() {
  const pane = $('vmFullPane');
  if (!pane || !MU.full) return;
  pane.innerHTML = '';

  if (MU.fullTab === 'lyrics') {
    const s = MU.now ? muSong(MU.now) : null;
    if (!s || !s.vid) { muEmpty(pane, 'i-msg', L('No lyrics'), L('Lyrics only come with YouTube tracks.')); return; }
    if (!MU.lyrics || MU.lyrics.vid !== s.vid) { muLoadLyrics(s.vid); muLoading(pane, L('Looking for lyrics…')); return; }
    if (MU.lyrics.loading) { muLoading(pane, L('Looking for lyrics…')); return; }
    if (MU.lyrics.none) { muEmpty(pane, 'i-msg', L('No lyrics for this one'), L('YouTube has none for this track.')); return; }
    pane.appendChild(el('div', 'vm-lyrics', esc(MU.lyrics.text)));
    if (MU.lyrics.source) pane.appendChild(el('div', 'vm-lyricsrc', esc(MU.lyrics.source)));
    return;
  }

  /* Up next: the hand-queued tracks first, then what is left of the order */
  const rows = [];
  MU.queue.forEach(id => rows.push({ id: id, queued: true }));
  MU.order.slice(MU.idx + 1, MU.idx + 1 + 40).forEach(id => rows.push({ id: id, queued: false }));

  if (!rows.length) {
    muEmpty(pane, 'i-queue', L('Nothing up next'),
      L('When the list runs out the car keeps playing with a radio built from the last track.'));
    return;
  }

  if (MU.queue.length) {
    const h = el('div', 'vm-head');
    h.appendChild(el('span', 'vm-headtitle', esc(L('Queued'))));
    h.appendChild(el('span', 'vm-headspring'));
    const clear = el('button', 'vm-btn ghost sm', esc(L('Clear')));
    clear.onclick = muQueueClear;
    h.appendChild(clear);
    pane.appendChild(h);
  }

  const list = muList(pane);
  rows.forEach((r, i) => {
    const row = muRow(r.id, {
      idx: i + 1,
      onPlay: () => {
        if (r.queued) {
          const at = MU.queue.indexOf(r.id);
          if (at >= 0) MU.queue.splice(at, 1);
          muSaveSoon();
        }
        muPlayId(r.id);
      },
      remove: r.queued ? () => {
        const at = MU.queue.indexOf(r.id);
        if (at >= 0) { MU.queue.splice(at, 1); muSaveSoon(); muRenderFullPane(); muPaint(); }
      } : null,
      removeLabel: L('Remove from the queue'),
    });
    if (row) list.appendChild(row);
  });
}

function muToggleFull() {
  MU.full = !MU.full;
  if (MU.full) {
    const s = MU.now ? muSong(MU.now) : null;
    if (MU.fullTab === 'lyrics' && s && s.vid) muLoadLyrics(s.vid);
  }
  muRenderFull();
}

/* ══════════════════════════════════════════════════════════════════════════
   11 · MENUS AND DIALOGS
   ══════════════════════════════════════════════════════════════════════════
   Both are absolutely positioned inside #unit rather than in the document, so
   they scale and clip with the tablet instead of floating over the game at the
   wrong size. */

function muCloseMenu() {
  const m = document.querySelector('.vm-menu');
  if (m) m.remove();
}

function muMenuAt(anchor, build) {
  muCloseMenu();
  const unit = $('unit');
  const menu = el('div', 'vm-menu');
  build(menu);
  unit.appendChild(menu);

  /* place it against the anchor, then pull it back inside the tablet — a menu
     opened on the last row of a list would otherwise hang off the bottom */
  const a = anchor.getBoundingClientRect();
  const u = unit.getBoundingClientRect();
  const scale = (u.width / unit.offsetWidth) || 1;
  const mw = menu.offsetWidth, mh = menu.offsetHeight;
  let x = (a.right - u.left) / scale - mw;
  let y = (a.bottom - u.top) / scale + 6;
  if (y + mh > unit.offsetHeight - 8) y = (a.top - u.top) / scale - mh - 6;
  menu.style.left = clamp(x, 8, unit.offsetWidth - mw - 8) + 'px';
  menu.style.top = clamp(y, 8, unit.offsetHeight - mh - 8) + 'px';

  setTimeout(() => {
    const off = ev => {
      if (menu.contains(ev.target)) return;
      muCloseMenu();
      document.removeEventListener('pointerdown', off, true);
    };
    document.addEventListener('pointerdown', off, true);
  }, 0);
  return menu;
}

function muMenuItem(menu, icon, label, fn, danger) {
  const b = el('button', danger ? 'danger' : '',
    '<svg width="15" height="15"><use href="#' + icon + '"/></svg><span>' + esc(label) + '</span>');
  b.onclick = () => { muCloseMenu(); fn(); };
  menu.appendChild(b);
  return b;
}
function muMenuSep(menu, label) { menu.appendChild(el('div', 'vm-menusep', label ? esc(label) : '')); }

/* the ⋮ on a track */
function muMenu(id, anchor, opts) {
  opts = opts || {};
  const s = muSong(id);
  if (!s) return;
  muMenuAt(anchor, menu => {
    muMenuItem(menu, 'i-play', L('Play now'), () => muStart([id], MU.ctx, id));
    muMenuItem(menu, 'i-queue', L('Play next'), () => muQueueAdd(id, true));
    muMenuItem(menu, 'i-plus', L('Add to the queue'), () => muQueueAdd(id, false));
    if (s.vid) muMenuItem(menu, 'i-signal', L('Start a radio from this'), () => muStartRadio(id));

    muMenuSep(menu);
    muMenuItem(menu, 'i-heart', muLiked(id) ? L('Remove from liked songs') : L('Add to liked songs'),
      () => muToggleLike(id));
    if (!muInLib(id)) muMenuItem(menu, 'i-save', L('Save to your songs'), () => muLibAdd(id));
    else muMenuItem(menu, 'i-trash', L('Remove from your songs'), () => muLibRemove(id));

    muMenuSep(menu, L('Add to playlist'));
    if (!MU.playlists.length) {
      muMenuItem(menu, 'i-plus', L('New playlist…'), () => muPlDialog(null, id));
    } else {
      MU.playlists.slice(0, 8).forEach(p => {
        muMenuItem(menu, 'i-music', p.name, () => muPlAdd(p.id, id));
      });
      muMenuItem(menu, 'i-plus', L('New playlist…'), () => muPlDialog(null, id));
    }

    if (opts.remove) {
      muMenuSep(menu);
      muMenuItem(menu, 'i-x', opts.removeLabel || L('Remove'), opts.remove, true);
    }
  });
}

/* right-click / long-press on a playlist in the rail */
function muPlMenu(plId, anchor) {
  const p = muPl(plId);
  if (!p) return;
  muMenuAt(anchor, menu => {
    muMenuItem(menu, 'i-play', L('Play'), () => muStart(p.tracks, { k: 'pl', label: p.name, id: p.id }));
    muMenuItem(menu, 'i-shuffle', L('Shuffle'),
      () => { S.shuffle = true; muPaintBar(); muStart(muShuffled(p.tracks), { k: 'pl', label: p.name, id: p.id }); });
    muMenuSep(menu);
    muMenuItem(menu, 'i-pencil', L('Rename and recolour…'), () => muPlDialog(p.id));
    muMenuItem(menu, 'i-trash', L('Delete playlist'),
      () => muConfirm(L('Delete “{name}”?', { name: p.name }), L('The songs stay in your library. Only the playlist goes.'),
                      () => muPlDelete(p.id)), true);
  });
}

/* ── dialogs ───────────────────────────────────────────────────────────── */
function muCloseDialog() {
  const d = document.querySelector('.vm-dlg-ov');
  if (d) d.remove();
}

function muDialog(title, text, build, onSave, saveLabel) {
  muCloseDialog();
  const ov = el('div', 'vm-dlg-ov');
  const box = el('div', 'vm-dlg');
  box.appendChild(el('div', 'vm-dlgtitle', esc(title)));
  if (text) box.appendChild(el('div', 'vm-dlgtext', esc(text)));

  const state = {};
  if (build) build(box, state);

  const row = el('div', 'vm-dlgrow');
  const cancel = el('button', 'vm-btn ghost', esc(L('Cancel')));
  cancel.onclick = muCloseDialog;
  const save = el('button', 'vm-btn', esc(saveLabel || L('Save')));
  save.onclick = () => { if (onSave(state) !== false) muCloseDialog(); };
  row.appendChild(cancel);
  row.appendChild(save);
  box.appendChild(row);

  ov.appendChild(box);
  ov.onclick = e => { if (e.target === ov) muCloseDialog(); };
  $('unit').appendChild(ov);

  const first = box.querySelector('input, textarea');
  if (first) { first.focus(); if (first.select) first.select(); }

  box.addEventListener('keydown', e => {
    if (e.key === 'Enter' && e.target.tagName !== 'TEXTAREA') { e.preventDefault(); save.click(); }
    if (e.key === 'Escape') { e.preventDefault(); muCloseDialog(); }
  });
  return box;
}

function muField(box, state, key, label, value, placeholder, multiline) {
  const f = el('div', 'vm-dlgfield');
  f.appendChild(el('span', null, esc(label)));
  const input = document.createElement(multiline ? 'textarea' : 'input');
  input.value = value || '';
  input.placeholder = placeholder || '';
  if (multiline) input.rows = 2;
  input.oninput = () => { state[key] = input.value; };
  state[key] = value || '';
  f.appendChild(input);
  box.appendChild(f);
  return input;
}

/* create or edit a playlist — name, description and cover colour */
function muPlDialog(plId, addSongId) {
  const p = plId ? muPl(plId) : null;
  muDialog(p ? L('Edit playlist') : L('New playlist'), null, (box, state) => {
    muField(box, state, 'name', L('Name'), p ? p.name : '', L('Late night drive'));
    muField(box, state, 'note', L('Description'), p ? p.note : '', L('Optional'), true);

    const f = el('div', 'vm-dlgfield');
    f.appendChild(el('span', null, esc(L('Cover'))));
    const sw = el('div', 'vm-swatches');
    state.art = p ? p.art : 0;
    MU_ARTS.forEach((g, i) => {
      const b = el('button', 'vm-swatch' + (state.art === i ? ' on' : ''));
      b.style.background = g;
      b.onclick = () => {
        state.art = i;
        sw.querySelectorAll('.vm-swatch').forEach((x, j) => x.classList.toggle('on', j === i));
      };
      sw.appendChild(b);
    });
    f.appendChild(sw);
    box.appendChild(f);
  }, state => {
    const name = (state.name || '').trim();
    if (!name) { say(L('Give it a name'), 'warning'); return false; }
    if (p) {
      p.name = name.slice(0, 60);
      p.note = (state.note || '').slice(0, 160);
      p.art = state.art;
      muSaveSoon();
      say(L('Playlist updated'), 'success');
    } else {
      const np = muPlNew(name, state.note, state.art);
      if (addSongId) muPlAdd(np.id, addSongId, true);
      say(L('Created {name}', { name: np.name }), 'success');
      muOpenPl(np.id);
      return;
    }
    muRender();
  }, p ? L('Save') : L('Create'));
}

function muConfirm(title, text, onYes) {
  muDialog(title, text, null, () => { onYes(); }, L('Delete'));
}

/* ══════════════════════════════════════════════════════════════════════════
   12 · WIRING
   ══════════════════════════════════════════════════════════════════════════ */

function muWire() {
  /* ── search field ── */
  const q = $('vmQ');
  q.oninput = () => {
    $('vmQX').classList.toggle('on', !!q.value);
    muSuggest(q.value);
  };
  q.onkeydown = e => {
    if (e.key === 'Enter') { e.preventDefault(); muSearch(q.value); return; }
    if (e.key === 'Escape') { muHideSugg(); return; }
    if (!MU.sugg.length) return;
    if (e.key === 'ArrowDown') {
      e.preventDefault();
      MU.suggPick = (MU.suggPick + 1) % MU.sugg.length;
      q.value = MU.sugg[MU.suggPick];
      muRenderSugg();
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      MU.suggPick = (MU.suggPick - 1 + MU.sugg.length) % MU.sugg.length;
      q.value = MU.sugg[MU.suggPick];
      muRenderSugg();
    }
  };
  q.onfocus = () => { if (q.value.trim().length >= 2) muSuggest(q.value); };
  q.onblur = () => setTimeout(muHideSugg, 140);
  $('vmQX').onclick = () => {
    q.value = '';
    $('vmQX').classList.remove('on');
    MU.q = '';
    MU.results = null;
    muHideSugg();
    q.focus();
    muRender();
  };

  $('vmBack').onclick = () => muGo(MU.view === 'pl' ? 'home' : (MU.results ? 'search' : 'home'));
  $('vmNewPl').onclick = () => muPlDialog(null);

  /* ── transport ── */
  $('vmPlay').onclick = togglePlay;
  $('vmNext').onclick = () => muAdvance(1, false);
  $('vmPrev').onclick = muPrev;
  $('vmShuf').onclick = () => muSetShuffle(!S.shuffle);
  $('vmRep').onclick = muCycleRepeat;
  $('vmLike').onclick = () => { if (MU.now) muToggleLike(MU.now); };
  $('vmTitle').onclick = () => { if (MU.now) muToggleFull(); };
  $('vmCover').onclick = muToggleFull;
  $('vmQueueBtn').onclick = () => { MU.fullTab = 'next'; if (!MU.full) muToggleFull(); else muRenderFull(); };
  $('vmCollapse').onclick = muToggleFull;

  /* ── the scrubber ── */
  const seek = $('vmSeek');
  const posOf = ev => {
    const r = seek.getBoundingClientRect();
    return clamp((ev.clientX - r.left) / (r.width || 1), 0, 1);
  };
  const durNow = () => {
    const s = MU.now ? muSong(MU.now) : null;
    const st = muMyStream();
    return (st && st.yt && st.yt.dur) || (s && s.len) || 0;
  };
  let dragging = false;
  const preview = f => {
    $('vmSeekFill').style.width = (f * 100) + '%';
    $('vmSeekDot').style.left = (f * 100) + '%';
    const d = durNow();
    if (d > 0) $('vmElapsed').textContent = fmtTime(d * f);
  };
  seek.addEventListener('pointerdown', ev => {
    if (durNow() <= 0) return;
    dragging = true;
    S.seeking = true;
    seek.classList.add('grabbing');
    try { seek.setPointerCapture(ev.pointerId); } catch (e) { }
    preview(posOf(ev));
  });
  seek.addEventListener('pointermove', ev => { if (dragging) preview(posOf(ev)); });
  const endDrag = ev => {
    if (!dragging) return;
    dragging = false;
    S.seeking = false;
    seek.classList.remove('grabbing');
    const d = durNow();
    if (d > 0) muSeekTo(d * posOf(ev));
  };
  seek.addEventListener('pointerup', endDrag);
  seek.addEventListener('pointercancel', () => {
    dragging = false;
    S.seeking = false;
    seek.classList.remove('grabbing');
    muPaintProgress();
  });

  /* ── volume ── */
  $('muVol').oninput = e => {
    S.vol = Number(e.target.value);
    $('muVolVal').textContent = S.vol;
    $('muVolIcon').setAttribute('href', S.vol > 0 ? '#i-voice' : '#i-voiceoff');
    const setVol = $('setVol');
    if (setVol) { setVol.value = S.vol; $('setVolVal').textContent = S.vol; }
    applyMyVolume();
  };
  $('muVol').onchange = () => { post('mxVol', { vol: S.vol }); };
  let lastVol = 62;
  $('muVolBtn').onclick = () => {
    if (S.vol > 0) { lastVol = S.vol; S.vol = 0; } else { S.vol = lastVol || 62; }
    $('muVol').value = S.vol;
    $('muVolVal').textContent = S.vol;
    $('muVolIcon').setAttribute('href', S.vol > 0 ? '#i-voice' : '#i-voiceoff');
    applyMyVolume();
    post('mxVol', { vol: S.vol });
  };
}

/* ══════════════════════════════════════════════════════════════════════════
   13 · MESSAGES FROM THE GAME
   ══════════════════════════════════════════════════════════════════════════ */

/* Called by app.js while the tablet opens. Returns the line under the app's
   name in the launcher. */
function muOnOpen(m) {
  const cfg = m.music || {};
  MU.cfg = {
    mode: cfg.mode || 'auto',
    piped: cfg.piped || [],
    invidious: cfg.invidious || [],
    quality: cfg.quality || 'small',
    persist: cfg.persist !== false,
  };
  if (MU.audioMode === 'auto' && MU.cfg.mode !== 'auto') MU.audioMode = MU.cfg.mode;
  S.radios = m.radios || [];

  /* The tracks that ship with the resource are always DESCRIBED — they have to
     be, or a shipped file that is still in a playlist would draw as "Unknown".
     They are only ADDED to the library once, ever: a driver who threw one out
     should not find it back in there the next time they open the tablet. */
  (m.tracks || []).forEach(t => {
    const s = muPut({ id: t.src, t: t.t, a: t.a, len: t.s });
    if (s && t.art) s.grad = t.art;
    if (s && !MU.seeded) MU.lib.push(s.id);
  });
  if (!MU.seeded) { MU.seeded = true; muSaveSoon(); }

  if (!MU.wired) { muWire(); MU.wired = true; }

  $('muVol').value = S.vol;
  $('muVolVal').textContent = S.vol;
  muPaintBar();
  muLoadHome(false);
  return 'YouTube Music';
}

/* Everything the client sends about sound. Returns true when it handled the
   message, so app.js stops looking. */
function muNui(m) {
  if (m.a === 'mxPlay') { mplay(m); return true; }
  if (m.a === 'mxStop') { mstop(m.id); return true; }
  if (m.a === 'mxVol') { mvol(m.id, m.vol); return true; }
  if (m.a === 'mxSeek') { mseek(m.id, m.at, m.playing); return true; }
  if (m.a === 'mxTick') { mtick(m.s || []); return true; }
  if (m.a === 'mxAudioMode') { muSetAudioMode(m.mode); return true; }
  return false;
}

/* the equaliser on the playing row has to stop when the music does */
setInterval(() => {
  if (!S.open || S.app !== 'music') return;
  document.querySelectorAll('.vm-eq').forEach(e => e.classList.toggle('paused', !S.playing));
}, 500);

muLog('music.js ready');
