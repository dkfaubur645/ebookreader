import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

// Downloads the official HarmonyOS Command Line Tools package from the
// community mirror on Hugging Face. Run with NODE_USE_ENV_PROXY=1 and a local
// HTTPS_PROXY if the direct route is slow. The package is used only as a build
// tool and is not redistributed as part of the application deliverable.
const url = process.env.TOOLCHAIN_URL ??
  'https://huggingface.co/csukuangfj/harmonyos-commandline-tools/resolve/main/commandline-tools-windows-x64-6.0.1.251.zip';
const total = Number(process.env.TOOLCHAIN_SIZE ?? '2478534869');
const expectedSha = (process.env.TOOLCHAIN_SHA256 ??
  'fced75a65e23d0fdbb76123a854f83232c361971b027f69befdafd243c2dec32').toLowerCase();
const outDir = path.resolve('.toolchain');
const outFile = path.join(outDir, 'commandline-tools.zip');
const partDir = path.join(outDir, 'parts');
const chunkSize = 8 * 1024 * 1024;
const workers = Number(process.env.TOOLCHAIN_WORKERS ?? '24');
fs.mkdirSync(partDir, { recursive: true });

const chunkCount = Math.ceil(total / chunkSize);
const progressFile = path.join(outDir, 'download-progress.json');
const started = Date.now();
let completedBytes = 0;
let completedChunks = 0;
const inFlight = new Set();

async function fetchChunk(index) {
  const start = index * chunkSize;
  const end = Math.min(total - 1, start + chunkSize - 1);
  const expected = end - start + 1;
  const part = path.join(partDir, `${String(index).padStart(5, '0')}.part`);
  if (fs.existsSync(part) && fs.statSync(part).size === expected) {
    completedBytes += expected;
    completedChunks += 1;
    return;
  }
  for (let attempt = 1; attempt <= 8; attempt++) {
    let timer;
    try {
      const controller = new AbortController();
      timer = setTimeout(() => controller.abort(), 20 * 60 * 1000);
      const response = await fetch(url, {
        headers: { Range: `bytes=${start}-${end}` },
        signal: controller.signal,
      });
      if (response.status !== 206) {
        throw new Error(`HTTP ${response.status} for range ${start}-${end}`);
      }
      const data = Buffer.from(await response.arrayBuffer());
      clearTimeout(timer);
      if (data.length !== expected) {
        throw new Error(`Range length ${data.length} != ${expected}`);
      }
      fs.writeFileSync(part, data);
      completedBytes += expected;
      completedChunks += 1;
      return;
    } catch (error) {
      clearTimeout(timer);
      console.error(`chunk ${index} attempt ${attempt} failed: ${error.message}`);
      if (attempt === 8) throw error;
      await new Promise((resolve) => setTimeout(resolve, 1500 * attempt));
    }
  }
}

console.log(`Downloading ${total} bytes in ${chunkCount} chunks with ${workers} workers.`);
const queue = Array.from({ length: chunkCount }, (_, index) => index)
  .filter((index) => {
    const start = index * chunkSize;
    const expected = Math.min(total, start + chunkSize) - start;
    const part = path.join(partDir, `${String(index).padStart(5, '0')}.part`);
    return !(fs.existsSync(part) && fs.statSync(part).size === expected);
  });
console.log(`Chunks already present: ${chunkCount - queue.length}.`);

const reporter = setInterval(() => {
  const seconds = (Date.now() - started) / 1000;
  const rate = completedBytes / 1048576 / Math.max(seconds, 1);
  const snapshot = {
    completedChunks,
    chunkCount,
    completedBytes,
    totalBytes: total,
    rateMBps: Number(rate.toFixed(2)),
    elapsedSeconds: Number(seconds.toFixed(0)),
    etaSeconds: rate > 0 ? Number(((total - completedBytes) / 1048576 / rate).toFixed(0)) : null,
    updatedAt: new Date().toISOString(),
  };
  fs.writeFileSync(progressFile, JSON.stringify(snapshot, null, 2));
  console.log(JSON.stringify(snapshot));
}, 10000);

async function worker() {
  while (queue.length > 0) {
    const index = queue.shift();
    await fetchChunk(index);
  }
}

try {
  await Promise.all(Array.from({ length: Math.min(workers, queue.length) }, () => worker()));
  clearInterval(reporter);
  console.log('All chunks downloaded. Assembling file...');
  const hash = crypto.createHash('sha256');
  const fd = fs.openSync(outFile, 'w');
  try {
    for (let index = 0; index < chunkCount; index++) {
      const part = path.join(partDir, `${String(index).padStart(5, '0')}.part`);
      const data = fs.readFileSync(part);
      fs.writeSync(fd, data);
      hash.update(data);
    }
  } finally {
    fs.closeSync(fd);
  }
  const actualSha = hash.digest('hex').toLowerCase();
  console.log(`Downloaded ${fs.statSync(outFile).size} bytes. SHA-256 ${actualSha}.`);
  if (actualSha !== expectedSha) {
    throw new Error(`SHA-256 mismatch: expected ${expectedSha}, got ${actualSha}`);
  }
  fs.writeFileSync(path.join(outDir, 'download-complete.json'), JSON.stringify({
    file: outFile,
    size: fs.statSync(outFile).size,
    sha256: actualSha,
    source: url,
    completedAt: new Date().toISOString(),
  }, null, 2));
  console.log('TOOLCHAIN_DOWNLOAD_OK');
} catch (error) {
  clearInterval(reporter);
  console.error('TOOLCHAIN_DOWNLOAD_FAILED', error);
  process.exitCode = 1;
}
