/* ============================================================
   Apex Vehicle Studio - .yft → .glb batch converter (worker)
   ------------------------------------------------------------
   The browser can't read the game's .yft, so the 3D viewer needs
   a .glb. This tool reads the vehicle .yft (and its .ytd) DIRECTLY
   (tools/rage.js - a small RAGE resource reader), writes the web
   .glb with every texture embedded into stream/models/vehicles/,
   extracts each paintable surface as a .png, and updates
   templates.json so the studio shows the real car with every
   surface selectable.

   Everything happens on this machine: no internet, no account, no
   quota, no OpenIV, no CodeWalker, no Blender. A .yft the reader
   cannot decode (a format it has never seen) is sent - once - to the
   hosted gtax.dev converter as a FALLBACK; that service allows
   3 conversions per IP per 24 h (10 with a free key), so it is
   never used for a file the reader can handle.

   Put your vehicle .yft files under  templates/  (any layout), then:
     Windows : double-click convert.bat
     Linux   : bash convert.sh
     any OS  : node convert.js
   Flags:
     --force              reconvert even if a .glb already exists
     --src <folder>       ALSO scan this folder (repeatable) - keep your
                          car packs anywhere on the PC. Folders listed in
                          tools/sources.txt are scanned on every run too.
     --no-api             never contact the hosted fallback (fully offline)
     --api <url>          a different / self-hosted fallback converter
   Env:
     V_DRAWABLE_TO_GLB_API_KEY   optional key for the hosted fallback
                                 (free at gtax.dev/api-keys → 10/day)
   ============================================================ */
'use strict';
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const Rage = require('./rage.js');

const TOOLS_DIR = __dirname;
const RESOURCE_ROOT = path.resolve(TOOLS_DIR, '..');
const STREAM_DIR = path.join(RESOURCE_ROOT, 'stream');
const MODELS_DIR = path.join(STREAM_DIR, 'models', 'vehicles');   // .glb/.png OUTPUT (NUI assets, not GTA-streamed)
// Source .yft live OUTSIDE stream/ so FiveM does NOT replicate them.
const SOURCE_DIR = path.join(RESOURCE_ROOT, 'templates');
const TEMPLATES_JSON = path.join(RESOURCE_ROOT, 'templates.json');

const args = process.argv.slice(2);
const FORCE = args.includes('--force');
const NO_API = args.includes('--no-api');
function argVal(flag) { const i = args.indexOf(flag); return (i !== -1 && args[i + 1]) ? args[i + 1] : null; }
function argVals(flag) {
    const out = [];
    for (let i = 0; i < args.length; i++) { if (args[i] === flag && args[i + 1]) { out.push(args[i + 1]); } }
    return out;
}
const API_BASE = (argVal('--api') || process.env.V_DRAWABLE_API || 'https://public-drawable-to-glb.gtax.dev').replace(/\/+$/, '');
const API_KEY = process.env.V_DRAWABLE_TO_GLB_API_KEY || '';

/* Extra source folders: --src flags plus tools/sources.txt. Missing
   folders are reported, not fatal - a listed drive may be unplugged. */
function extraSources() {
    const out = argVals('--src');
    const listFile = path.join(TOOLS_DIR, 'sources.txt');
    if (fs.existsSync(listFile)) {
        for (let line of fs.readFileSync(listFile, 'utf8').split(/\r?\n/)) {
            line = line.trim();
            if (line && !line.startsWith('#')) { out.push(line); }
        }
    }
    const seen = new Set();
    return out.filter(p => {
        const key = path.resolve(p).toLowerCase();
        if (seen.has(key)) { return false; }
        seen.add(key);
        if (!fs.existsSync(p)) { console.log('SKIP (source folder not found):', p); return false; }
        return true;
    });
}

/* ── curl (only for the hosted fallback) ────────────────────── */
function findCurl() {
    const win = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'curl.exe');
    if (process.platform === 'win32' && fs.existsSync(win)) { return win; }
    return 'curl';
}

/* ── discovery ──────────────────────────────────────────────── */
// Skip the "_hi" high-detail LOD twin - the base .yft is the model.
//
// Pushes { file, hasYtd }. hasYtd is a HINT, not a gate:
//
// ⚠ This used to REQUIRE a sibling .ytd and silently drop every .yft
// without one. A car whose liveries are embedded in the .yft itself has
// no separate .ytd, so it never entered the catalog and never appeared
// in templates.json - and the studio, finding no entry for it, matched
// a DIFFERENT vehicle's template. That is the "wrong template, no error
// anywhere" bug: the car was discarded here, four steps upstream of
// where it was noticed.
//
// It also broke case-sensitively. fs.existsSync('adder.ytd') matches
// 'Adder.ytd' on NTFS and does not on ext4, so on Linux a perfectly
// normal car could vanish too - the same trap findSiblingYtd() below
// was already fixed for.
function walk(dir, out) {
    if (!fs.existsSync(dir)) { return; }
    let names;
    try { names = fs.readdirSync(dir); } catch (e) { return; }
    // One case-insensitive index of the folder, so sibling lookups
    // resolve the same way on Windows and Linux.
    const lower = new Set(names.map(n => n.toLowerCase()));
    for (const name of names) {
        const full = path.join(dir, name);
        let st; try { st = fs.statSync(full); } catch (e) { continue; }
        if (st.isDirectory()) { walk(full, out); continue; }
        if (!/\.yft$/i.test(name) || /_hi\.yft$/i.test(name)) { continue; }
        const base = name.replace(/\.yft$/i, '').toLowerCase();
        const hasYtd = lower.has(base + '.ytd')
            || lower.has(base + '+hi.ytd')
            || lower.has(base + '_hi.ytd');
        out.push({ file: full, hasYtd: hasYtd });
    }
}
function pretty(base) {
    return base.replace(/[_-]+/g, ' ').replace(/\b\w/g, c => c.toUpperCase()).trim();
}

/* ── templates.json ─────────────────────────────────────────── */
function loadTemplates() {
    try { const d = JSON.parse(fs.readFileSync(TEMPLATES_JSON, 'utf8')); return Array.isArray(d.templates) ? d.templates : []; }
    catch (e) { return []; }
}
function saveTemplates(list) {
    fs.writeFileSync(TEMPLATES_JSON, JSON.stringify({
        _comment: 'Auto-updated by tools/convert.js. The NUI fetches this directly. Safe to edit by hand.',
        templates: list
    }, null, 2) + '\n', 'utf8');
}
function upsert(list, entry) {
    const i = list.findIndex(t => t && t.id === entry.id);
    if (i === -1) { list.push(entry); } else { list[i] = Object.assign({}, list[i], entry); }
}

/* ── glb helpers ────────────────────────────────────────────── */
function isGlb(p) {
    try { const fd = fs.openSync(p, 'r'); const b = Buffer.alloc(4); fs.readSync(fd, b, 0, 4, 0); fs.closeSync(fd); return b.toString('ascii') === 'glTF'; }
    catch (e) { return false; }
}
function pngSize(buf) {
    if (buf && buf.length > 24 && buf[0] === 0x89 && buf.toString('ascii', 1, 4) === 'PNG') {
        return { w: buf.readUInt32BE(16), h: buf.readUInt32BE(20) };
    }
    return null;
}
// Pull EVERY embedded image out of a .glb WITH its real GTA texture name
// (json.images[i].name - e.g. 'box', 'zwart', 'reclame'). A vehicle has
// several paintable surfaces; each becomes a selectable texture in the
// studio, applied only to the meshes that use it and exported under its
// real name. Sorted largest-first so the main paint surface is the default.
// Works on the .glb this tool writes AND on one the hosted fallback returned.
function pretty2(s) { return String(s).replace(/[_-]+/g, ' ').replace(/\b\w/g, c => c.toUpperCase()).trim(); }

// The livery/sign slot: the surface people actually came here to paint.
const isLivery = n => /(_sign_?\d+$|sign_1|livery)/i.test(String(n || ''));

/*  Surfaces worth offering, used ONLY by the .ytd path.

    A .glb carries just the textures the shaders sample for visible meshes, so
    that path needs no filter. A .ytd is the whole dictionary: normal maps,
    specular maps, dirt masks and the shared stock textures a police car drags
    in. Offering 41 "paintable surfaces" when 2 of them are the livery is
    noise, so the obvious non-colour maps are dropped by name.

    Conservative on purpose. A livery is NEVER dropped, and if the filter would
    leave nothing the unfiltered list is used instead: showing too much beats
    showing an empty car. */
function paintableOnly(list) {
    const junk = /(_n|_nm|_nrm|_nrml|_normal|_s|_spec|_sp)$|^blank|^normal|^spec_|^nodirt$|^env$|^emis$|dirt$/i;
    const kept = list.filter(t => isLivery(t.name) || !junk.test(String(t.name || '')));
    return kept.length ? kept : list;
}
function extractAllImages(buf) {
    if (!buf || buf.length < 20 || buf.toString('ascii', 0, 4) !== 'glTF') { return []; }
    let off = 12, json = null, bin = null;
    while (off + 8 <= buf.length) {
        const clen = buf.readUInt32LE(off);
        const ctype = buf.readUInt32LE(off + 4);
        const start = off + 8;
        if (ctype === 0x4E4F534A) { try { json = JSON.parse(buf.toString('utf8', start, start + clen)); } catch (e) { return []; } }
        else if (ctype === 0x004E4942) { bin = buf.slice(start, start + clen); }
        off = start + clen;
    }
    if (!json || !bin || !Array.isArray(json.images)) { return []; }
    const out = [];
    json.images.forEach((img, i) => {
        if (!img || img.bufferView === undefined) { return; }
        const bv = json.bufferViews[img.bufferView];
        if (!bv) { return; }
        const data = bin.slice(bv.byteOffset || 0, (bv.byteOffset || 0) + bv.byteLength);
        const dim = pngSize(data) || { w: 0, h: 0 };
        out.push({ name: (img.name || ('tex_' + i)), data: data, w: dim.w, h: dim.h });
    });
    // Liveries (the police "sign_1" / livery slot) first - that's the one
    // people actually want to paint - then everything else by size.
    out.sort((a, b) => {
        const la = isLivery(a.name) ? 1 : 0, lb = isLivery(b.name) ? 1 : 0;
        if (la !== lb) { return lb - la; }
        return (b.w * b.h) - (a.w * a.h);
    });
    return out;
}

// The vehicle's paint textures usually live in a SEPARATE .ytd next to
// the .yft: <model>.ytd / <model>+hi.ytd / <model>_hi.ytd.
function findSiblingYtd(yft, model) {
    const dir = path.dirname(yft);

    // ⚠ CROSS-PLATFORM. This used to build 'adder.ytd' from a lowercased
    // model name and test existsSync. On Windows that matches 'Adder.ytd'
    // because NTFS is case-insensitive; on Linux it does not, and the
    // caller reads null as "this vehicle has no texture" - so the car
    // converts BLANK, silently, on Linux only.
    // Read the directory once and return the name AS IT IS ON DISK, so
    // the path resolves on either filesystem. Ranking by `wanted` keeps
    // the plain .ytd ahead of the +hi/_hi variants.
    const real = path.basename(yft, path.extname(yft));
    const suffixes = ['.ytd', '+hi.ytd', '_hi.ytd'];
    const wanted = [];
    for (const stem of (real.toLowerCase() === model.toLowerCase() ? [real] : [real, model])) {
        for (const s of suffixes) { wanted.push((stem + s).toLowerCase()); }
    }

    let entries;
    try { entries = fs.readdirSync(dir); } catch (e) { return null; }

    let best = null, bestRank = Infinity;
    for (const name of entries) {
        const rank = wanted.indexOf(name.toLowerCase());
        if (rank >= 0 && rank < bestRank) { best = name; bestRank = rank; }
    }
    return best ? path.join(dir, best) : null;
}

/* ── LOCAL conversion (the normal path) ─────────────────────── */

// .yft (+ .ytd) → .glb with every referenced texture embedded, exactly
// the shape the hosted converter produced: root node "skel" uprighted
// Z-up→Y-up, one node per geometry, material named after the GTA
// texture the shader samples (livery sheet first), "__default" when
// that texture is nowhere to be found.
function localVehicle(yft, ytd, outGlb) {
    const notes = [];
    const { rsc, drawables } = Rage.readYft(fs.readFileSync(yft));
    const d = drawables[0];
    // Texture pool: the .yft's own embedded dictionary first (that is what
    // the game samples first), then the sibling .ytd.
    const pool = new Map();
    const add = (set, label) => {
        set.textures.forEach(t => { const k = t.name.toLowerCase(); if (!pool.has(k)) { pool.set(k, t); } });
        set.errors.forEach(e => notes.push(label + ': ' + e));
    };
    if (d.shaderErrors.length) { d.shaderErrors.forEach(e => notes.push('shaders: ' + e)); }
    if (d.embedded.length) { add(Rage.decodeAll(rsc, d.embedded), 'embedded'); }
    if (ytd) {
        try { add(Rage.ytdTextures(fs.readFileSync(ytd)), path.basename(ytd)); }
        catch (e) { notes.push(path.basename(ytd) + ': ' + e.message); }
    }
    const lookup = n => pool.get(String(n).toLowerCase()) || null;
    const r = Rage.drawableToMeshes(d, lookup, { prefix: 'skel' });
    if (!r.meshes.length) { throw new Error('the fragment has no geometry'); }
    const glb = Rage.buildGlb(r.meshes, { name: 'skel', rotateZupToYup: true });
    fs.writeFileSync(outGlb, glb);
    if (!isGlb(outGlb)) { throw new Error('written file is not a valid glb'); }
    let vertices = 0;
    r.meshes.forEach(m => { vertices += m.positions.length / 3; });
    const used = new Set(r.meshes.map(m => typeof m.material === 'string' ? null : m.material.name).filter(Boolean));
    return { meshes: r.meshes.length, vertices, textures: used.size, pool: pool.size, notes };
}

/* ── HOSTED fallback (gtax.dev, rare) ───────────────────────── */

function readErrorBody(p) {
    try {
        if (!fs.existsSync(p)) { return ''; }
        const raw = fs.readFileSync(p, 'utf8').slice(0, 4000).trim();
        if (!raw) { return ''; }
        try {
            const j = JSON.parse(raw);
            const pick = j.detail || j.message || j.error || j.reason;
            if (typeof pick === 'string') { return pick; }
            if (Array.isArray(pick)) { return pick.map(e => (e && (e.msg || e.type)) || JSON.stringify(e)).join('; '); }
            return JSON.stringify(j).slice(0, 400);
        } catch (e) { return raw.replace(/\s+/g, ' ').slice(0, 400); }
    } catch (e) { return ''; }
}

let curlPath = null;
function apiConvert(yft, ytd, outGlb, name) {
    if (!curlPath) {
        curlPath = findCurl();
        const ver = spawnSync(curlPath, ['--version'], { encoding: 'utf8' });
        if (ver.error) { return { ok: false, code: 'curl-missing', body: 'curl is not installed (it ships with Windows 10+/11 and Linux)' }; }
    }
    const a = ['-sS', '-o', outGlb, '-w', '%{http_code}',
        '-F', 'yft=@' + yft, '-F', 'name=' + name, '-F', 'lod=high'];
    if (ytd) { a.push('-F', 'ytd=@' + ytd); }
    if (API_KEY) { a.push('-H', 'Authorization: Bearer ' + API_KEY); }
    a.push(API_BASE + '/convert/yft-to-glb');
    const r = spawnSync(curlPath, a, { encoding: 'utf8', maxBuffer: 128 * 1024 * 1024 });
    if (r.error) { return { ok: false, code: 'curl-missing', body: r.error.message }; }
    const code = (r.stdout || '').trim();
    if (code === '200' && isGlb(outGlb)) { return { ok: true, code }; }
    // ⚠ READ the error body BEFORE deleting it: curl wrote the API's
    // response to the output path, and that file IS the explanation.
    const body = readErrorBody(outGlb) || (r.stderr || '').trim();
    try { if (fs.existsSync(outGlb) && !isGlb(outGlb)) { fs.unlinkSync(outGlb); } } catch (e) { /* ignore */ }
    return { ok: false, code, body };
}

// The hosted service meters conversions PER DAY (3 per IP without a
// key). A 429 therefore means "no more today" - retrying in a few
// seconds cannot help, and every later request would fail the same
// way, so one 429 switches the fallback off for the rest of the run.
let quotaExhausted = false;
// ⚠ Same reasoning for 503. gtax.dev is one small shared box: when it
// is saturated it answers "busy" to EVERYONE, for minutes at a time.
// An older build of this tool sent every car to the API and, on 503,
// slept and retried the same file forever - so a 15-car batch printed
// "[busy, retry in 120s]" and never finished. It is a queue on someone
// else's server, not something this machine can wait out. One file that
// exhausts its retries on 503 therefore switches the fallback off for
// the rest of the run, exactly like a 429: the remaining cars are
// reported as not converted instead of hanging the batch.
let serviceBusy = false;
let apiCalls = 0;
function isTransient(code) {
    if (!code) { return true; }
    if (code === '000') { return true; }
    return /^5\d\d$/.test(String(code));
}
function why(r) {
    const head = 'http ' + (r.code || '?');
    return r.body ? (head + ' - ' + r.body) : head;
}
function sleep(ms) { return new Promise(r => setTimeout(r, ms)); }
async function apiVehicle(yft, ytd, outGlb, name) {
    if (NO_API) { return { ok: false, skipped: 'hosted fallback disabled (--no-api)' }; }
    if (quotaExhausted) { return { ok: false, skipped: 'hosted fallback quota already exhausted today' }; }
    if (serviceBusy) { return { ok: false, skipped: 'hosted fallback is overloaded right now (http 503)' }; }
    apiCalls++;
    let r = apiConvert(yft, ytd, outGlb, name);
    for (let attempt = 0; attempt < 2 && !r.ok && isTransient(r.code); attempt++) {
        await sleep(1500);
        apiCalls++;
        r = apiConvert(yft, ytd, outGlb, name);
    }
    if (!r.ok && r.code === '429') { quotaExhausted = true; }
    if (!r.ok && r.code === '503') { serviceBusy = true; }
    return r;
}

function relPath(p) { return path.relative(RESOURCE_ROOT, p).split(path.sep).join('/'); }

/* ── main ───────────────────────────────────────────────────── */
async function main() {
    console.log('Apex Vehicle Studio - .yft -> .glb converter (local, no internet needed)\n');

    const yfts = [];
    walk(SOURCE_DIR, yfts);
    for (const dir of extraSources()) {
        console.log('Source:', dir);
        walk(dir, yfts);
    }
    const embedded = yfts.filter(v => !v.hasYtd).length;
    console.log('Found :', yfts.length, 'vehicle .yft file(s)');
    if (embedded) {
        console.log('       ' + embedded + ' with no sibling .ytd - their textures are embedded in the');
        console.log('       .yft. These are converted too (older builds skipped them silently,');
        console.log('       which is what made the studio pick the wrong template).');
    }
    console.log('');
    if (!yfts.length) {
        console.log('Nothing to convert. Put your vehicle .yft files under templates/ (e.g. templates/adder.yft),');
        console.log('or point at any folder:  node convert.js --src "C:\\path\\to\\your\\cars"');
        console.log('(or list that folder in tools/sources.txt so a plain double-click finds it)');
        return;
    }

    fs.mkdirSync(MODELS_DIR, { recursive: true });
    const templates = loadTemplates();
    let ok = 0, skip = 0, fail = 0;
    const seen = new Set();
    const failures = [];

    for (const found of yfts) {
        const yft = found.file;
        const model = path.basename(yft, path.extname(yft)).toLowerCase();   // adder, faggio2…
        if (seen.has(model)) { continue; }
        seen.add(model);

        const outGlb = path.join(MODELS_DIR, model + '.glb');
        const relGlb = relPath(outGlb);
        // Remember the vehicle's SOURCE folder (the addon it came from) so the
        // plug-and-play export can bundle the original .yft/.ytd/.meta files.
        const vehDir = path.basename(path.dirname(yft)).toLowerCase() === 'stream'
            ? path.dirname(path.dirname(yft)) : path.dirname(yft);
        const meta = { id: 'veh_' + model, name: pretty(model), model: model, class: 'vehicle', src: relPath(vehDir) };

        // Extract EVERY paintable surface from the glb (real GTA names).
        function buildTexs() {
            const texs = [];
            try {
                extractAllImages(fs.readFileSync(outGlb)).forEach((im, i) => {
                    const letter = i < 26 ? String.fromCharCode(97 + i) : ('t' + i);
                    const safe = im.name.replace(/[^a-z0-9_\-]+/gi, '_').toLowerCase();
                    const pngPath = path.join(MODELS_DIR, model + '__' + safe + '.png');
                    fs.writeFileSync(pngPath, im.data);
                    texs.push({ id: letter, txn: im.name, png: relPath(pngPath), w: im.w, h: im.h, label: pretty2(im.name) });
                });
            } catch (e) { /* no textures - the canvas just starts blank */ }
            return texs;
        }
        /*  Every paintable surface of a .ytd, read WITHOUT the model.

            This is the escrow case. A pack author can protect the .yft and
            leave the .ytd readable, which is exactly what people mean when
            they say "but I can edit this car's livery in OpenIV": a livery is
            a TEXTURE. The model is only needed for the 3D panel, and the
            studio already has a first-class state for a template with no mesh
            (viewer.js falls back to the flat preview; editing and export are
            unaffected).

            So an unreadable .yft next to a readable .ytd is not a dead end.
            It costs the 3D car and nothing else. */
        function buildTexsFromYtd(ytdPath) {
            const texs = [];
            const r = Rage.ytdTextures(fs.readFileSync(ytdPath));   // { textures, errors }
            const all = (r.textures || []).slice();
            const total = all.length;
            // Same order as the .glb path: livery first, then biggest first.
            const list = paintableOnly(all).sort((a, b) => {
                const la = isLivery(a.name) ? 1 : 0, lb = isLivery(b.name) ? 1 : 0;
                if (la !== lb) { return lb - la; }
                return (b.w * b.h) - (a.w * a.h);
            });
            list.forEach((im, i) => {
                const letter = i < 26 ? String.fromCharCode(97 + i) : ('t' + i);
                const safe = im.name.replace(/[^a-z0-9_\-]+/gi, '_').toLowerCase();
                const pngPath = path.join(MODELS_DIR, model + '__' + safe + '.png');
                fs.writeFileSync(pngPath, im.png);
                texs.push({ id: letter, txn: im.name, png: relPath(pngPath), w: im.w, h: im.h, label: pretty2(im.name) });
            });
            return { texs: texs, errors: r.errors || [], hidden: total - list.length };
        }

        /*  @param glb  '' for a texture-only template (no 3D model)

            `noMesh` is not the same as "no glb yet". The studio shows a yellow
            NEEDS .GLB badge and dims the card for a vehicle that has not been
            converted, which is right: run the converter and it gets a mesh. A
            car whose .yft is encrypted can NEVER get one, so the same badge
            reads as a broken import. The flag lets the studio tell them
            apart. */
        function register(texs, glb) {
            const entry = Object.assign({
                glb: glb === undefined ? relGlb : glb, textures: texs, txd: model,
                txn: (texs[0] && texs[0].txn) || model
            }, meta);
            if (entry.glb === '') { entry.noMesh = true; }
            upsert(templates, entry);
        }

        // Accessory-part .yft (spoilers, skirts, cages…) share the main
        // car's txd and carry no paintable surface of their own. They used
        // to be excluded by "has no sibling .ytd", which threw out real
        // cars along with them. Decide it from the CONVERTED result
        // instead - zero surfaces and no .ytd really is a part - and say
        // so out loud, because a silent drop is the original bug.
        function keep(texs) {
            if (found.hasYtd || texs.length > 0) { return true; }
            console.log('SKIP (no paintable surface): ' + model + '.yft - accessory part, not a body');
            return false;
        }

        if (!FORCE && fs.existsSync(outGlb) && isGlb(outGlb)) {
            const texs = buildTexs();
            if (keep(texs)) {
                console.log('SKIP (exists):', relGlb, '(' + texs.length + ' surface(s))');
                register(texs);
            }
            skip++;
            continue;
        }

        const ytd = findSiblingYtd(yft, model);
        // No sibling .ytd is NOT the same as "blank": the textures may be
        // embedded in the .yft, which the reader handles just as well.
        process.stdout.write('CONVERT ' + model + '.yft '
            + (ytd ? '(+ ' + path.basename(ytd) + ') ' : '(no .ytd - reading embedded textures) ') + '… ');
        let converted = false;
        let unreadable = '';          // why the .yft could not be read, if it could not
        try {
            const r = localVehicle(yft, ytd, outGlb);
            converted = true;
            console.log('OK (' + r.meshes + ' meshes, ' + r.vertices + ' vertices, ' + r.textures + ' textured surface(s))');
            r.notes.forEach(n => console.log('        note: ' + n));
        } catch (e) {
            console.log('local reader failed (' + e.message + ')');
            process.stdout.write('        via hosted fallback … ');
            // An escrow-encrypted file is unreadable for the hosted service
            // too - don't spend one of the day's three requests on it.
            const r = /FXAP/.test(e.message)
                ? { ok: false, skipped: 'encrypted files cannot be converted anywhere' }
                : await apiVehicle(yft, ytd, outGlb, model);
            if (r.ok) { converted = true; console.log('OK'); }
            else if (r.skipped) { console.log('SKIPPED (' + r.skipped + ')'); unreadable = e.message + '; ' + r.skipped; }
            else { console.log('FAILED (' + why(r) + ')'); unreadable = e.message + '; hosted fallback: ' + why(r); }
        }

        /*  The model could not be read. If its textures CAN be, the car is
            still usable: register it without a mesh instead of throwing the
            whole vehicle away because one of its two files is protected. */
        if (!converted) {
            if (ytd) {
                let t = null;
                try { t = buildTexsFromYtd(ytd); }
                catch (e2) { t = null; unreadable += '; ' + path.basename(ytd) + ': ' + e2.message; }
                if (t && t.texs.length) {
                    register(t.texs, '');
                    t.errors.forEach(n => console.log('        note: ' + n));
                    console.log('     -> no 3D model (its .yft is unreadable), but '
                        + t.texs.length + ' paintable surface(s) from ' + path.basename(ytd)
                        + (t.hidden ? ' (' + t.hidden + ' normal/spec map(s) hidden)' : '')
                        + ': ' + t.texs.map(x => x.txn).join(', '));
                    console.log('        The car IS in the Templates tab and fully paintable.');
                    console.log('        Only the 3D preview panel is missing. Nothing else to do.');
                    ok++;
                    continue;
                }
            }
            /* No readable textures either. For an accessory part (spoiler,
               bullbar, skirts) that is normal and not worth alarming about:
               those have no .ytd of their own by design. */
            failures.push({
                item: model,
                reason: unreadable + (ytd ? '' : '; no readable .ytd next to it'
                    + ' (accessory parts have none, which is normal)'),
            });
            fail++;
            continue;
        }
        const texs = buildTexs();
        if (!keep(texs)) { skip++; continue; }
        register(texs);
        console.log('     -> ' + relGlb + '  (' + texs.length + ' surface(s): ' + texs.map(t => t.txn).join(', ') + ')');
        ok++;
    }

    saveTemplates(templates);
    console.log('\nDone - ' + ok + ' converted, ' + skip + ' skipped, ' + fail + ' failed. Catalog: templates.json');

    console.log('\nWritten on THIS machine:');
    console.log('   ' + TEMPLATES_JSON);
    console.log('   ' + MODELS_DIR + path.sep + '*.glb / *.png');
    console.log('\nIf the game server is a DIFFERENT machine (e.g. a Linux VPS and this is');
    console.log('your Windows PC), upload BOTH of those to the server copy of apex_vehicles,');
    console.log('keeping the same folder layout - otherwise the studio there sees no change:');
    console.log('   <server>/resources/.../apex_vehicles/templates.json');
    console.log('   <server>/resources/.../apex_vehicles/stream/models/vehicles/...');
    console.log('\nThen, in the server console:  restart apex_vehicles');
    console.log('and open the studio.');

    if (failures.length) {
        console.log('\nNot everything converted:');
        for (const f of failures) { console.log('  · ' + f.item + ' - ' + f.reason); }
        console.log('\nWhat the reasons mean:');
        console.log('  · "escrow-encrypted (FXAP)" → that .yft is the protected copy from an escrowed');
        console.log('                       pack. Only the game can decrypt it, so nothing reads it');
        console.log('                       outside the game, not even OpenIV. If the car also has a');
        console.log('                       READABLE .ytd, it was added ANYWAY, without the 3D model');
        console.log('                       (look above for the line that says so). An accessory part');
        console.log('                       (spoiler, bullbar, skirts) has no .ytd of its own, so');
        console.log('                       there is nothing to recover and nothing is lost.');
        console.log('  · "not an RSC7 …" / "bad pointer" / "runs past" → the file is damaged or not a');
        console.log('                       GTA V (legacy) resource. Re-export it from OpenIV/CodeWalker.');
        if (quotaExhausted) {
            console.log('  · "http 429"       → the hosted fallback allows 3 conversions per IP per 24 h');
            console.log('                       (10 with a free key from https://gtax.dev/api-keys, set as');
            console.log('                       V_DRAWABLE_TO_GLB_API_KEY). It is only used for files the local');
            console.log('                       reader could not decode. Re-run tomorrow: only the vehicles');
            console.log('                       still missing a .glb are sent.');
        }
        if (serviceBusy || failures.some(f => /http 503|overloaded/.test(f.reason))) {
            console.log('  · "http 503"       → the hosted fallback is a small shared server and is busy for');
            console.log('                       everyone right now. It is NOT your PC or your connection, and');
            console.log('                       waiting does not help - it is only ever used for a .yft the');
            console.log('                       local reader could not decode, so re-run later and only those');
            console.log('                       files are sent. Run with --no-api to skip it entirely.');
        }
        if (failures.some(f => /http 422|http 400/.test(f.reason))) {
            console.log('  · "http 422/400"   → the hosted service could not process that file either.');
        }
        if (failures.some(f => /http 000/.test(f.reason))) {
            console.log('  · "http 000"       → the connection dropped mid-upload. Re-run.');
        }
    }
    if (apiCalls) {
        console.log('\nHosted fallback used: ' + apiCalls + ' request' + (apiCalls === 1 ? '' : 's') + ' (' + API_BASE + ').');
    }
}

main().catch(e => { console.error('\nFAILED: ' + (e && e.stack || e)); process.exit(1); });
