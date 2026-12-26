import {createHash, createPrivateKey, createPublicKey, generateKeyPairSync, sign} from 'node:crypto';
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {homedir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const directory = join(homedir(), '.pocket-time-signing');
const key = join(directory, 'updates.pem');
const publicKey = k => Buffer.from(k.export({format: 'jwk'}).x, 'base64url').toString('base64');

if (process.argv[2] === 'init') {
  const pair = generateKeyPairSync('ed25519');
  mkdirSync(directory, {recursive: true, mode: 0o700});
  writeFileSync(key, pair.privateKey.export({type: 'pkcs8', format: 'pem'}),
    {flag: 'wx', mode: 0o600});
  console.log('Public key', publicKey(pair.publicKey));
} else if (process.argv[2] === 'sign') {
  const privateKey = createPrivateKey(readFileSync(key));
  const expected = publicKey(createPublicKey(privateKey));
  for (const name of ['lib/updates.dart', 'macos/Runner/Info.plist']) {
    if (!readFileSync(join(root, name), 'utf8').includes(expected)) {
      throw Error('Public key mismatch in ' + name);
    }
  }
  const pubspec = readFileSync(join(root, 'pubspec.yaml'), 'utf8');
  const [, version, build] = /^version: (\d+\.\d+\.\d+)\+([1-9]\d*)\s*$/m.exec(pubspec);
  const dist = join(root, 'dist');
  const signature = data => sign(null, data, privateKey).toString('base64');
  const windows = readFileSync(join(dist, 'PocketTime-' + version + '-windows-x64.exe'));
  const name = 'PocketTime-' + version + '-macos.dmg';
  const mac = readFileSync(join(dist, name));
  const manifest = Buffer.from(JSON.stringify({
    version, build,
    size: windows.length,
    sha256: createHash('sha256').update(windows).digest('hex'),
    macSize: mac.length,
  }));
  const url = 'https://github.com/h0ng95/pocket-time/releases/download/v' + version + '/' + name;
  writeFileSync(join(dist, 'PocketTime-update.json'), JSON.stringify({
    data: manifest.toString('base64'), signature: signature(manifest),
  }) + '\n');
  writeFileSync(join(dist, 'appcast.xml'), [
    '<?xml version="1.0" encoding="utf-8"?>',
    '<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">',
    '  <channel><title>Pocket Time</title><item>',
    '    <title>Pocket Time ' + version + '</title>',
    '    <sparkle:version>' + build + '</sparkle:version>',
    '    <sparkle:shortVersionString>' + version + '</sparkle:shortVersionString>',
    '    <sparkle:minimumSystemVersion>12.0</sparkle:minimumSystemVersion>',
    '    <enclosure url="' + url + '" length="' + mac.length + '"',
    '      type="application/octet-stream" sparkle:edSignature="' + signature(mac) + '"/>',
    '  </item></channel>',
    '</rss>', '',
  ].join('\n'));
  console.log('Signed Pocket Time v' + version + ' in dist/');
} else {
  throw Error('Use node packaging/updates.mjs init or sign');
}
