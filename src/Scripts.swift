import Foundation

func makeTubeStreamUserScript(tabRawValue: Int) -> String {
    return """
    (function() {
        if (window.__tubeStreamInjected) return;
        window.__tubeStreamInjected = true;
        window.__tubeStreamTab = \(tabRawValue);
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

        // --- On-screen sleek toast ---
        window.__tubeStreamToast = function(text) {
            let el = document.getElementById('__ts_toast');
            if (!el) {
                el = document.createElement('div');
                el.id = '__ts_toast';
                Object.assign(el.style, {
                    position: 'fixed',
                    bottom: '24px',
                    right: '24px',
                    zIndex: '2147483647',
                    background: 'rgba(20, 20, 24, 0.92)',
                    color: '#ffffff',
                    padding: '9px 15px',
                    borderRadius: '10px',
                    fontFamily: '-apple-system, BlinkMacSystemFont, sans-serif',
                    fontSize: '13px',
                    fontWeight: '500',
                    boxShadow: '0 6px 20px rgba(0,0,0,0.45)',
                    border: '1px solid rgba(255,255,255,0.14)',
                    pointerEvents: 'none',
                    transition: 'opacity 0.22s ease',
                    opacity: '0'
                });
                document.body && document.body.appendChild(el);
            }
            el.textContent = text;
            el.style.opacity = '1';
            clearTimeout(window.__tsToastTimer);
            window.__tsToastTimer = setTimeout(() => { el.style.opacity = '0'; }, 2000);
        };

        // --- Dynamic YouTube / YouTube Music UI Customizer ---
        function applyCustomUI() {
            if (!document.head) return;
            const id = '__ts_custom_ui_style';
            let style = document.getElementById(id);
            if (!style) {
                style = document.createElement('style');
                style.id = id;
                document.head.appendChild(style);
            }

            const cfg = window.__tubeStreamConfig;
            let css = '';

            // 1. Themes
            if (cfg.uiTheme === 'oled') {
                css += `
                    html, body, ytd-app, #content, #page-manager, ytd-masthead, #container.ytd-masthead,
                    ytd-mini-guide-renderer, #guide-content.ytd-app, ytmusic-app, ytmusic-nav-bar, ytmusic-player-bar {
                        background-color: #000000 !important;
                        --yt-spec-base-background: #000000 !important;
                        --yt-spec-raised-background: #080808 !important;
                        --yt-spec-menu-background: #0c0c0c !important;
                    }
                `;
            } else if (cfg.uiTheme === 'midnight') {
                css += `
                    html, body, ytd-app, #page-manager, ytmusic-app {
                        background-color: #0b1020 !important;
                        --yt-spec-base-background: #0b1020 !important;
                        --yt-spec-raised-background: #121a30 !important;
                        --yt-spec-menu-background: #151f38 !important;
                    }
                    ytd-masthead, #container.ytd-masthead, ytmusic-nav-bar, ytmusic-player-bar {
                        background: rgba(15, 23, 42, 0.86) !important;
                        backdrop-filter: blur(18px) !important;
                        -webkit-backdrop-filter: blur(18px) !important;
                    }
                    ytd-thumbnail img, yt-image img {
                        border-radius: 14px !important;
                    }
                `;
            } else if (cfg.uiTheme === 'crimson') {
                css += `
                    html, body, ytd-app, #page-manager, ytmusic-app {
                        background-color: #11090c !important;
                        --yt-spec-base-background: #11090c !important;
                        --yt-spec-raised-background: #1a0d12 !important;
                        --yt-spec-brand-background-solid: #1a0d12 !important;
                    }
                    .ytp-play-progress, .ytp-scrubber-button, #progress-bar #primaryProgress {
                        background-color: #ff2952 !important;
                    }
                    ytd-masthead, #container.ytd-masthead, ytmusic-nav-bar {
                        background: rgba(24, 10, 15, 0.90) !important;
                        backdrop-filter: blur(14px) !important;
                    }
                `;
            }

            // 2. Hide Shorts
            if (cfg.hideShorts) {
                css += `
                    ytd-rich-shelf-renderer[is-shorts],
                    ytd-reel-shelf-renderer,
                    ytd-guide-entry-renderer:has(a[title="Shorts"]),
                    ytd-mini-guide-entry-renderer[aria-label="Shorts"],
                    grid-shelf-view-model:has(a[href^="/shorts/"]) {
                        display: none !important;
                    }
                `;
            }

            // 3. Focus / Zen Mode (Center video, hide sidebar + comments + end cards)
            if (cfg.focusMode) {
                css += `
                    #secondary, #secondary-inner, #comments, #chat, ytd-live-chat-frame,
                    .ytp-ce-element, ytd-merch-shelf-renderer {
                        display: none !important;
                    }
                    ytd-watch-flexy[flexy] #primary.ytd-watch-flexy {
                        max-width: 1120px !important;
                        margin: 0 auto !important;
                        padding-right: 0 !important;
                    }
                `;
            }

            // 4. Individual Layout Toggles
            if (cfg.hideComments) {
                css += `#comments { display: none !important; }`;
            }
            if (cfg.hideSidebar) {
                css += `
                    #secondary, #secondary-inner { display: none !important; }
                    ytd-watch-flexy[flexy] #primary.ytd-watch-flexy {
                        max-width: 1120px !important;
                        margin: 0 auto !important;
                        padding-right: 0 !important;
                    }
                `;
            }
            if (cfg.cleanUI) {
                css += `
                    ytd-banner-promo-renderer,
                    ytd-statement-banner-renderer,
                    ytd-mealbar-promo-renderer,
                    ytmusic-mealbar-promo-renderer,
                    #masthead-ad,
                    ytd-ad-slot-renderer,
                    ytd-in-feed-ad-layout-renderer,
                    ytd-promoted-sparkles-web-renderer,
                    ytd-merch-shelf-renderer,
                    #clarify-box {
                        display: none !important;
                    }
                    ytd-rich-item-renderer {
                        border-radius: 14px !important;
                    }
                `;
            }

            if (style.textContent !== css) {
                style.textContent = css;
            }
        }

        // --- Quality Lock ---
        let lastQualityVideoId = '';
        function applyQualityIfNeeded() {
            const q = window.__tubeStreamConfig.quality;
            if (!q || q === 'auto') return;
            const player = document.getElementById('movie_player');
            if (!player || typeof player.getVideoData !== 'function') return;
            const data = player.getVideoData();
            const vid = data && data.video_id ? data.video_id : '';
            if (!vid || vid === lastQualityVideoId) return;
            try {
                if (typeof player.setPlaybackQualityRange === 'function') {
                    player.setPlaybackQualityRange(q, q);
                    lastQualityVideoId = vid;
                } else if (typeof player.setPlaybackQuality === 'function') {
                    player.setPlaybackQuality(q);
                    lastQualityVideoId = vid;
                }
            } catch (_) {}
        }

        // --- Auto Theater Mode for Focus Mode ---
        let lastTheaterToggleAt = 0;
        function syncTheaterMode(wantTheater) {
            if (!location.pathname.startsWith('/watch')) return;
            const watchFlexy = document.querySelector('ytd-watch-flexy');
            if (!watchFlexy) return;
            const isTheater = watchFlexy.hasAttribute('theater');
            if (isTheater === wantTheater) return;
            const now = Date.now();
            if (now - lastTheaterToggleAt < 900) return;
            const sizeBtn = document.querySelector('.ytp-size-button');
            if (sizeBtn) {
                lastTheaterToggleAt = now;
                sizeBtn.click();
            }
        }

        // --- Apply Config from Swift ---
        window.__tubeStreamApplyConfig = function(cfg) {
            const prevWantTheater = window.__tubeStreamConfig.focusMode || window.__tubeStreamConfig.hideSidebar;
            const rateChanged = cfg.playbackRate !== undefined && cfg.playbackRate !== window.__tubeStreamConfig.playbackRate;
            const qualityChanged = cfg.quality !== undefined && cfg.quality !== window.__tubeStreamConfig.quality;
            Object.assign(window.__tubeStreamConfig, cfg);
            applyCustomUI();
            const wantTheater = window.__tubeStreamConfig.focusMode || window.__tubeStreamConfig.hideSidebar;
            if (wantTheater) {
                syncTheaterMode(true);
            } else if (prevWantTheater && !wantTheater) {
                syncTheaterMode(false);
            }
            if (qualityChanged) {
                lastQualityVideoId = '';
                applyQualityIfNeeded();
            }
            if (rateChanged) {
                const v = document.querySelector('video');
                if (v) v.playbackRate = window.__tubeStreamConfig.playbackRate;
            }
        };

        // --- Pause helper for Smart Auto-Pause ---
        window.__tubeStreamForcePause = function() {
            const videos = document.querySelectorAll('video');
            videos.forEach(v => { if (!v.paused) v.pause(); });
        };

        // --- Media State Reporter ---
        let lastPlaying = false;
        let lastReportTime = 0;

        function getMetadata() {
            let title = '';
            let artist = '';
            let artwork = '';

            if (navigator.mediaSession && navigator.mediaSession.metadata) {
                const m = navigator.mediaSession.metadata;
                if (m.title) title = m.title;
                if (m.artist) artist = m.artist;
                if (m.artwork && m.artwork.length > 0) {
                    artwork = m.artwork[m.artwork.length - 1].src || '';
                }
            }

            if (!title) {
                const ytMusicTitle = document.querySelector('.title.ytmusic-player-bar');
                const ytVideoTitle = document.querySelector('h1.ytd-watch-metadata yt-formatted-string');
                title = (ytMusicTitle && ytMusicTitle.textContent) ||
                        (ytVideoTitle && ytVideoTitle.textContent) ||
                        document.title.replace(/ - YouTube( Music)?$/, '');
            }
            if (!artist) {
                const ytMusicArtist = document.querySelector('.byline.ytmusic-player-bar');
                const ytChannel = document.querySelector('#owner #channel-name a');
                artist = (ytMusicArtist && ytMusicArtist.textContent) ||
                         (ytChannel && ytChannel.textContent) || '';
            }
            return {
                title: (title || '').trim(),
                artist: (artist || '').trim(),
                artwork: artwork
            };
        }

        function reportMediaState(force) {
            const v = document.querySelector('video');
            if (!v) return;
            const isPlaying = !v.paused && !v.ended && v.readyState > 2;
            const now = Date.now();
            const stateChanged = isPlaying !== lastPlaying;
            if (!force && !stateChanged && (now - lastReportTime < 1500)) return;
            if (!force && !stateChanged && !isPlaying) return;

            lastPlaying = isPlaying;
            lastReportTime = now;

            const meta = getMetadata();
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.tubeStream) {
                window.webkit.messageHandlers.tubeStream.postMessage({
                    type: 'mediaState',
                    tab: window.__tubeStreamTab,
                    isPlaying: isPlaying,
                    stateChanged: stateChanged,
                    title: meta.title,
                    artist: meta.artist,
                    artwork: meta.artwork,
                    duration: isFinite(v.duration) ? v.duration : 0,
                    currentTime: isFinite(v.currentTime) ? v.currentTime : 0,
                    playbackRate: v.playbackRate || 1.0
                });
            }
        }

        // --- Main Periodic Loop ---
        function tick() {
            applyCustomUI();
            applyQualityIfNeeded();
            if (window.__tubeStreamConfig.focusMode || window.__tubeStreamConfig.hideSidebar) {
                syncTheaterMode(true);
            }

            const v = document.querySelector('video.html5-main-video') || document.querySelector('video');
            if (v && window.__tubeStreamConfig.playbackRate && Math.abs(v.playbackRate - window.__tubeStreamConfig.playbackRate) > 0.01) {
                const player = document.querySelector('.html5-video-player');
                const isAd = player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting'));
                if (!isAd && window.__tubeStreamConfig.playbackRate !== 1.0) {
                    v.playbackRate = window.__tubeStreamConfig.playbackRate;
                }
            }

            if (window.__tubeStreamConfig.adSkip) {
                const skipSelectors = [
                    '.ytp-skip-ad-button',
                    '.ytp-ad-skip-button',
                    '.ytp-ad-skip-button-modern',
                    'button.ytp-ad-skip-button-modern',
                    '.ytp-ad-overlay-close-button'
                ];
                for (const sel of skipSelectors) {
                    const btn = document.querySelector(sel);
                    if (btn && btn.offsetParent !== null) btn.click();
                }

                const player = document.querySelector('.html5-video-player');
                const mainVid = document.querySelector('video.html5-main-video');
                if (player && mainVid) {
                    const isAd = player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting');
                    if (isAd) {
                        if (!mainVid.muted) {
                            mainVid.__wasMutedBeforeAd = false;
                            mainVid.muted = true;
                        }
                        if (isFinite(mainVid.duration) && mainVid.duration > 0 && mainVid.currentTime < mainVid.duration - 0.1) {
                            mainVid.currentTime = mainVid.duration;
                        }
                    } else if (mainVid.__wasMutedBeforeAd === false) {
                        mainVid.muted = false;
                        delete mainVid.__wasMutedBeforeAd;
                    }
                }

                const confirmBtn = document.querySelector('yt-confirm-dialog-renderer #confirm-button button, ytmusic-you-there-renderer button');
                if (confirmBtn && confirmBtn.offsetParent !== null) confirmBtn.click();
            }

            reportMediaState(false);
        }

        setInterval(tick, 450);
    })();
    """
}
