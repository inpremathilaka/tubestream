module.exports = function buildInjectedScript(tabIndex) {
  return `
  (function() {
    if (window.__tubeStreamInjected) return;
    window.__tubeStreamInjected = true;
    window.__tubeStreamTab = ${tabIndex};
    window.__tubeStreamConfig = {
      adSkip: true,
      hideShorts: false,
      quality: 'auto',
      playbackRate: 1.0,
      uiTheme: 'default',
      focusMode: false,
      hideComments: false,
      hideSidebar: false,
      cleanUI: false
    };

    window.__tubeStreamToast = function(text) {
      let el = document.getElementById('__ts_toast');
      if (!el) {
        el = document.createElement('div');
        el.id = '__ts_toast';
        Object.assign(el.style, {
          position: 'fixed', bottom: '24px', right: '24px', zIndex: '2147483647',
          background: 'rgba(20,20,24,0.92)', color: '#fff', padding: '9px 15px',
          borderRadius: '10px', fontFamily: 'system-ui, sans-serif', fontSize: '13px',
          fontWeight: '500', boxShadow: '0 6px 20px rgba(0,0,0,0.45)',
          border: '1px solid rgba(255,255,255,0.14)', pointerEvents: 'none',
          transition: 'opacity 0.22s ease', opacity: '0'
        });
        document.body && document.body.appendChild(el);
      }
      el.textContent = text;
      el.style.opacity = '1';
      clearTimeout(window.__tsToastTimer);
      window.__tsToastTimer = setTimeout(() => { el.style.opacity = '0'; }, 2000);
    };

    function applyCustomUI() {
      if (!document.head) return;
      let style = document.getElementById('__ts_custom_ui_style');
      if (!style) {
        style = document.createElement('style');
        style.id = '__ts_custom_ui_style';
        document.head.appendChild(style);
      }
      const cfg = window.__tubeStreamConfig;
      let css = '';
      if (cfg.uiTheme === 'oled') {
        css += 'html, body, ytd-app, #content, #page-manager, ytd-masthead, #container.ytd-masthead, ytd-mini-guide-renderer, #guide-content.ytd-app, ytmusic-app, ytmusic-nav-bar, ytmusic-player-bar { background-color: #000 !important; --yt-spec-base-background: #000 !important; }';
      } else if (cfg.uiTheme === 'midnight') {
        css += 'html, body, ytd-app, #page-manager, ytmusic-app { background-color: #0b1020 !important; --yt-spec-base-background: #0b1020 !important; } ytd-masthead, #container.ytd-masthead, ytmusic-nav-bar, ytmusic-player-bar { background: rgba(15,23,42,0.88) !important; backdrop-filter: blur(18px) !important; }';
      } else if (cfg.uiTheme === 'crimson') {
        css += 'html, body, ytd-app, #page-manager, ytmusic-app { background-color: #11090c !important; --yt-spec-base-background: #11090c !important; } .ytp-play-progress, .ytp-scrubber-button { background-color: #ff2952 !important; }';
      }
      if (cfg.hideShorts) {
        css += 'ytd-rich-shelf-renderer[is-shorts], ytd-reel-shelf-renderer, ytd-guide-entry-renderer:has(a[title="Shorts"]), ytd-mini-guide-entry-renderer[aria-label="Shorts"], grid-shelf-view-model:has(a[href^="/shorts/"]) { display: none !important; }';
      }
      if (cfg.focusMode) {
        css += '#secondary, #secondary-inner, #comments, #chat, ytd-live-chat-frame, .ytp-ce-element, ytd-merch-shelf-renderer { display: none !important; } ytd-watch-flexy[flexy] #primary.ytd-watch-flexy { max-width: 1120px !important; margin: 0 auto !important; padding-right: 0 !important; }';
      }
      if (cfg.hideComments) css += '#comments { display: none !important; }';
      if (cfg.hideSidebar) {
        css += '#secondary, #secondary-inner { display: none !important; } ytd-watch-flexy[flexy] #primary.ytd-watch-flexy { max-width: 1120px !important; margin: 0 auto !important; padding-right: 0 !important; }';
      }
      if (cfg.cleanUI) {
        css += 'ytd-banner-promo-renderer, ytd-statement-banner-renderer, ytd-mealbar-promo-renderer, ytmusic-mealbar-promo-renderer, #masthead-ad, ytd-ad-slot-renderer, ytd-in-feed-ad-layout-renderer, ytd-promoted-sparkles-web-renderer { display: none !important; }';
      }
      if (style.textContent !== css) style.textContent = css;
    }

    let lastTheaterAt = 0;
    function syncTheaterMode(wantTheater) {
      if (!location.pathname.startsWith('/watch')) return;
      const wf = document.querySelector('ytd-watch-flexy');
      if (!wf) return;
      if (wf.hasAttribute('theater') === wantTheater) return;
      const now = Date.now();
      if (now - lastTheaterAt < 900) return;
      const btn = document.querySelector('.ytp-size-button');
      if (btn) { lastTheaterAt = now; btn.click(); }
    }

    window.__tubeStreamApplyConfig = function(cfg) {
      const prevWant = window.__tubeStreamConfig.focusMode || window.__tubeStreamConfig.hideSidebar;
      Object.assign(window.__tubeStreamConfig, cfg);
      applyCustomUI();
      const want = window.__tubeStreamConfig.focusMode || window.__tubeStreamConfig.hideSidebar;
      if (want) syncTheaterMode(true);
      else if (prevWant && !want) syncTheaterMode(false);
      const v = document.querySelector('video');
      if (v && cfg.playbackRate) v.playbackRate = cfg.playbackRate;
    };

    setInterval(function() {
      applyCustomUI();
      if (window.__tubeStreamConfig.focusMode || window.__tubeStreamConfig.hideSidebar) syncTheaterMode(true);
      if (window.__tubeStreamConfig.adSkip) {
        for (const sel of ['.ytp-skip-ad-button', '.ytp-ad-skip-button', '.ytp-ad-skip-button-modern', '.ytp-ad-overlay-close-button']) {
          const b = document.querySelector(sel);
          if (b && b.offsetParent !== null) b.click();
        }
        const player = document.querySelector('.html5-video-player');
        const vid = document.querySelector('video.html5-main-video');
        if (player && vid) {
          const isAd = player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting');
          if (isAd) {
            if (!vid.muted) { vid.__wasMuted = false; vid.muted = true; }
            if (isFinite(vid.duration) && vid.duration > 0 && vid.currentTime < vid.duration - 0.1) vid.currentTime = vid.duration;
          } else if (vid.__wasMuted === false) {
            vid.muted = false; delete vid.__wasMuted;
          }
        }
        const ok = document.querySelector('yt-confirm-dialog-renderer #confirm-button button, ytmusic-you-there-renderer button');
        if (ok && ok.offsetParent !== null) ok.click();
      }
    }, 450);
  })();
  `;
};
