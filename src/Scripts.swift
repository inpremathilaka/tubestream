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
            cleanUI: false,
            eqPreset: 'flat',
            volumeBoost: 1.0,
            audioOnly: false,
            customCSS: ''
        };

        // --- A-B Section Loop State ---
        window.__tsLoopA = null;
        window.__tsLoopB = null;
        window.__tsSetLoopA = function() {
            const v = document.querySelector('video');
            if (!v) return;
            window.__tsLoopA = v.currentTime;
            if (window.__tsLoopB !== null && window.__tsLoopB <= window.__tsLoopA) window.__tsLoopB = null;
            window.__tubeStreamToast('Loop Start (A): ' + formatTime(window.__tsLoopA));
        };
        window.__tsSetLoopB = function() {
            const v = document.querySelector('video');
            if (!v) return;
            if (window.__tsLoopA === null) {
                window.__tubeStreamToast('Set Loop Start (A) first (⌥⌘1)');
                return;
            }
            if (v.currentTime <= window.__tsLoopA + 0.3) {
                window.__tubeStreamToast('Loop End (B) must be after Start (A)');
                return;
            }
            window.__tsLoopB = v.currentTime;
            window.__tubeStreamToast('A–B Loop Active: ' + formatTime(window.__tsLoopA) + ' → ' + formatTime(window.__tsLoopB));
        };
        window.__tsClearLoop = function() {
            window.__tsLoopA = null;
            window.__tsLoopB = null;
            window.__tubeStreamToast('A–B Loop Cleared');
        };
        function formatTime(sec) {
            const s = Math.max(0, Math.floor(sec));
            const m = Math.floor(s / 60);
            const r = s % 60;
            return m + ':' + (r < 10 ? '0' : '') + r;
        }

        // --- Clean Video Frame Snapshot ---
        window.__tsCaptureSnapshot = function() {
            const v = document.querySelector('video.html5-main-video') || document.querySelector('video');
            if (!v || !v.videoWidth || !v.videoHeight) {
                window.__tubeStreamToast('No active video frame to capture');
                return;
            }
            try {
                const canvas = document.createElement('canvas');
                canvas.width = v.videoWidth;
                canvas.height = v.videoHeight;
                const ctx = canvas.getContext('2d');
                ctx.drawImage(v, 0, 0, canvas.width, canvas.height);
                const dataURL = canvas.toDataURL('image/png');
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.tubeStream) {
                    window.webkit.messageHandlers.tubeStream.postMessage({
                        type: 'snapshot',
                        dataURL: dataURL
                    });
                }
            } catch (e) {
                window.__tubeStreamToast('Could not capture frame');
            }
        };

        // --- Web Audio Equalizer & Volume Booster ---
        let audioCtx = null;
        let audioNodeMap = new WeakMap();
        let gainNode = null;
        let bassFilter = null;
        let midFilter = null;
        let trebleFilter = null;

        function ensureAudioGraph(video) {
            if (!video) return false;
            try {
                if (!audioCtx) {
                    const Ctx = window.AudioContext || window.webkitAudioContext;
                    if (!Ctx) return false;
                    audioCtx = new Ctx();
                    bassFilter = audioCtx.createBiquadFilter();
                    bassFilter.type = 'lowshelf';
                    bassFilter.frequency.value = 120;

                    midFilter = audioCtx.createBiquadFilter();
                    midFilter.type = 'peaking';
                    midFilter.frequency.value = 1200;
                    midFilter.Q.value = 1.0;

                    trebleFilter = audioCtx.createBiquadFilter();
                    trebleFilter.type = 'highshelf';
                    trebleFilter.frequency.value = 6000;

                    gainNode = audioCtx.createGain();
                    bassFilter.connect(midFilter);
                    midFilter.connect(trebleFilter);
                    trebleFilter.connect(gainNode);
                    gainNode.connect(audioCtx.destination);
                }
                if (!audioNodeMap.has(video)) {
                    const src = audioCtx.createMediaElementSource(video);
                    src.connect(bassFilter);
                    audioNodeMap.set(video, src);
                }
                if (audioCtx.state === 'suspended') audioCtx.resume().catch(() => {});
                return true;
            } catch (_) {
                return false;
            }
        }

        function applyAudioSettings() {
            const preset = window.__tubeStreamConfig.eqPreset || 'flat';
            const boost = window.__tubeStreamConfig.volumeBoost || 1.0;
            if (preset === 'flat' && Math.abs(boost - 1.0) < 0.01 && !audioCtx) return;

            const v = document.querySelector('video.html5-main-video') || document.querySelector('video');
            if (!ensureAudioGraph(v)) return;

            const presets = {
                flat:     { b: 0,  m: 0,  t: 0 },
                bass:     { b: 8,  m: -1, t: 1 },
                vocal:    { b: -2, m: 6,  t: 3 },
                acoustic: { b: 3,  m: 2,  t: 4 },
                night:    { b: -4, m: 2,  t: -3 }
            };
            const p = presets[preset] || presets.flat;
            bassFilter.gain.value = p.b;
            midFilter.gain.value = p.m;
            trebleFilter.gain.value = p.t;
            gainNode.gain.value = Math.max(0.5, Math.min(3.0, boost));
        }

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
                    ytd-thumbnail img, yt-image img { border-radius: 14px !important; }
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
                    ytd-rich-item-renderer { border-radius: 14px !important; }
                `;
            }

            // Audio-Only Mode (Battery Saver): collapse video visual canvas while keeping controls usable
            if (cfg.audioOnly && window.__tubeStreamTab === 0) {
                css += `
                    video.html5-main-video {
                        opacity: 0 !important;
                        visibility: hidden !important;
                    }
                    #movie_player, .html5-video-player {
                        background: radial-gradient(circle at center, #1f1422 0%, #0b0b0e 100%) !important;
                    }
                    #movie_player::after {
                        content: "🎧 Audio-Only Mode (Battery Saver)";
                        position: absolute;
                        top: 50%;
                        left: 50%;
                        transform: translate(-50%, -50%);
                        color: rgba(255,255,255,0.75);
                        font-family: -apple-system, BlinkMacSystemFont, sans-serif;
                        font-size: 16px;
                        font-weight: 600;
                        pointer-events: none;
                    }
                `;
            }

            if (style.textContent !== css) {
                style.textContent = css;
            }

            // User Custom CSS
            const customId = '__ts_user_custom_css';
            let customStyle = document.getElementById(customId);
            const userCSS = cfg.customCSS || '';
            if (userCSS.trim().length > 0) {
                if (!customStyle) {
                    customStyle = document.createElement('style');
                    customStyle.id = customId;
                    document.head.appendChild(customStyle);
                }
                if (customStyle.textContent !== userCSS) customStyle.textContent = userCSS;
            } else if (customStyle) {
                customStyle.remove();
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

        // --- Auto Theater Mode for Focus Mode / Hide Sidebar ---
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
            applyAudioSettings();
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
                if (m.artwork && m.artwork.length > 0) artwork = m.artwork[m.artwork.length - 1].src || '';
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
            return { title: (title || '').trim(), artist: (artist || '').trim(), artwork: artwork };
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
            applyAudioSettings();
            if (window.__tubeStreamConfig.focusMode || window.__tubeStreamConfig.hideSidebar) {
                syncTheaterMode(true);
            }

            const v = document.querySelector('video.html5-main-video') || document.querySelector('video');
            if (v) {
                // Enforce A-B Loop
                if (window.__tsLoopA !== null && window.__tsLoopB !== null && v.currentTime >= window.__tsLoopB) {
                    v.currentTime = window.__tsLoopA;
                }
                if (window.__tubeStreamConfig.playbackRate && Math.abs(v.playbackRate - window.__tubeStreamConfig.playbackRate) > 0.01) {
                    const player = document.querySelector('.html5-video-player');
                    const isAd = player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting'));
                    if (!isAd && window.__tubeStreamConfig.playbackRate !== 1.0) {
                        v.playbackRate = window.__tubeStreamConfig.playbackRate;
                    }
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

        setInterval(tick, 350);
    })();
    """
}
