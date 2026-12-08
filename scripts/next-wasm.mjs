// Runs Next.js with the WebAssembly compiler instead of the native one.
// Needed on Windows PCs where Smart App Control blocks Next's native .node file.
// Usage: node scripts/next-wasm.mjs dev | build | start
import { spawn } from 'node:child_process';
import path from 'node:path';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
process.env.NEXT_TEST_WASM_DIR = path.dirname(require.resolve('@next/swc-wasm-nodejs/package.json'));
const [cmd = 'dev', ...rest] = process.argv.slice(2);
const args = [require.resolve('next/dist/bin/next'), cmd, ...rest];
if (cmd === 'dev' || cmd === 'build') args.push('--webpack');
spawn(process.execPath, args, { stdio: 'inherit' }).on('exit', (code) => process.exit(code ?? 0));
