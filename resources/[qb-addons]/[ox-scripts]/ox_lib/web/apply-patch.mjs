/*
  Applier genérico de unified diff (formato git/bun patch).
  Uso: node apply-patch.mjs <ficheiro.patch> <pasta-do-pacote>

  Existe porque o campo "patchedDependencies" do package.json é do bun; com
  npm o patch tem de ser aplicado à mão depois do install. O patch-package
  não lê este formato.
*/
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const [, , patchPath, targetDir] = process.argv;
if (!patchPath || !targetDir) {
  console.error('uso: node apply-patch.mjs <patch> <pasta-alvo>');
  process.exit(1);
}

const patch = readFileSync(patchPath, 'utf8').split('\n');

/** @type {{file: string, hunks: {oldStart: number, lines: string[]}[]}[]} */
const files = [];
let cur = null;
let hunk = null;

for (const line of patch) {
  if (line.startsWith('+++ ')) {
    const file = line.slice(4).replace(/^b\//, '').trim();
    cur = { file, hunks: [] };
    files.push(cur);
    hunk = null;
  } else if (line.startsWith('--- ') || line.startsWith('diff ') || line.startsWith('index ')) {
    // cabeçalhos — ignorar
  } else if (line.startsWith('@@')) {
    const m = /@@ -(\d+)(?:,\d+)? \+\d+(?:,\d+)? @@/.exec(line);
    if (!m || !cur) continue;
    hunk = { oldStart: parseInt(m[1], 10), lines: [] };
    cur.hunks.push(hunk);
  } else if (hunk && (line.startsWith(' ') || line.startsWith('+') || line.startsWith('-') || line === '')) {
    hunk.lines.push(line);
  }
}

let applied = 0;
let failed = 0;

for (const f of files) {
  const target = join(targetDir, f.file);
  if (!existsSync(target)) {
    console.error(`  SKIP (não existe): ${f.file}`);
    failed++;
    continue;
  }

  const srcLines = readFileSync(target, 'utf8').split('\n');

  let ok = true;
  // aplicar de trás para a frente para os índices não deslizarem
  for (const h of [...f.hunks].reverse()) {
    const oldLines = h.lines.filter((l) => l.startsWith(' ') || l.startsWith('-')).map((l) => l.slice(1));
    const newLines = h.lines.filter((l) => l.startsWith(' ') || l.startsWith('+')).map((l) => l.slice(1));

    // procurar o bloco: primeiro na posição indicada, senão à deriva
    const matchesAt = (idx) => oldLines.every((l, i) => srcLines[idx + i] === l);

    let at = h.oldStart - 1;
    if (!matchesAt(at)) {
      at = -1;
      for (let i = 0; i <= srcLines.length - oldLines.length; i++) {
        if (matchesAt(i)) {
          at = i;
          break;
        }
      }
    }

    if (at < 0) {
      console.error(`  HUNK FALHOU em ${f.file} (linha ~${h.oldStart})`);
      ok = false;
      break;
    }

    srcLines.splice(at, oldLines.length, ...newLines);
  }

  if (ok) {
    writeFileSync(target, srcLines.join('\n'), 'utf8');
    console.log(`  ok: ${f.file}`);
    applied++;
  } else {
    failed++;
  }
}

console.log(`\n${applied} ficheiro(s) aplicados, ${failed} falha(s).`);
process.exit(failed > 0 ? 1 : 0);
