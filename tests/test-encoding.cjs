// Executes the actual ArkTS EncodingCodec module under Node by transpiling
// .ets files with the TypeScript compiler bundled with the downloaded hvigor.
const fs = require('fs');
const path = require('path');
const Module = require('module');

const root = path.resolve(__dirname, '..');
const tsPath = path.join(root, '.toolchain', 'command-line-tools', 'hvigor', 'hvigor', 'node_modules', 'typescript');
const ts = require(tsPath);
const originalLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (request === '@kit.AbilityKit') return { common: {} };
  return originalLoad.apply(this, arguments);
};
require.extensions['.ets'] = function (module, filename) {
  const source = fs.readFileSync(filename, 'utf8');
  const output = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020, esModuleInterop: true }
  });
  module._compile(output.outputText, filename);
};

const { EncodingCodec } = require(path.join(root, 'entry', 'src', 'main', 'ets', 'encoding', 'EncodingCodec.ets'));
const { EncodingName } = require(path.join(root, 'entry', 'src', 'main', 'ets', 'encoding', 'EncodingTypes.ets'));
const { UnencodablePolicy } = require(path.join(root, 'entry', 'src', 'main', 'ets', 'model', 'Options.ets'));
const { EncodingError } = require(path.join(root, 'entry', 'src', 'main', 'ets', 'common', 'Errors.ets'));
const rawDir = path.join(root, 'entry', 'src', 'main', 'resources', 'rawfile');
const codec = EncodingCodec.get();
codec.initialize({
  resourceManager: {
    getRawFileContentSync(name) {
      return new Uint8Array(fs.readFileSync(path.join(rawDir, name)));
    }
  }
});
const vectors = JSON.parse(fs.readFileSync(path.join(__dirname, 'encoding-vectors.json'), 'utf8'));
let passed = 0;
let failed = 0;
function hex(bytes) { return Buffer.from(bytes).toString('hex'); }
function eq(a, b) { return a === b; }
function check(label, actual, expected) {
  if (eq(actual, expected)) {
    passed++;
  } else {
    failed++;
    console.log('FAIL', label, 'expected', expected, 'actual', actual);
  }
}

for (const v of vectors.vectors) {
  const map = {
    'utf-8': EncodingName.UTF8, 'gbk': EncodingName.GBK, 'gb18030': EncodingName.GB18030,
    'utf-16le': EncodingName.UTF16LE, 'utf-16be': EncodingName.UTF16BE
  };
  const name = map[v.encoding];
  const bytes = Uint8Array.from(Buffer.from(v.bytes, 'hex'));
  const decoded = codec.decode(bytes, name, true);
  check('decode ' + v.encoding + ' ' + JSON.stringify(v.text), decoded, v.text);
  const roundtrip = codec.encode(v.text, name, false, UnencodablePolicy.REPLACE);
  check('encode ' + v.encoding + ' ' + JSON.stringify(v.text), hex(roundtrip.bytes), v.bytes);
  if (v.text !== '€') {
    // Auto detection. Pure ASCII is legitimately UTF-8; GBK/GB18030 without
    // 4-byte sequences is reported as GBK (a subset). UTF-16 needs a BOM for
    // reliable detection, so prefix one for this check.
    const nonAscii = [...v.text].some(ch => ch.codePointAt(0) > 127);
    const needsGb18030Only = [...v.text].some(ch => {
      const cp = ch.codePointAt(0);
      return cp > 0xFFFF || ['㐀', '䷿', 'ǹ'].includes(ch);
    });
    let detected;
    let expectedDetected;
    if (v.encoding === 'utf-16le' || v.encoding === 'utf-16be') {
      const bom = v.encoding === 'utf-16le' ? [0xff, 0xfe] : [0xfe, 0xff];
      detected = codec.detect(Uint8Array.from([...bom, ...bytes]));
      expectedDetected = name;
    } else {
      detected = codec.detect(bytes);
      if (v.encoding === 'utf-8') expectedDetected = EncodingName.UTF8;
      else if (!nonAscii) expectedDetected = EncodingName.UTF8;
      else if (v.encoding === 'gbk') expectedDetected = EncodingName.GBK;
      else expectedDetected = needsGb18030Only ? EncodingName.GB18030 : EncodingName.GBK;
    }
    check('detect ' + v.encoding + ' ' + JSON.stringify(v.text), detected, expectedDetected);
  }
}

// UTF-8 BOM + UTF-16 BOM encoding.
const text = 'BOM 测试 😀';
const utf8bom = codec.encode(text, EncodingName.UTF8_BOM, false, UnencodablePolicy.REPLACE);
check('utf8 BOM prefix', hex(utf8bom.bytes.subarray(0, 3)), 'efbbbf');
check('utf8 BOM roundtrip', codec.decode(utf8bom.bytes, EncodingName.UTF8_BOM, true), text);
const utf16le = codec.encode(text, EncodingName.UTF16LE, true, UnencodablePolicy.REPLACE);
check('utf16le BOM prefix', hex(utf16le.bytes.subarray(0, 2)), 'fffe');
check('utf16le BOM roundtrip', codec.decode(utf16le.bytes, EncodingName.UTF16LE, true), text);
const utf16be = codec.encode(text, EncodingName.UTF16BE, true, UnencodablePolicy.REPLACE);
check('utf16be BOM prefix', hex(utf16be.bytes.subarray(0, 2)), 'feff');
check('utf16be BOM roundtrip', codec.decode(utf16be.bytes, EncodingName.UTF16BE, true), text);
const noBom16 = codec.encode(text, EncodingName.UTF16LE, false, UnencodablePolicy.REPLACE);
check('utf16le no BOM', hex(noBom16.bytes.subarray(0, 2)), '4200');

// GBK unencodable policies: A😀B𠀀C€D.
const bad = 'A😀B𠀀C€D';
check('gbk replace', hex(codec.encode(bad, EncodingName.GBK, false, UnencodablePolicy.REPLACE).bytes),
  vectors.gbkPolicy.replace);
check('gbk skip', hex(codec.encode(bad, EncodingName.GBK, false, UnencodablePolicy.SKIP).bytes),
  vectors.gbkPolicy.skip);
let threw = false;
try {
  codec.encode(bad, EncodingName.GBK, false, UnencodablePolicy.ERROR);
} catch (e) {
  threw = e instanceof EncodingError;
}
check('gbk error policy throws EncodingError', threw, true);
// Invalid source sequences must fail loudly in strict mode.
for (const [name, bytes] of [['utf-8', [0xc3, 0x28]], ['gbk', [0x81, 0x20]], ['gb18030', [0x81, 0x30, 0x81]]]) {
  let invalid = false;
  try { codec.decode(Uint8Array.from(bytes), name === 'utf-8' ? EncodingName.UTF8 : name === 'gbk' ? EncodingName.GBK : EncodingName.GB18030, true); }
  catch (e) { invalid = e instanceof EncodingError; }
  check('invalid ' + name + ' throws', invalid, true);
}
console.log(JSON.stringify({ passed, failed }));
process.exit(failed === 0 ? 0 : 1);
