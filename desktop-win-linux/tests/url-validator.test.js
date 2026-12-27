const test = require('node:test');
const assert = require('node:assert/strict');
const v = require('../src/main/url-validator');

test('accepts valid YouTube and YouTube Music URLs', () => {
  assert.equal(v.isYouTubeURL('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), true);
  assert.equal(v.isYouTubeURL('https://youtu.be/abc'), true);
  assert.equal(v.isYouTubeURL('https://music.youtube.com/watch?v=1'), true);
  assert.equal(v.isYouTubeURL('https://youtube.com./watch?v=1'), true);
  assert.equal(v.isYouTubeMusicURL('https://music.youtube.com/watch?v=1'), true);
  assert.equal(v.isYouTubeMusicURL('https://www.youtube.com/watch?v=1'), false);
});

test('rejects spoofed hosts and unsafe schemes', () => {
  assert.equal(v.isYouTubeURL('https://youtube.com.evil.com/watch?v=1'), false);
  assert.equal(v.isYouTubeURL('https://evil-youtube.com/'), false);
  assert.equal(v.isYouTubeMusicURL('https://music.youtube.com.evil.com/'), false);
  assert.equal(v.isAllowedInAppURL('https://accounts.google.com/signin'), true);
  assert.equal(v.isAllowedInAppURL('about:blank'), true);
  assert.equal(v.isAllowedInAppURL('https://evil-google.com'), false);
  assert.equal(v.isSafeExternalURL('https://example.com'), true);
  assert.equal(v.isSafeExternalURL('file:///etc/passwd'), false);
  assert.equal(v.isSafeExternalURL('javascript:alert(1)'), false);
  assert.equal(v.isYouTubeURL('--exec=id'), false);
});

test('enforces path containment in isPathInsideDir', () => {
  assert.equal(v.isPathInsideDir('/tmp/dl/video.mp4', '/tmp/dl'), true);
  assert.equal(v.isPathInsideDir('/tmp/dl/sub/video.mp4', '/tmp/dl'), true);
  assert.equal(v.isPathInsideDir('/tmp/dl/../etc/passwd', '/tmp/dl'), false);
  assert.equal(v.isPathInsideDir('/etc/passwd', '/tmp/dl'), false);
  assert.equal(v.isPathInsideDir('/tmp/dl2/video.mp4', '/tmp/dl'), false);
  assert.equal(v.isPathInsideDir('/tmp/dl', '/tmp/dl'), false);
});
