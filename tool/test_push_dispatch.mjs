import assert from 'node:assert/strict';
import {allowedEndpoint, dispatchPush} from '../supabase/functions/household-push/dispatch.mjs';
assert(allowedEndpoint('https://fcm.googleapis.com/fcm/send/test'));
assert(allowedEndpoint('https://updates.push.services.mozilla.com/wpush/v2/test'));
for (const endpoint of ['https://localhost/test','http://fcm.googleapis.com/test','https://fcm.googleapis.com.evil.test/test','https://fcm.googleapis.com@evil.test/test','https://169.254.169.254/test']) assert(!allowedEndpoint(endpoint));
const jobs = [0,1,2,3].map(id => ({id: `${id}`, lease: `lease-${id}`, notice: `n-${id}`, title:'Rezept bearbeitet', body:'Eine Änderung', subscription:{endpoint: id===3 ? 'https://localhost/' : 'https://fcm.googleapis.com/fcm/send/test'}}));
const updates=[];
const result=await dispatchPush(async (name, args) => {
  if (name==='claim_household_push') return jobs;
  assert.equal(name,'finish_household_push'); updates.push(args);
}, async (_, payload) => {
  const {id}=JSON.parse(payload);
  if (id==='n-1') throw {statusCode:410};
  if (id==='n-2') throw {statusCode:503};
});
assert.deepEqual(result,{sent:1,retried:1,expired:2});
assert(updates.every(row=>row.p_lease===`lease-${row.p_id}`));
assert(updates[0].p_success);
assert(updates[1].p_expired);
assert(!updates[2].p_expired && !updates[2].p_success);
console.log('PASS: encrypted-push dispatch boundary, endpoint restrictions, success, retries, expired subscriptions and lease acknowledgements.');
