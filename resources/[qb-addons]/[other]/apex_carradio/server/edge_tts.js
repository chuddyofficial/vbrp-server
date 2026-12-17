/*
  Apex Car Radio (VERA assistant) — Edge (Azure) neural TTS, IN-SCRIPT.
  ────────────────────────────────────────────────────────────
  Same engine as elevate_banking's clerk. Runs entirely inside
  this resource as a FiveM server script — NO sidecar, NO .bat,
  NO npm dependency. It speaks the Microsoft Edge "read aloud"
  websocket protocol using only Node built-ins (https + crypto),
  so realistic neural voices work out of the box, 100% free,
  no API key.

  Bridge to Lua (same resource):
    Lua  emits  'apex_carradio:edge:synth'  (reqId, text, voice, rate)
    JS   emits  'apex_carradio:edge:result' (reqId, base64Mp3 | false)
*/
'use strict';

// ⚠ FiveM loads EVERY server .js of a resource into ONE shared JS scope, so a
// top-level `const https` here and a `const https` in another file is a fatal
// "Identifier has already been declared" that kills the second file in silence
// (that is exactly how the STT bridge once stopped loading). Everything lives
// inside this IIFE so nothing of ours is ever declared at that shared level.
(() => {

const https = require('https');
const crypto = require('crypto');

const TRUSTED_TOKEN = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
const WSS_HOST = 'speech.platform.bing.com';
const WSS_PATH = '/consumer/speech/synthesize/readaloud/edge/v1?TrustedClientToken=' + TRUSTED_TOKEN;
const OUTPUT = 'audio-24khz-48kbitrate-mono-mp3';

const nowStr = () => new Date().toString();
const langOf = (voice) => {
    const m = /^([a-z]{2,3}-[A-Z]{2})/.exec(voice || '');
    return m ? m[1] : 'en-US';
};

// Microsoft gates the free endpoint with a rolling security token
// (Sec-MS-GEC): SHA-256 of a Windows FILETIME rounded to 5-minute steps
// concatenated with the trusted client token. Without it the socket just
// hangs (timeout). This mirrors what the Edge browser sends.
const GEC_VERSION = '1-143.0.3650.96';
function secMsGec() {
    const ticks = Math.floor(Date.now() / 1000) + 11644473600;
    const rounded = ticks - (ticks % 300);              // round down to 5 min
    const windowsTicks = rounded * 10000000;
    const str = `${windowsTicks}${TRUSTED_TOKEN}`;
    return crypto.createHash('sha256').update(str, 'ascii').digest('hex').toUpperCase();
}
const uuid = () => crypto.randomUUID().replace(/-/g, '');

// ── minimal client→server WebSocket frame (masked) ──
function encodeFrame(data, opcode) {
    const payload = Buffer.isBuffer(data) ? data : Buffer.from(String(data), 'utf8');
    const len = payload.length;
    let header;
    if (len < 126) {
        header = Buffer.alloc(2);
        header[1] = 0x80 | len;
    } else if (len < 65536) {
        header = Buffer.alloc(4);
        header[1] = 0x80 | 126;
        header.writeUInt16BE(len, 2);
    } else {
        header = Buffer.alloc(10);
        header[1] = 0x80 | 127;
        header.writeUInt32BE(Math.floor(len / 0x100000000), 2);
        header.writeUInt32BE(len >>> 0, 6);
    }
    header[0] = 0x80 | opcode;                 // FIN + opcode
    const mask = crypto.randomBytes(4);
    const masked = Buffer.alloc(len);
    for (let i = 0; i < len; i++) masked[i] = payload[i] ^ mask[i & 3];
    return Buffer.concat([header, mask, masked]);
}

// Synthesize `text` with `voice` (+ optional prosody `rate`, e.g. '+8%')
// → Promise<Buffer mp3>. A positive rate also shortens the silence the
// voice inserts between sentences.
function synth(text, voice, rate) {
    return new Promise((resolve, reject) => {
        voice = voice || 'en-US-JennyNeural';
        rate = rate || '+0%';
        const key = crypto.randomBytes(16).toString('base64');
        const path = WSS_PATH
            + '&Sec-MS-GEC=' + secMsGec()
            + '&Sec-MS-GEC-Version=' + GEC_VERSION
            + '&ConnectionId=' + uuid();
        const req = https.request({
            host: WSS_HOST, path, method: 'GET',
            headers: {
                'Connection': 'Upgrade',
                'Upgrade': 'websocket',
                'Sec-WebSocket-Version': '13',
                'Sec-WebSocket-Key': key,
                'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0',
            },
        });

        let settled = false;
        const done = (err, buf) => {
            if (settled) return;
            settled = true;
            try { req.destroy(); } catch (_) {}
            err ? reject(err) : resolve(buf);
        };
        const timer = setTimeout(() => done(new Error('edge tts timeout')), 15000);

        req.on('upgrade', (res, socket) => {
            const audio = [];
            let buf = Buffer.alloc(0);

            const send = (msg, opcode) => socket.write(encodeFrame(msg, opcode));

            // 1) config, 2) ssml
            const cfg =
                'X-Timestamp:' + nowStr() + '\r\n' +
                'Content-Type:application/json; charset=utf-8\r\n' +
                'Path:speech.config\r\n\r\n' +
                JSON.stringify({ context: { synthesis: { audio: {
                    metadataoptions: { sentenceBoundaryEnabled: 'false', wordBoundaryEnabled: 'false' },
                    outputFormat: OUTPUT } } } });
            send(cfg, 0x1);

            const lang = langOf(voice);
            const ssml =
                'X-RequestId:' + crypto.randomBytes(16).toString('hex') + '\r\n' +
                'Content-Type:application/ssml+xml\r\n' +
                'X-Timestamp:' + nowStr() + 'Z\r\n' +
                'Path:ssml\r\n\r\n' +
                `<speak version='1.0' xml:lang='${lang}'>` +
                `<voice name='${voice}'>` +
                `<prosody pitch='+0Hz' rate='${rate}' volume='+0%'>` +
                String(text).replace(/[<>&]/g, c => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;' }[c])) +
                `</prosody></voice></speak>`;
            send(ssml, 0x1);

            // ⚠ Only `Path:turn.end` means the sentence is COMPLETE. A socket
            // that closes early carries a truncated clip — and the caller
            // caches it per phrase+voice, so one bad connection made that
            // sentence cut off mid-word for the rest of the session.
            let complete = false;

            function handle(opcode, payload) {
                if (opcode === 0x8) { finish(); return; }                           // close
                if (opcode === 0x9) { send(payload, 0xA); return; }                 // ping → pong
                if (opcode === 0x2) {                                               // binary (audio)
                    if (payload.length < 2) return;
                    const hlen = payload.readUInt16BE(0);
                    const head = payload.slice(2, 2 + hlen).toString('utf8');
                    if (head.includes('Path:audio')) audio.push(payload.slice(2 + hlen));
                    return;
                }
                if (opcode === 0x1) {                                               // text
                    if (payload.toString('utf8').includes('Path:turn.end')) {
                        complete = true;
                        clearTimeout(timer);
                        finish();
                    }
                }
            }

            function finish() {
                clearTimeout(timer);
                if (complete) return done(null, Buffer.concat(audio));
                done(new Error('edge tts stream ended before turn.end (truncated)'));
            }

            function parse() {
                while (buf.length >= 2) {
                    const opcode = buf[0] & 0x0f;
                    let len = buf[1] & 0x7f;
                    let off = 2;
                    if (len === 126) { if (buf.length < 4) return; len = buf.readUInt16BE(2); off = 4; }
                    else if (len === 127) { if (buf.length < 10) return; len = Number(buf.readBigUInt64BE(2)); off = 10; }
                    if (buf.length < off + len) return;
                    const payload = buf.slice(off, off + len);
                    buf = buf.slice(off + len);
                    handle(opcode, payload);
                }
            }

            socket.on('data', (d) => { buf = Buffer.concat([buf, d]); parse(); });
            socket.on('error', (e) => done(e));
            socket.on('close', () => finish());
        });

        req.on('error', (e) => done(e));
        req.end();
    });
}

// ── FiveM bridge (only when running inside the server) ──
if (typeof on === 'function' && typeof emit === 'function') {
    on('apex_carradio:edge:synth', (reqId, text, voice, rate) => {
        synth(text, voice, rate)
            .then(buf => {
                // an empty buffer is not a voice: let the caller fall back to
                // subtitles instead of caching silence for that sentence
                if (!buf || buf.length < 256) return emit('apex_carradio:edge:result', reqId, false);
                emit('apex_carradio:edge:result', reqId, buf.toString('base64'));
            })
            .catch(() => emit('apex_carradio:edge:result', reqId, false));
    });
    if (typeof console !== 'undefined') console.log('[carradio] edge_tts in-script neural voice ready');
}

})();   // end of file-scope IIFE (shared JS scope across resource files)
