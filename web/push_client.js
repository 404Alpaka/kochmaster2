'use strict';
globalThis.miseWebPush = {
  device: () => localStorage.getItem('mise-push-device') || '',
  supported: () => globalThis.isSecureContext && 'serviceWorker' in navigator && 'PushManager' in globalThis,
  async subscribe(key) {
    if (!globalThis.miseWebPush.supported()) throw new Error('Push wird in diesem Browser nicht unterstützt.');
    key ||= globalThis.MISE_WEB_PUSH_PUBLIC_KEY;
    if (!key) throw new Error('Der Push-Versand ist serverseitig noch nicht eingerichtet.');
    if (await Notification.requestPermission() !== 'granted') throw new Error('Push wurde für dieses Gerät nicht freigegeben.');
    const registration = await navigator.serviceWorker.register(new URL('offline_worker.js', document.baseURI), {scope: new URL('.', document.baseURI).pathname});
    await navigator.serviceWorker.ready;
    const bytes = Uint8Array.from(atob(key.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
    const subscription = await registration.pushManager.getSubscription() || await registration.pushManager.subscribe({userVisibleOnly: true, applicationServerKey: bytes});
    let device = localStorage.getItem('mise-push-device');
    if (!device) { device = crypto.randomUUID(); localStorage.setItem('mise-push-device', device); }
    return JSON.stringify({device, subscription: subscription.toJSON(), timezone: Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC'});
  },
  async unsubscribe() {
    const registration = await navigator.serviceWorker.getRegistration(new URL('.', document.baseURI));
    const subscription = await registration?.pushManager.getSubscription();
    if (subscription) await subscription.unsubscribe();
  },
};
