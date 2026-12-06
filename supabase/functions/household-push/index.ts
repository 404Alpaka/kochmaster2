import webpush from 'npm:web-push@3.6.7';
import {dispatchPush} from './dispatch.mjs';
Deno.serve(async request => {
  const secret = Deno.env.get('PUSH_WORKER_SECRET');
  if (!secret || request.headers.get('x-push-worker-secret') !== secret) return new Response('Unauthorized', {status: 401});
  if (request.method !== 'POST') return new Response('Method not allowed', {status: 405});
  const publicKey = Deno.env.get('WEB_PUSH_PUBLIC_KEY'), privateKey = Deno.env.get('WEB_PUSH_PRIVATE_KEY');
  const contact = Deno.env.get('WEB_PUSH_CONTACT');
  if (!publicKey || !privateKey || !contact) return new Response('Push not configured', {status: 503});
  try {
    webpush.setVapidDetails(contact, publicKey, privateKey);
    const rpc = async (name: string, parameters: object) => {
      const response = await fetch(`${Deno.env.get('SUPABASE_URL')}/rest/v1/rpc/${name}`, {
        method: 'POST', headers: {apikey: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
          Authorization: `Bearer ${Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}`, 'Content-Type': 'application/json'},
        body: JSON.stringify(parameters), signal: AbortSignal.timeout(20000),
      });
      if (!response.ok) throw new Error('Push queue unavailable');
      const text = await response.text(); return text ? JSON.parse(text) : null;
    };
    return Response.json(await dispatchPush(rpc, webpush.sendNotification.bind(webpush)));
  } catch (_) { return new Response('Push delivery will retry', {status: 503}); }
});
