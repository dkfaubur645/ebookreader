// Regression test for the "No such file or directory" import bug.
// Runs the actual ArkTS FileService module with a HarmonyOS-like fileIo mock.
// The key semantic: fileIo.accessSync(path) RETURNS a boolean; it does not
// throw for a missing file like Node's fs.accessSync.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const assert = require('assert');
const Module = require('module');

const root = path.resolve(__dirname, '..');
const ts = require(path.join(root, '.toolchain', 'command-line-tools', 'hvigor', 'hvigor', 'node_modules', 'typescript'));
const ets = (rel) => path.join(root, 'entry', 'src', 'main', 'ets', rel);
const openFds = new Map();
const pickerState = { destination: '', calls: [] };
const zlibCalls = [];
const zlib = {
  async decompressFile(inFile, outDir, options) {
    zlibCalls.push({ inFile: String(inFile), outDir: String(outDir), options });
    if (!String(inFile).toLowerCase().endsWith('.zip')) {
      throw new Error('input source file path must end with .zip');
    }
    fs.mkdirSync(String(outDir), { recursive: true });
    fs.writeFileSync(path.join(String(outDir), 'extracted-marker.txt'), fs.readFileSync(String(inFile)));
  }
};

const fileIo = {
  OpenMode: {
    READ_ONLY: 0o0, WRITE_ONLY: 0o1, READ_WRITE: 0o2,
    CREATE: 0o100, TRUNC: 0o1000, APPEND: 0o2000
  },
  accessSync(filePath) {
    // HarmonyOS semantics (verified in the SDK .d.ts): returns true/false.
    // Deliberately does NOT throw for a missing path.
    return fs.existsSync(String(filePath));
  },
  mkdirSync(dir, recursion) {
    fs.mkdirSync(String(dir), { recursive: recursion === true });
  },
  statSync(filePath) {
    return fs.statSync(String(filePath));
  },
  openSync(filePath, mode) {
    let flags = 'r';
    if (mode & 3) {
      if (mode & 0o1000) flags = 'w+';
      else if (mode & 0o100) flags = 'a+';
      else flags = 'r+';
    }
    const fd = fs.openSync(String(filePath), flags);
    openFds.set(fd, String(filePath));
    return { fd, path: String(filePath), name: path.basename(String(filePath)) };
  },
  closeSync(fileOrFd) {
    const fd = typeof fileOrFd === 'number' ? fileOrFd : fileOrFd.fd;
    try { fs.closeSync(fd); } finally { openFds.delete(fd); }
  },
  readSync(fd, arrayBuffer, options) {
    const view = Buffer.from(arrayBuffer);
    const length = options && options.length !== undefined ? options.length : view.length;
    return fs.readSync(fd, view, 0, length, null);
  },
  writeSync(fd, data) {
    if (typeof data === 'string') return fs.writeSync(fd, data);
    return fs.writeSync(fd, Buffer.from(data));
  },
  copyFileSync(src, dest) {
    const srcPath = typeof src === 'number' ? openFds.get(src) : String(src);
    if (!srcPath) throw new Error('Bad file descriptor');
    fs.copyFileSync(srcPath, String(dest));
  },
  unlinkSync(filePath) {
    fs.unlinkSync(String(filePath));
  },
  rmdirSync(dir) {
    fs.rmdirSync(String(dir));
  },
  listFileSync(dir) {
    return fs.readdirSync(String(dir));
  }
};

const originalLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (request === '@kit.AbilityKit') return { common: {} };
  if (request === '@kit.BasicServicesKit') return {
    BusinessError: class {},
    zlib,
    cryptoFramework: {
      createMd() {
        const hash = crypto.createHash('sha256');
        return {
          async update(blob) { hash.update(Buffer.from(blob.data)); },
          async digest() { return { data: new Uint8Array(hash.digest()) }; }
        };
      }
    }
  };
  if (request === '@kit.CryptoArchitectureKit') {
    return { cryptoFramework: Module._load('@kit.BasicServicesKit', parent, isMain).cryptoFramework };
  }
  if (request === '@kit.CoreFileKit') {
    return {
      fileIo, fileUri: { getUriFromPath: (p) => `file://${p}` },
      picker: {
        DocumentSaveOptions: class { constructor() { this.newFileNames = []; } },
        DocumentViewPicker: class {
          async save(options) {
            pickerState.calls.push(options);
            return [pickerState.destination];
          }
        }
      }
    };
  }
  if (request === '@kit.ArkData') return { preferences: {} };
  return originalLoad.apply(this, arguments);
};
require.extensions['.ets'] = function (module, filename) {
  const out = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020, esModuleInterop: true }
  });
  module._compile(out.outputText, filename);
};

(async () => {
  const fileService = require(ets('services/FileService.ets'));
  const base = path.join(root, 'tests', '.tmp-fileservice');
  const missing = path.join(base, 'files', 'books');
  fs.rmSync(base, { recursive: true, force: true });
  try {
    // This is the regression: before the fix pathExists(missing) returned true
    // (accessSync returned false but was ignored), ensureDir did nothing.
    assert.strictEqual(fileService.pathExists(missing), false);
    fileService.ensureDir(missing);
    assert.strictEqual(fs.existsSync(missing), true);
    assert.strictEqual(fileService.pathExists(missing), true);
    const nested = path.join(base, 'files', 'assets', 'book123');
    fileService.ensureDir(nested);
    assert.strictEqual(fs.statSync(nested).isDirectory(), true);

    // Reproduce the import copy -> hash -> final copy sequence that failed.
    const external = path.join(base, 'external', '测试 示例.epub');
    fs.mkdirSync(path.dirname(external), { recursive: true });
    const payload = Buffer.concat([
      Buffer.from('PK\u0003\u0004 fake-header-for-copy-regression '),
      crypto.randomBytes(2 * 1024 * 1024 + 37)
    ]);
    fs.writeFileSync(external, payload);
    const temp = path.join(missing, '.incoming_1_0.epub');
    fileService.copyUriToSandbox(external, temp);
    assert.deepStrictEqual(fs.readFileSync(temp), payload);
    const expectedHash = crypto.createHash('sha256').update(payload).digest('hex');
    assert.strictEqual(await fileService.hashFile(temp), expectedHash);
    const finalDir = path.join(missing, 'bbook123');
    fileService.ensureDir(finalDir);
    const finalPath = path.join(finalDir, 'source.epub');
    fileService.copyFileToSandbox(temp, finalPath);
    assert.deepStrictEqual(fs.readFileSync(finalPath), payload);
    assert.deepStrictEqual(Buffer.from(fileService.readBytes(finalPath)), payload);
    assert.deepStrictEqual(Buffer.from(await fileService.readBytesChunked(finalPath, 10 * 1024 * 1024)), payload);

    // writeBytes must create missing parent directories (used by conversion,
    // split, cover and encoding-table-derived output paths).
    const written = path.join(base, 'files', 'converted', 'nested', 'out.txt');
    const textBytes = Buffer.from('第一章\n正文（注：注释）继续。\n', 'utf8');
    fileService.writeBytes(written, new Uint8Array(textBytes));
    assert.deepStrictEqual(fs.readFileSync(written), textBytes);

    // Regression for a second import-path issue: zlib.decompressFile only
    // accepts a sandbox path ending in .zip. The real ArchiveService must make
    // a .zip-named temporary copy of source.epub/.cbz/.docx/.odt/.fbz and
    // remove it afterward.
    const archiveService = require(ets('services/ArchiveService.ets')).ArchiveService.get();
    const archiveInput = path.join(base, 'external', 'fake.epub');
    const archivePayload = Buffer.from('fake-archive-bytes-for-extension-regression');
    fs.writeFileSync(archiveInput, archivePayload);
    const extractDir = path.join(base, 'cache', 'books', 'archivebook', 'extracted');
    await archiveService.extractTo(archiveInput, extractDir);
    assert.strictEqual(zlibCalls.length, 1);
    assert.strictEqual(zlibCalls[0].inFile.toLowerCase().endsWith('.zip'), true);
    const extractedMarker = path.join(extractDir, 'extracted-marker.txt');
    assert.deepStrictEqual(fs.readFileSync(extractedMarker), archivePayload);
    assert.strictEqual(fs.existsSync(`${extractDir}.source.zip`), false);

    // Image "保存图片到文件" action path: the actual picker-to-URI copy helper
    // (fd read/write loop, CREATE|TRUNC destination, no truncation loss).
    const saveDestination = path.join(base, 'user-picked', 'saved-image.png');
    fs.mkdirSync(path.dirname(saveDestination), { recursive: true });
    pickerState.destination = saveDestination;
    const savedUri = await fileService.saveExistingFileWithPicker({}, finalPath, 'saved-image.png');
    assert.strictEqual(savedUri, saveDestination);
    assert.deepStrictEqual(fs.readFileSync(saveDestination), payload);
    assert.deepStrictEqual(pickerState.calls[0].newFileNames, ['saved-image.png']);

    // Existing directory is not an error; recursive cleanup works and removes
    // a directory tree. Both functions depend on pathExists returning false
    // for missing paths.
    fileService.ensureDir(nested);
    fileService.removePathRecursive(base);
    assert.strictEqual(fs.existsSync(base), false);
    console.log(JSON.stringify({
      passed: 22,
      checks: [
        'missing pathExists=false', 'ensureDir creates books dir', 'nested ensureDir works',
        'copyUriToSandbox creates temp file', 'copied bytes equal', 'hashFile returns SHA-256',
        'final dir created', 'final copy bytes equal', 'readBytes returns payload',
        'chunked read returns payload', 'writeBytes creates nested parents', 'written bytes equal',
        'ArchiveService gives zlib a .zip filename', 'ArchiveService extracts to target dir',
        'ArchiveService cleans temp zip', 'extracted bytes match archive input', 'zlib called once',
        'saveExistingFileWithPicker returns URI', 'saved image bytes equal source',
        'save picker receives suggested filename',
        'removePathRecursive removes tree', 'repeated ensureDir is safe'
      ]
    }));
  } catch (error) {
    console.error('FAIL', error && error.stack || error);
    fs.rmSync(base, { recursive: true, force: true });
    process.exit(1);
  }
})();
