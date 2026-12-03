#!/usr/bin/env node
// KymMaths/scripts/sync-boards.mjs — Syncs canonical Byrne board engine & volume packs from
// ../visualisations/atlas into KymMaths/Resources/PatternedWorldBook/atlas/ and delegates
// teaching_kit AtlasRuntime vendoring to teaching_kit/scripts/vendor-atlas-runtime.mjs.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const SCRIPT_DIR = path.dirname(new URL(import.meta.url).pathname);
const REPO_ROOT = path.resolve(SCRIPT_DIR, '../..');
const ATLAS_ROOT = path.resolve(REPO_ROOT, '../visualisations/atlas');
const TEACHING_KIT_VENDOR = path.resolve(REPO_ROOT, '../teaching_kit/scripts/vendor-atlas-runtime.mjs');
const TARGET_ATLAS = path.join(REPO_ROOT, 'KymMaths/KymMaths/Resources/PatternedWorldBook/atlas');

const SKIP_BUNDLE_FILES = new Set(['checks.mjs', 'models.js']);

function copyFile(src, dst) {
  fs.mkdirSync(path.dirname(dst), { recursive: true });
  fs.copyFileSync(src, dst);
}

function syncRuntimeDir(srcDir, dstDir) {
  if (!fs.existsSync(srcDir)) return;
  fs.rmSync(dstDir, { recursive: true, force: true });
  fs.mkdirSync(dstDir, { recursive: true });
  for (const entry of fs.readdirSync(srcDir, { withFileTypes: true })) {
    if (entry.name.startsWith('.') || SKIP_BUNDLE_FILES.has(entry.name)) continue;
    const s = path.join(srcDir, entry.name);
    const d = path.join(dstDir, entry.name);
    if (entry.isDirectory()) syncRuntimeDir(s, d);
    else copyFile(s, d);
  }
}

for (const rel of ['engine/board.js', 'engine/board.css', 'engine/board_diagrams.js']) {
  copyFile(path.join(ATLAS_ROOT, rel), path.join(TARGET_ATLAS, rel));
}
syncRuntimeDir(path.join(ATLAS_ROOT, 'examples/maths/boards'), path.join(TARGET_ATLAS, 'examples/maths/boards'));
// Remove legacy prototype directory if present so the app bundle stays lean and canonical.
fs.rmSync(path.join(TARGET_ATLAS, 'examples/maths/ch01-board'), { recursive: true, force: true });

const manifestPath = path.join(TARGET_ATLAS, 'examples/maths/boards/manifest.json');
const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
console.log(`Synced ${manifest.boards.length} boards + board runtime into KymMaths PatternedWorldBook.`);

if (!process.argv.includes('--skip-teaching-kit') && fs.existsSync(TEACHING_KIT_VENDOR)) {
  execFileSync(process.execPath, [TEACHING_KIT_VENDOR], { stdio: 'inherit' });
}
