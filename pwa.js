(() => {
  const panel = document.getElementById('installPanel');
  const button = document.getElementById('installApp');
  const hint = document.getElementById('installHint');
  const offline = document.getElementById('connectionPanel');
  const content = document.getElementById('liveContent');
  const isDemo = new URLSearchParams(location.search).has('demo') || location.protocol === 'file:';
  const standalone = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
  let promptEvent;
  if (!standalone) panel.hidden = false;
  button.addEventListener('click', async () => {
    if (promptEvent) {
      const current = promptEvent;
      promptEvent = null;
      try { await current.prompt(); await current.userChoice; }
      catch { /* manual instructions remain available */ }
    }
    hint.hidden = false;
  });
  if (isDemo) {
    button.textContent = 'Installationsanleitung';
    return;
  }
  window.addEventListener('beforeinstallprompt', event => {
    event.preventDefault();
    promptEvent = event;
  });
  window.addEventListener('appinstalled', () => { panel.hidden = true; promptEvent = null; });
  // Once a live session loses connectivity, conceal it and require a fresh
  // navigation. No app data is written to CacheStorage or queued for later.
  function showOffline() {
    content.hidden = true;
    offline.hidden = false;
  }
  window.addEventListener('offline', showOffline);
  if (!navigator.onLine) showOffline();
  if (window.isSecureContext && 'serviceWorker' in navigator) {
    navigator.serviceWorker.register('./sw.js', {scope:'./'}).catch(() => {
      // The web app remains usable online even when installation is unavailable.
    });
  }
})();
