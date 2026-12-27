const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const { isYouTubeURL } = require('./url-validator');

const DOWNLOAD_OPTIONS = [
  { id: 'best_mp4', label: 'Best Available Video (MP4)', badge: 'Best MP4', args: ['-f', 'bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b', '--merge-output-format', 'mp4'] },
  { id: '2160p', label: '4K — 2160p (MP4)', badge: '4K MP4', args: ['-f', 'bv*[height<=2160][ext=mp4]+ba[ext=m4a]/bv*[height<=2160]+ba/b[height<=2160]/b', '--merge-output-format', 'mp4'] },
  { id: '1440p', label: '2K — 1440p (MP4)', badge: '1440p MP4', args: ['-f', 'bv*[height<=1440][ext=mp4]+ba[ext=m4a]/bv*[height<=1440]+ba/b[height<=1440]/b', '--merge-output-format', 'mp4'] },
  { id: '1080p', label: 'Full HD — 1080p (MP4)', badge: '1080p MP4', args: ['-f', 'bv*[height<=1080][ext=mp4]+ba[ext=m4a]/bv*[height<=1080]+ba/b[height<=1080]/b', '--merge-output-format', 'mp4'] },
  { id: '720p', label: 'HD — 720p (MP4)', badge: '720p MP4', args: ['-f', 'bv*[height<=720][ext=mp4]+ba[ext=m4a]/bv*[height<=720]+ba/b[height<=720]/b', '--merge-output-format', 'mp4'] },
  { id: '480p', label: 'SD — 480p (MP4)', badge: '480p MP4', args: ['-f', 'bv*[height<=480][ext=mp4]+ba[ext=m4a]/bv*[height<=480]+ba/b[height<=480]/b', '--merge-output-format', 'mp4'] },
  { id: 'mp3', label: 'Audio Only — MP3 (320kbps)', badge: 'MP3', args: ['-x', '--audio-format', 'mp3', '--audio-quality', '0'] },
  { id: 'm4a', label: 'Audio Only — M4A (Best Audio)', badge: 'M4A', args: ['-x', '--audio-format', 'm4a', '--audio-quality', '0'] }
];

class Downloader {
  constructor(onUpdate) {
    this.onUpdate = onUpdate;
    this.items = [];
    this.processes = new Map();
    this.downloadsDir = path.join(os.homedir(), 'Downloads', 'TubeStream');
    fs.mkdirSync(this.downloadsDir, { recursive: true });
    void this.scanDisk();
  }

  async scanDisk() {
    try {
      const exts = new Set(['.mp4', '.mkv', '.webm', '.mp3', '.m4a', '.opus', '.mov']);
      const existing = new Set(this.items.map(i => i.filePath).filter(Boolean));
      const names = await fs.promises.readdir(this.downloadsDir);
      const entries = await Promise.all(
        names.map(async (name) => {
          const full = path.join(this.downloadsDir, name);
          try {
            const stat = await fs.promises.stat(full);
            return { name, full, stat };
          } catch (_) {
            return null;
          }
        })
      );
      const files = entries
        .filter(f => f && f.stat.isFile() && exts.has(path.extname(f.name).toLowerCase()))
        .sort((a, b) => b.stat.mtimeMs - a.stat.mtimeMs);

      for (const f of files) {
        if (existing.has(f.full)) continue;
        this.items.push({
          id: `disk_${f.name}_${f.stat.mtimeMs}`,
          title: path.basename(f.name, path.extname(f.name)),
          badge: path.extname(f.name).replace('.', '').toUpperCase(),
          status: 'completed',
          progress: 100,
          detail: 'Saved in Downloads/TubeStream',
          filePath: f.full,
          sizeText: `${(f.stat.size / (1024 * 1024)).toFixed(1)} MB`
        });
      }
      this.emit();
    } catch (_) {}
  }

  start(url, title, optionId, { playlist = false, embedMetadata = true } = {}) {
    if (typeof url !== 'string' || url.startsWith('-') || !isYouTubeURL(url)) {
      return;
    }
    const opt = DOWNLOAD_OPTIONS.find(o => o.id === optionId) || DOWNLOAD_OPTIONS[3];
    const id = `dl_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
    const badge = playlist ? `${opt.badge} • Playlist` : opt.badge;
    const item = {
      id,
      title: title || url,
      badge,
      status: 'downloading',
      progress: 0,
      detail: 'Preparing...',
      filePath: null,
      sizeText: ''
    };
    this.items.unshift(item);
    this.emit();

    const bin = process.platform === 'win32' ? 'yt-dlp.exe' : 'yt-dlp';
    const outTpl = playlist
      ? path.join(this.downloadsDir, '%(playlist_title|Playlist)s', '%(playlist_index)02d - %(title).100s.%(ext)s')
      : path.join(this.downloadsDir, '%(title).120s.%(ext)s');
    const args = [
      playlist ? '--yes-playlist' : '--no-playlist',
      '--newline',
      '--progress',
      '-o', outTpl,
      ...(embedMetadata ? ['--add-metadata', '--embed-thumbnail'] : []),
      ...opt.args,
      '--',
      url
    ];

    const proc = spawn(bin, args, { windowsHide: true });
    this.processes.set(id, proc);

    proc.stdout.on('data', chunk => {
      const lines = chunk.toString().split(/\r?\n/);
      for (const line of lines) {
        if (!line) continue;
        if (line.includes('[download] Destination: ')) {
          const p = line.split('[download] Destination: ')[1].trim();
          item.filePath = p;
          item.title = path.basename(p, path.extname(p));
        } else if (line.includes('[Merger] Merging formats into "')) {
          const p = line.split('[Merger] Merging formats into "')[1].replace(/"$/, '').trim();
          item.filePath = p;
          item.title = path.basename(p, path.extname(p));
          item.status = 'processing';
          item.detail = 'Merging video & audio...';
        } else if (line.includes('[ExtractAudio] Destination: ')) {
          const p = line.split('[ExtractAudio] Destination: ')[1].trim();
          item.filePath = p;
          item.title = path.basename(p, path.extname(p));
          item.status = 'processing';
          item.detail = 'Converting audio...';
        } else if (line.includes('[download]') && line.includes('%')) {
          const m = line.match(/(\d+(?:\.\d+)?)%/);
          if (m) item.progress = parseFloat(m[1]);
          item.status = 'downloading';
          item.detail = line.replace('[download]', '').trim();
        }
      }
      this.emit();
    });

    let errBuf = '';
    proc.stderr.on('data', chunk => { errBuf += chunk.toString(); });

    proc.on('error', err => {
      this.processes.delete(id);
      item.status = 'failed';
      item.detail = err.code === 'ENOENT'
        ? 'yt-dlp not found. Install yt-dlp & ffmpeg and add to PATH.'
        : err.message;
      this.emit();
    });

    proc.on('close', code => {
      this.processes.delete(id);
      if (item.status === 'cancelled') return;
      if (code === 0) {
        item.status = 'completed';
        item.progress = 100;
        item.detail = 'Completed';
        if (item.filePath && fs.existsSync(item.filePath)) {
          const sz = fs.statSync(item.filePath).size;
          item.sizeText = `${(sz / (1024 * 1024)).toFixed(1)} MB`;
        }
      } else if (item.status !== 'failed') {
        item.status = 'failed';
        item.detail = (errBuf.trim().slice(0, 120)) || `Exit code ${code}`;
      }
      this.emit();
    });
  }

  cancel(id) {
    const proc = this.processes.get(id);
    if (proc) {
      proc.kill();
      this.processes.delete(id);
    }
    const item = this.items.find(i => i.id === id);
    if (item) {
      item.status = 'cancelled';
      item.detail = 'Cancelled';
      this.emit();
    }
  }

  clearFinished() {
    this.items = this.items.filter(i => i.status === 'downloading' || i.status === 'processing');
    this.emit();
  }

  getState() {
    return { items: this.items, options: DOWNLOAD_OPTIONS, downloadsDir: this.downloadsDir };
  }

  emit() {
    if (this.onUpdate) this.onUpdate(this.getState());
  }
}

module.exports = { Downloader, DOWNLOAD_OPTIONS };
