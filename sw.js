self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',event=>event.waitUntil(self.clients.claim()));
// Never return undefined to respondWith when the network is unavailable.
// Do not cache authenticated pages or user data.
self.addEventListener('fetch',event=>{
  if(event.request.method!=='GET'||event.request.mode!=='navigate')return;
  event.respondWith(fetch(event.request).catch(()=>new Response(`<!doctype html><html lang="ru"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>АкваВнуково — нет связи</title></head><body style="font:16px system-ui;margin:2rem;color:#173c60;text-align:center"><h1>Не удалось загрузить АкваВнуково</h1><p>Проверьте интернет-соединение и попробуйте ещё раз.</p><p><a href="/">Повторить загрузку</a></p></body></html>`,{status:503,headers:{'Content-Type':'text/html; charset=UTF-8','Cache-Control':'no-store'}})));
});
self.addEventListener('push',event=>{let data={};try{data=event.data?.json()||{}}catch{data={body:event.data?.text()||'Новое уведомление'}}const payload=data;event.waitUntil(self.registration.showNotification(payload.title||'АкваВнуково',{body:payload.body||'Откройте личный кабинет',icon:'/akva-icon.svg',badge:'/akva-icon.svg',tag:payload.tag||'akvavnukovo',data:{url:payload.url||'/'},actions:payload.actions||[]}))});
self.addEventListener('notificationclick',event=>{event.notification.close();const target=new URL(event.notification.data?.url||'/',self.location.origin).href;event.waitUntil(clients.matchAll({type:'window',includeUncontrolled:true}).then(windows=>{for(const client of windows){if('focus'in client){client.navigate(target);return client.focus()}}return clients.openWindow(target)}))});
