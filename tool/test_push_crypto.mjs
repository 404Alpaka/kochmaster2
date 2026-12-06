import assert from 'node:assert/strict';
import {createECDH, randomBytes} from 'node:crypto';
import webpush from '../build/push-validation/node_modules/web-push/src/index.js';
const server=webpush.generateVAPIDKeys();
const browser=createECDH('prime256v1'); browser.generateKeys();
const subscription={endpoint:'https://fcm.googleapis.com/fcm/send/test',keys:{p256dh:browser.getPublicKey().toString('base64url'),auth:randomBytes(16).toString('base64url')}};
const request=webpush.generateRequestDetails(subscription,JSON.stringify({title:'Haushalt geändert'}),{
  vapidDetails:{subject:'https://example.com',publicKey:server.publicKey,privateKey:server.privateKey},TTL:30,
});
const headers=Object.fromEntries(Object.entries(request.headers).map(([key,value])=>[key.toLowerCase(),value]));
assert.equal(headers['content-encoding'],'aes128gcm');
assert.match(headers.authorization,/^vapid /);
assert(Buffer.isBuffer(request.body) && request.body.length>80);
console.log('PASS: pinned Web-Push library generates VAPID-authenticated AES128GCM-encrypted requests.');
