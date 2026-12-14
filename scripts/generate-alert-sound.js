#!/usr/bin/env node
/**
 * Generates assets/sounds/offer_alert.wav: a short, loud two-tone beep pattern
 * (16-bit PCM mono, 22.05 kHz). The app loops it while a new-order offer is open,
 * and the Android "offers" notification channel uses it as its sound.
 *
 * Run: node scripts/generate-alert-sound.js
 */
const fs = require('fs');
const path = require('path');

const SAMPLE_RATE = 22050;
const AMPLITUDE = 0.9 * 32767;

// [frequencyHz, durationSeconds]; frequency 0 = silence
const PATTERN = [
  [988, 0.16], [0, 0.05], [1319, 0.16], [0, 0.05],
  [988, 0.16], [0, 0.05], [1319, 0.16], [0, 0.45],
];

const samples = [];
for (const [freq, dur] of PATTERN) {
  const n = Math.round(SAMPLE_RATE * dur);
  const fade = Math.min(Math.round(SAMPLE_RATE * 0.008), Math.floor(n / 2)); // avoid clicks
  for (let i = 0; i < n; i++) {
    if (freq === 0) {
      samples.push(0);
      continue;
    }
    let env = 1;
    if (i < fade) env = i / fade;
    else if (i > n - fade) env = (n - i) / fade;
    // square-ish tone (fundamental + 3rd harmonic) cuts through road noise better than a pure sine
    const t = i / SAMPLE_RATE;
    const v = Math.sin(2 * Math.PI * freq * t) + 0.3 * Math.sin(2 * Math.PI * freq * 3 * t);
    samples.push(Math.round((v / 1.3) * AMPLITUDE * env));
  }
}

const dataSize = samples.length * 2;
const buf = Buffer.alloc(44 + dataSize);
buf.write('RIFF', 0);
buf.writeUInt32LE(36 + dataSize, 4);
buf.write('WAVE', 8);
buf.write('fmt ', 12);
buf.writeUInt32LE(16, 16); // PCM chunk size
buf.writeUInt16LE(1, 20); // PCM
buf.writeUInt16LE(1, 22); // mono
buf.writeUInt32LE(SAMPLE_RATE, 24);
buf.writeUInt32LE(SAMPLE_RATE * 2, 28); // byte rate
buf.writeUInt16LE(2, 32); // block align
buf.writeUInt16LE(16, 34); // bits per sample
buf.write('data', 36);
buf.writeUInt32LE(dataSize, 40);
samples.forEach((s, i) => buf.writeInt16LE(Math.max(-32768, Math.min(32767, s)), 44 + i * 2));

const out = path.join(__dirname, '..', 'assets', 'sounds', 'offer_alert.wav');
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, buf);
console.log(`Wrote ${out} (${buf.length} bytes, ${(samples.length / SAMPLE_RATE).toFixed(2)} s)`);
