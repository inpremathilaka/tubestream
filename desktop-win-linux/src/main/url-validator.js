const path = require('path');

const YOUTUBE_DOMAINS = ['youtube.com', 'youtu.be'];
const IN_APP_ALLOWED_DOMAINS = [
  'youtube.com',
  'youtu.be',
  'google.com',
  'gstatic.com',
  'googleapis.com',
  'googleusercontent.com'
];

function normalizeHost(hostname) {
  let h = String(hostname || '').toLowerCase();
  while (h.endsWith('.')) {
    h = h.slice(0, -1);
  }
  return h;
}

function hostMatches(hostname, allowedDomains) {
  const h = normalizeHost(hostname);
  if (!h) return false;
  return allowedDomains.some((d) => h === d || h.endsWith(`.${d}`));
}

function parseSafeURL(raw) {
  if (typeof raw !== 'string' || !raw.trim()) return null;
  try {
    return new URL(raw);
  } catch (_) {
    return null;
  }
}

function isHTTPOrHTTPS(urlObj) {
  if (!urlObj) return false;
  return urlObj.protocol === 'https:' || urlObj.protocol === 'http:';
}

function isSafeExternalURL(raw) {
  const urlObj = raw instanceof URL ? raw : parseSafeURL(raw);
  return isHTTPOrHTTPS(urlObj);
}

function isYouTubeURL(raw) {
  const urlObj = raw instanceof URL ? raw : parseSafeURL(raw);
  if (!isHTTPOrHTTPS(urlObj)) return false;
  return hostMatches(urlObj.hostname, YOUTUBE_DOMAINS);
}

function isYouTubeMusicURL(raw) {
  const urlObj = raw instanceof URL ? raw : parseSafeURL(raw);
  if (!isHTTPOrHTTPS(urlObj)) return false;
  return normalizeHost(urlObj.hostname) === 'music.youtube.com';
}

function isAllowedInAppURL(raw) {
  if (typeof raw === 'string' && raw.trim().toLowerCase() === 'about:blank') {
    return true;
  }
  const urlObj = raw instanceof URL ? raw : parseSafeURL(raw);
  if (!isHTTPOrHTTPS(urlObj)) return false;
  return hostMatches(urlObj.hostname, IN_APP_ALLOWED_DOMAINS);
}

function isPathInsideDir(filePath, baseDir) {
  if (typeof filePath !== 'string' || !filePath.trim()) return false;
  if (typeof baseDir !== 'string' || !baseDir.trim()) return false;
  const resolvedBase = path.resolve(baseDir);
  const resolvedTarget = path.resolve(filePath);
  const rel = path.relative(resolvedBase, resolvedTarget);
  return rel !== '' && !rel.startsWith('..') && !path.isAbsolute(rel);
}

module.exports = {
  hostMatches,
  parseSafeURL,
  isHTTPOrHTTPS,
  isSafeExternalURL,
  isYouTubeURL,
  isYouTubeMusicURL,
  isAllowedInAppURL,
  isPathInsideDir
};
