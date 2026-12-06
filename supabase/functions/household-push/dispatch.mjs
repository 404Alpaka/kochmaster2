export function allowedEndpoint(value) {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && !url.username && !url.password && !url.port &&
      /^(fcm\.googleapis\.com|([a-z0-9-]+\.)*push\.services\.mozilla\.com|([a-z0-9-]+\.)*push\.apple\.com|([a-z0-9-]+\.)*notify\.windows\.com)$/.test(url.hostname);
  } catch { return false; }
}
export async function dispatchPush(rpc, send) {
  const jobs = await rpc('claim_household_push', {p_limit: 10});
  const results = {sent: 0, retried: 0, expired: 0};
  for (const job of jobs) {
    let success = false, expired = false;
    try {
      if (!allowedEndpoint(job.subscription.endpoint)) { expired = true; }
      else {
        await send(job.subscription, JSON.stringify({id: job.notice, title: job.title, body: job.body}), {TTL: 86400, timeout: 10000});
        success = true;
      }
    } catch (error) { expired = [404, 410].includes(error.statusCode); }
    await rpc('finish_household_push', {p_id: job.id, p_lease: job.lease, p_success: success, p_expired: expired});
    results[success ? 'sent' : expired ? 'expired' : 'retried']++;
  }
  return results;
}
