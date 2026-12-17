/*
  Apex Car Radio (VERA assistant) — GROQ Whisper upload, IN-SCRIPT (Node).
  ────────────────────────────────────────────────────────────
  FiveM's PerformHttpRequest mangles BINARY bodies (the webm/opus
  mic audio is full of NUL bytes), so the multipart upload to the
  Whisper endpoint runs here instead — Buffers all the way, exact
  like a browser would send it.

  Bridge to Lua (same resource, never networked):
    Lua  emits  'apex_carradio:stt:run'    (reqId, b64audio, key, language, model)
    JS   emits  'apex_carradio:stt:result' (reqId, ok, transcriptOrError)
*/
'use strict';

// ⚠ FiveM loads every server .js of a resource into ONE shared scope —
// edge_tts.js already declares `const https`, so redeclaring here threw
// "Identifier 'https' has already been declared" and this file never
// loaded (the in-game symptom: "STT bridge timed out"). Everything lives
// inside this IIFE so our identifiers never collide with other files.
(() => {

const https = require('https');

function transcribe(b64audio, key, language, model) {
    return new Promise((resolve, reject) => {
        let audio;
        try { audio = Buffer.from(String(b64audio), 'base64'); }
        catch (e) { return reject(new Error('bad audio payload')); }
        if (!audio || audio.length < 100) return reject(new Error('empty audio'));

        const boundary = 'apexb' + Math.floor(Math.random() * 1e9);
        const parts = [];
        const push = (s) => parts.push(Buffer.from(s, 'utf8'));
        push(`--${boundary}\r\nContent-Disposition: form-data; name="model"\r\n\r\n${model || 'whisper-large-v3-turbo'}\r\n`);
        // verbose_json → whisper also reports WHICH language was spoken,
        // which anchors the NPC's reply language (no more random switching)
        push(`--${boundary}\r\nContent-Disposition: form-data; name="response_format"\r\n\r\nverbose_json\r\n`);
        if (language && language !== 'auto') {
            push(`--${boundary}\r\nContent-Disposition: form-data; name="language"\r\n\r\n${language}\r\n`);
        }
        // ⚠ TEMPERATURE 0. Whisper's default sampling temperature lets it
        // "recover" from a passage it cannot hear by inventing one that
        // scans. On a car microphone with an engine running that is not a
        // rare edge case — it is most of the quiet moments. Greedy decoding
        // makes it far likelier to return nothing than to return fiction.
        // (The NUI also refuses to send anything under 350 ms or below the
        // silence floor, which is the other half of the same problem.)
        push(`--${boundary}\r\nContent-Disposition: form-data; name="temperature"\r\n\r\n0\r\n`);
        // a domain prompt: it biases the decoder towards the vocabulary this
        // assistant actually hears, so street names and app names come back
        // spelled as themselves instead of as the nearest common word
        push(`--${boundary}\r\nContent-Disposition: form-data; name="prompt"\r\n\r\n` +
             `Voice commands to a car assistant called Vera: navigate, route, take me home, fuel, petrol, charge, ` +
             `music, play, pause, skip, radio, volume, lock, unlock, engine, boot, trunk, ` +
             `bonnet, hood, windows, headlights on, headlights off, high beams, seatbelt, air conditioning, cabin temperature, ` +
             `park, camera, call, phone, message, text, answer, hang up, police, ambulance, mechanic, dispatch, ` +
             `traffic, weather, what time is it, tell me a joke. ` +
             `Comandos em português: leva-me a casa, toca música, liga as luzes, desliga as luzes, abre os vidros, ` +
             `tranca o carro, liga ao, manda uma mensagem, atende, desliga a chamada, que horas são, conta uma piada. ` +
             `Los Santos, Vinewood, Sandy Shores, Paleto Bay, Legion Square, Del Perro, Mirror Park, Vespucci.\r\n`);
        push(`--${boundary}\r\nContent-Disposition: form-data; name="file"; filename="a.webm"\r\nContent-Type: audio/webm\r\n\r\n`);
        parts.push(audio);
        push(`\r\n--${boundary}--\r\n`);
        const body = Buffer.concat(parts);

        const req = https.request({
            host: 'api.groq.com',
            path: '/openai/v1/audio/transcriptions',
            method: 'POST',
            headers: {
                'Content-Type': 'multipart/form-data; boundary=' + boundary,
                'Authorization': 'Bearer ' + key,
                'Content-Length': body.length,
            },
        }, (res) => {
            let buf = '';
            res.on('data', d => { buf += d; });
            res.on('end', () => {
                if (res.statusCode === 200) {
                    let text = buf.trim(), lang = null;
                    try {
                        const j = JSON.parse(buf);
                        text = String(j.text || '').trim();
                        lang = j.language ? String(j.language).toLowerCase() : null;
                    } catch (_) {}
                    resolve({ text, lang });
                }
                else {
                    // surface the API's own message — it names the real cause
                    // (blocked model, rate limit, bad audio…)
                    let msg = buf;
                    try { msg = JSON.parse(buf).error.message; } catch (_) {}
                    reject(new Error('HTTP ' + res.statusCode + ': ' + String(msg).slice(0, 160)));
                }
            });
        });
        req.setTimeout(20000, () => { req.destroy(new Error('timeout')); });
        req.on('error', (e) => reject(e));
        req.end(body);
    });
}

// ── FiveM bridge (only when running inside the server) ──
// The audio arrives CHUNKED (8 KB pieces): a single Lua→JS event carrying
// a 200 KB string can be dropped silently by the cross-runtime marshaller,
// which showed up in-game as "STT bridge timed out".
if (typeof on === 'function' && typeof emit === 'function') {
    const debugOn = () => {
        try { return GetConvar('apex_carradio_debug', 'false') === 'true'; } catch (_) { return false; }
    };

    const jobs = {};   // reqId → { key, language, model, total, parts[], got }

    const runJob = (reqId, j) => {
        const b64 = j.parts.join('');
        if (debugOn()) console.log(`[carradio] stt ${reqId}: assembled ${b64.length} b64 chars (${j.total} chunks)`);
        transcribe(b64, j.key, j.language, j.model)
            .then(r => {
                if (debugOn()) console.log(`[carradio] stt ${reqId} (${r.lang || '?'}): "${String(r.text).slice(0, 60)}"`);
                emit('apex_carradio:stt:result', reqId, true, r.text, r.lang);
            })
            .catch(err => {
                console.log(`[carradio] stt ${reqId} ERROR: ${String(err.message || err)}`);
                emit('apex_carradio:stt:result', reqId, false, String(err.message || err));
            });
    };

    on('apex_carradio:stt:begin', (reqId, key, language, model, total) => {
        jobs[reqId] = { key, language, model, total: Number(total) || 0, parts: [], got: 0 };
        setTimeout(() => { delete jobs[reqId]; }, 30000);   // never leak an abandoned job
    });

    on('apex_carradio:stt:chunk', (reqId, seq, part) => {
        const j = jobs[reqId];
        if (!j || typeof part !== 'string') return;
        const i = Number(seq) - 1;
        if (i < 0 || i >= j.total || j.parts[i] != null) return;
        j.parts[i] = part;
        j.got++;
        if (j.got >= j.total) {
            delete jobs[reqId];
            runJob(reqId, j);
        }
    });

    // liveness probe: Lua pings at boot, we answer — so the console can say
    // outright whether this file is loaded and events cross the boundary
    on('apex_carradio:stt:ping', () => emit('apex_carradio:stt:pong'));

    console.log('[carradio] stt bridge (binary-safe whisper upload) ready');
}

})();   // end of file-scope IIFE (shared JS scope across resource files)
