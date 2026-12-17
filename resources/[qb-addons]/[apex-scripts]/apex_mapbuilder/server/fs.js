/*
    Apex Map Builder v3 · filesystem bridge (server, Node.js runtime)

    WHY THIS FILE EXISTS. Every way the Lua runtime has of making a folder is
    broken on some host:
      · os.createdir SIGSEGVs FXServer on Linux whenever the folder does not
        already exist (autopsy in server/main.lua, above makeDirs);
      · os.execute("mkdir ...") is neutered on several artifacts and blocked
        outright by game-panel hosts that forbid child processes;
      · SaveResourceFile cannot create a directory at all, and its return
        value has been caught lying in both directions.
    The server-side JavaScript runtime is a plain Node.js embed — the same
    one txAdmin itself runs on, so it is present on effectively every server
    — and its `fs` module talks to libuv directly: no CitizenFX VFS, no
    resource mounter, no child process. A mkdir here is a mkdir.

    main.lua calls these through exports[<this resource>]:Fs*(...) and NEVER
    trusts the return value alone: every folder and every write is proven by
    reading real bytes back, the same rule the rest of the store follows.

    Paths are ABSOLUTE and built by main.lua from GetResourcePath with a
    conservative charset (never from player input); this file adds a second
    fence and refuses anything that is not absolute or that walks upwards.
*/

'use strict';

const fs = require('fs');
const path = require('path');

const TAG = '^5[mapbuilder]^7';

/** Absolute, normalised, no `..` segments. Returns null for anything else. */
function safeAbs(p) {
    if (typeof p !== 'string' || p.length === 0 || p.length > 1024) return null;
    if (p.indexOf('\0') !== -1) return null;
    if (!path.isAbsolute(p)) return null;
    const norm = path.normalize(p);
    if (norm.split(/[\\/]/).some(function (seg) { return seg === '..'; })) return null;
    return norm;
}

/** Liveness probe: main.lua asks once and remembers the answer. */
exports('FsPing', function () {
    return 'ok';
});

/** mkdir -p. True only when the directory verifiably exists afterwards. */
exports('FsMkdir', function (p) {
    const abs = safeAbs(p);
    if (!abs) return false;
    try {
        fs.mkdirSync(abs, { recursive: true });
        return fs.statSync(abs).isDirectory();
    } catch (e) {
        return false;
    }
});

/** 'dir' | 'file' | '' (missing or unreadable). */
exports('FsExists', function (p) {
    const abs = safeAbs(p);
    if (!abs) return '';
    try {
        const st = fs.statSync(abs);
        if (st.isDirectory()) return 'dir';
        if (st.isFile()) return 'file';
        return '';
    } catch (e) {
        return '';
    }
});

/** Writes text (UTF-8). True when the bytes landed AND read back identical. */
exports('FsWrite', function (p, body) {
    const abs = safeAbs(p);
    if (!abs) return false;
    const text = typeof body === 'string' ? body : String(body == null ? '' : body);
    try {
        fs.writeFileSync(abs, text, 'utf8');
        return fs.readFileSync(abs, 'utf8') === text;
    } catch (e) {
        return false;
    }
});

/** File contents as text, or null. */
exports('FsRead', function (p) {
    const abs = safeAbs(p);
    if (!abs) return null;
    try {
        return fs.readFileSync(abs, 'utf8');
    } catch (e) {
        return null;
    }
});

/** Removes one FILE (never a directory). True when it is gone afterwards. */
exports('FsUnlink', function (p) {
    const abs = safeAbs(p);
    if (!abs) return false;
    try {
        const st = fs.statSync(abs);
        if (!st.isFile()) return false;
        fs.unlinkSync(abs);
    } catch (e) {
        // ENOENT counts as gone; anything else falls through to the check.
    }
    try { fs.statSync(abs); return false; } catch (e) { return true; }
});

/** Names inside a directory (files and folders), or null when unreadable. */
exports('FsList', function (p) {
    const abs = safeAbs(p);
    if (!abs) return null;
    try {
        return fs.readdirSync(abs).slice(0, 5000);
    } catch (e) {
        return null;
    }
});

on('onResourceStart', function (res) {
    if (res !== GetCurrentResourceName()) return;
    console.log(TAG + ' filesystem bridge up (node ' + process.version + ')');
});
