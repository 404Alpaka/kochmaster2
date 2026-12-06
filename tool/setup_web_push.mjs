import {createECDH, randomBytes} from 'node:crypto';
import {writeFile, readFile, mkdir} from 'node:fs/promises';
const path = 'config/web-push.secrets.local.json';
let keys;
const rotate = process.argv.includes('--rotate');
try { if (rotate) { const error = new Error('Rotate leaked keys'); error.code = 'ENOENT'; throw error; } keys = JSON.parse(await readFile(path, 'utf8')); }
catch (error) {
  if (error.code !== 'ENOENT') throw error;
  const ec = createECDH('prime256v1'); ec.generateKeys();
  keys = {WEB_PUSH_PUBLIC_KEY: ec.getPublicKey().toString('base64url'), WEB_PUSH_PRIVATE_KEY: ec.getPrivateKey().toString('base64url'), PUSH_WORKER_SECRET: randomBytes(32).toString('base64url')};
  await mkdir('config', {recursive: true});
  await writeFile(path, JSON.stringify(keys, null, 2), {flag: rotate ? 'w' : 'wx'});
}
await writeFile('web/push_config.js', `// Public VAPID key. Private keys remain in ignored local configuration.\nglobalThis.MISE_WEB_PUSH_PUBLIC_KEY = ${JSON.stringify(keys.WEB_PUSH_PUBLIC_KEY)};\n`);
console.log(`Web-Push keys prepared. Private configuration: ${path}. No secrets were printed.`);
