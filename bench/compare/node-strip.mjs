import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const [file, moonOutput, sampleCount] = process.argv.slice(2);
const samples = Number(sampleCount);
if (!file || !moonOutput || !Number.isInteger(samples) || samples < 1) {
  throw new Error('usage: node-strip.mjs <input.ts> <moon-output.js> <samples>');
}

const input = readFileSync(file);
const source = input.toString('utf8');
const strip = () => stripTypeScriptTypes(source, { mode: 'strip' });
const reference = strip();
const output = Buffer.from(reference);
const expected = readFileSync(moonOutput);
const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex');
const elapsed = [];

for (let i = 0; i < 20 + samples; i++) {
  const start = process.hrtime.bigint();
  const actual = strip();
  const duration = process.hrtime.bigint() - start;
  if (actual !== reference) throw new Error('strip output changed');
  if (i >= 20) elapsed.push(Number(duration) / 1000);
}

console.log(JSON.stringify({
  node: process.version,
  amaro: process.versions.amaro,
  bytes: input.length,
  input_sha256: sha256(input),
  output_bytes: output.length,
  output_sha256: sha256(output),
  moon_output_sha256: sha256(expected),
  same_output: output.equals(expected),
  samples_us: elapsed,
}));
