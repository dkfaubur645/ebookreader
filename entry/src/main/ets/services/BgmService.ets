import { fileIo as fs } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { AppService } from './AppService';
import { BgmTrack, ImportFailure } from '../model/Models';
import { AppError, describeError } from '../common/Errors';
import { clamp, fileExtension, newId, sleep, stripExtension } from '../common/Util';
import {
  copyUriToSandbox,
  deleteFileIfExists,
  ensureDir,
  pathExists,
  pickDocuments
} from './FileService';

export const BGM_TRACK_EXTENSIONS: string[] = ['mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac'];

export interface BgmImportResult {
  added: BgmTrack[];
  failures: ImportFailure[];
  cancelled: boolean;
}

export interface BgmStatus {
  trackId: string;
  title: string;
  playing: boolean;
  state: string;
  positionMs: number;
  durationMs: number;
  message: string;
  volume: number;
  repeatMode: string;
  fade: boolean;
}

export type BgmListener = () => void;

function fileNameFromUri(uri: string): string {
  let text = uri;
  const query = text.indexOf('?');
  if (query >= 0) {
    text = text.substring(0, query);
  }
  try {
    text = decodeURIComponent(text);
  } catch (error) {
    // Keep raw text for non-percent-encoded URIs.
  }
  const normalized = text.replace(/\\/g, '/');
  const slash = normalized.lastIndexOf('/');
  return slash >= 0 ? normalized.substring(slash + 1) : normalized;
}

// Offline BGM player backed by the system AVPlayer. It deliberately owns only
// one player instance and serializes source changes. Background/lock is handled
// by pausing (unless settings.pauseInBackground is false), because this app
// does not request background audio permissions.
export class BgmService {
  private static shared: BgmService = new BgmService();
  private player: media.AVPlayer | undefined = undefined;
  private sourceFile: fs.File | undefined = undefined;
  private playerState: string = 'idle';
  private currentTrackId: string = '';
  private message: string = '';
  private volume: number = 0.7;
  private repeatMode: string = 'list';
  private fade: boolean = false;
  private pauseInBackground: boolean = true;
  private appliedVolume: number = 0.7;
  private fadeToken: number = 0;
  private listeners: BgmListener[] = [];
  private suspendReasons: string[] = [];
  private resumeAfterSuspend: boolean = false;

  static get(): BgmService {
    return BgmService.shared;
  }

  private refreshSettings(): void {
    const bgm = AppService.get().getSettings().bgm;
    if (bgm === undefined) {
      return;
    }
    this.volume = clamp(bgm.volume, 0, 1);
    this.repeatMode = bgm.repeatMode === 'sequence' || bgm.repeatMode === 'single' ||
      bgm.repeatMode === 'list' ? bgm.repeatMode : 'list';
    this.fade = bgm.fade;
    this.pauseInBackground = bgm.pauseInBackground;
  }

  private persistSettings(): void {
    const settings = AppService.get().getSettings();
    settings.bgm = {
      volume: this.volume,
      repeatMode: this.repeatMode,
      fade: this.fade,
      pauseInBackground: this.pauseInBackground
    };
    AppService.get().persist();
  }

  private notify(): void {
    const snapshot = this.listeners.slice();
    for (let i = 0; i < snapshot.length; i++) {
      try {
        snapshot[i]();
      } catch (error) {
        // UI listeners must not break playback state handling.
      }
    }
  }

  addListener(listener: BgmListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  removeListener(listener: BgmListener): void {
    this.listeners = this.listeners.filter((item: BgmListener): boolean => item !== listener);
  }

  getTracks(): BgmTrack[] {
    const data = AppService.get().getData();
    return Array.isArray(data.bgmTracks) ? data.bgmTracks.slice() : [];
  }

  private trackById(id: string): BgmTrack | undefined {
    const tracks = this.getTracks();
    for (let i = 0; i < tracks.length; i++) {
      if (tracks[i].id === id) {
        return tracks[i];
      }
    }
    return undefined;
  }

  getStatus(): BgmStatus {
    this.refreshSettings();
    const track = this.trackById(this.currentTrackId);
    let position = 0;
    let duration = 0;
    if (this.player !== undefined && this.playerState !== 'idle' &&
      this.playerState !== 'released' && this.playerState !== 'error') {
      try {
        position = Math.round(this.player.currentTime);
        duration = Math.round(this.player.duration);
      } catch (error) {
        position = 0;
        duration = 0;
      }
    }
    return {
      trackId: this.currentTrackId,
      title: track !== undefined ? track.title : '',
      playing: this.playerState === 'playing',
      state: this.playerState,
      positionMs: position,
      durationMs: duration,
      message: this.message,
      volume: this.volume,
      repeatMode: this.repeatMode,
      fade: this.fade
    };
  }

  private async ensurePlayer(): Promise<media.AVPlayer> {
    if (this.player !== undefined) {
      return this.player;
    }
    const created = await media.createAVPlayer();
    created.on('stateChange', (state: media.AVPlayerState) => {
      this.onPlayerState(state);
    });
    this.player = created;
    this.playerState = 'idle';
    return created;
  }

  private onPlayerState(state: media.AVPlayerState): void {
    const previous = this.playerState;
    this.playerState = state;
    if (state === 'completed' && previous !== 'completed') {
      this.playerState = 'completed';
      this.message = '';
      setTimeout(() => {
        this.handleCompleted();
      }, 0);
    } else if (state === 'error') {
      this.message = '音频播放失败：格式不受支持、文件损坏或设备音频服务不可用。';
      this.playerState = 'error';
      this.resumeAfterSuspend = false;
    }
    this.notify();
  }

  private closeSourceFile(): void {
    if (this.sourceFile !== undefined) {
      try {
        fs.closeSync(this.sourceFile);
      } catch (error) {
        // Best effort closing.
      }
      this.sourceFile = undefined;
    }
  }

  private async resetSource(): Promise<void> {
    if (this.player !== undefined) {
      try {
        if (this.playerState !== 'idle' && this.playerState !== 'released') {
          await this.player.reset();
        }
      } catch (error) {
        // Best effort; a new source will report its own errors.
      }
    }
    this.closeSourceFile();
    this.playerState = 'idle';
  }

  private applyVolume(value: number): void {
    this.appliedVolume = clamp(value, 0, 1);
    if (this.player !== undefined) {
      try {
        this.player.setVolume(this.appliedVolume);
      } catch (error) {
        // Volume changes can fail if the player is being reset.
      }
    }
  }

  // Cancellable linear fade. The token makes a newer play/pause/seek win over
  // an in-flight fade, so no stale volume writes touch a new track.
  private async fadeVolume(target: number, durationMs: number, token: number): Promise<boolean> {
    const start = this.appliedVolume;
    const steps = Math.max(1, Math.round(durationMs / 40));
    for (let i = 1; i <= steps; i++) {
      if (token !== this.fadeToken) {
        return false;
      }
      const value = start + (target - start) * (i / steps);
      this.applyVolume(value);
      await sleep(40);
    }
    return token === this.fadeToken;
  }

  private async loadAndPlay(trackId: string): Promise<void> {
    this.refreshSettings();
    const tracks = this.getTracks();
    let track: BgmTrack | undefined = undefined;
    for (let i = 0; i < tracks.length; i++) {
      if (tracks[i].id === trackId) {
        track = tracks[i];
        break;
      }
    }
    if (track === undefined) {
      throw new AppError('BGM_TRACK_NOT_FOUND', '找不到这首背景音乐，可能已被删除。');
    }
    if (!pathExists(track.path)) {
      this.message = '背景音乐文件不存在，请重新导入。';
      this.notify();
      throw new AppError('BGM_FILE_MISSING', this.message);
    }
    this.fadeToken++;
    const token = this.fadeToken;
    try {
      await this.resetSource();
      const player = await this.ensurePlayer();
      const file = fs.openSync(track.path, fs.OpenMode.READ_ONLY);
      this.sourceFile = file;
      player.fdSrc = { fd: file.fd };
      await player.prepare();
      player.loop = this.repeatMode === 'single';
      this.currentTrackId = track.id;
      this.message = '';
      this.applyVolume(this.fade ? 0 : this.volume);
      await player.play();
      this.playerState = 'playing';
      this.resumeAfterSuspend = false;
      this.notify();
      if (this.fade) {
        await this.fadeVolume(this.volume, 220, token);
      }
    } catch (error) {
      this.message = `音频播放失败：${describeError(error as Object)}`;
      this.playerState = 'error';
      this.resumeAfterSuspend = false;
      this.notify();
      throw new AppError('BGM_PLAY_FAILED', this.message);
    }
  }

  private async pauseInternal(keepResume: boolean): Promise<void> {
    if (this.player === undefined || this.playerState !== 'playing') {
      return;
    }
    this.fadeToken++;
    const token = this.fadeToken;
    if (this.fade) {
      const faded = await this.fadeVolume(0, 160, token);
      if (!faded || token !== this.fadeToken) {
        return;
      }
    }
    try {
      await this.player.pause();
      this.playerState = 'paused';
      if (this.fade) {
        this.appliedVolume = 0;
      } else {
        this.applyVolume(this.volume);
      }
    } catch (error) {
      this.message = `暂停音频失败：${describeError(error as Object)}`;
    }
    if (!keepResume) {
      this.resumeAfterSuspend = false;
    }
    this.notify();
  }

  async pause(): Promise<void> {
    this.refreshSettings();
    await this.pauseInternal(false);
  }

  private async resumePlayback(): Promise<void> {
    this.refreshSettings();
    if (this.currentTrackId.length === 0) {
      return;
    }
    if (this.player === undefined) {
      await this.loadAndPlay(this.currentTrackId);
      return;
    }
    if (this.playerState === 'paused' || this.playerState === 'prepared') {
      this.fadeToken++;
      const token = this.fadeToken;
      this.applyVolume(this.fade ? 0 : this.volume);
      await this.player.play();
      this.playerState = 'playing';
      this.message = '';
      this.notify();
      if (this.fade) {
        await this.fadeVolume(this.volume, 220, token);
      }
      return;
    }
    await this.loadAndPlay(this.currentTrackId);
  }

  async togglePlay(): Promise<void> {
    this.refreshSettings();
    const tracks = this.getTracks();
    if (this.currentTrackId.length === 0) {
      if (tracks.length > 0) {
        await this.loadAndPlay(tracks[0].id);
      }
      return;
    }
    if (this.playerState === 'playing') {
      await this.pause();
    } else if (this.playerState === 'paused' || this.playerState === 'prepared') {
      this.resumeAfterSuspend = false;
      await this.resumePlayback();
    } else {
      await this.loadAndPlay(this.currentTrackId);
    }
  }

  async playTrack(trackId: string): Promise<void> {
    await this.loadAndPlay(trackId);
  }

  private indexOfCurrentTrack(): number {
    const tracks = this.getTracks();
    for (let i = 0; i < tracks.length; i++) {
      if (tracks[i].id === this.currentTrackId) {
        return i;
      }
    }
    return -1;
  }

  async next(): Promise<void> {
    const tracks = this.getTracks();
    if (tracks.length === 0) {
      return;
    }
    const current = this.indexOfCurrentTrack();
    const index = current < 0 ? 0 : (current + 1) % tracks.length;
    await this.loadAndPlay(tracks[index].id);
  }

  async previous(): Promise<void> {
    const tracks = this.getTracks();
    if (tracks.length === 0) {
      return;
    }
    const current = this.indexOfCurrentTrack();
    const index = current <= 0 ? tracks.length - 1 : current - 1;
    await this.loadAndPlay(tracks[index].id);
  }

  private async handleCompleted(): Promise<void> {
    this.refreshSettings();
    if (this.currentTrackId.length === 0) {
      return;
    }
    const tracks = this.getTracks();
    if (tracks.length === 0) {
      return;
    }
    if (this.repeatMode === 'single') {
      try {
        await this.loadAndPlay(this.currentTrackId);
      } catch (error) {
        this.notify();
      }
      return;
    }
    const current = this.indexOfCurrentTrack();
    const nextIndex = current + 1;
    if (this.repeatMode === 'list') {
      try {
        await this.loadAndPlay(tracks[nextIndex >= tracks.length ? 0 : nextIndex].id);
      } catch (error) {
        this.notify();
      }
      return;
    }
    if (nextIndex >= tracks.length) {
      this.playerState = 'completed';
      this.resumeAfterSuspend = false;
      this.notify();
      return;
    }
    try {
      await this.loadAndPlay(tracks[nextIndex].id);
    } catch (error) {
      this.notify();
    }
  }

  setVolume(value: number): void {
    this.refreshSettings();
    this.fadeToken++;
    this.volume = clamp(value, 0, 1);
    if (this.playerState === 'playing') {
      this.applyVolume(this.volume);
    } else if (this.playerState === 'paused' && !this.fade) {
      this.appliedVolume = this.volume;
    }
    this.persistSettings();
    this.notify();
  }

  setRepeatMode(mode: string): void {
    this.refreshSettings();
    this.repeatMode = mode === 'sequence' || mode === 'single' || mode === 'list' ? mode : 'list';
    if (this.player !== undefined && this.playerState !== 'idle' && this.playerState !== 'released') {
      try {
        this.player.loop = this.repeatMode === 'single';
      } catch (error) {
        // The next prepare applies loop again.
      }
    }
    this.persistSettings();
    this.notify();
  }

  setFade(enabled: boolean): void {
    this.refreshSettings();
    this.fade = enabled;
    this.persistSettings();
    this.notify();
  }

  setPauseInBackground(enabled: boolean): void {
    this.refreshSettings();
    this.pauseInBackground = enabled;
    this.persistSettings();
    this.notify();
  }

  private bgmDir(): string {
    return `${AppService.get().filesDir()}/bgm`;
  }

  async importTracks(maxCount: number = 30): Promise<BgmImportResult> {
    this.refreshSettings();
    const result: BgmImportResult = { added: [], failures: [], cancelled: false };
    const uris = await pickDocuments(AppService.get().getContext(), maxCount);
    if (uris.length === 0) {
      result.cancelled = true;
      return result;
    }
    const data = AppService.get().getData();
    if (!Array.isArray(data.bgmTracks)) {
      data.bgmTracks = [];
    }
    ensureDir(this.bgmDir());
    for (let i = 0; i < uris.length; i++) {
      const name = fileNameFromUri(uris[i]);
      const ext = fileExtension(name);
      if (BGM_TRACK_EXTENSIONS.indexOf(ext) < 0) {
        result.failures.push({ fileName: name, message: '不支持的音频扩展名。' });
        continue;
      }
      try {
        const id = newId('bgm');
        const path = `${this.bgmDir()}/${id}.${ext}`;
        copyUriToSandbox(uris[i], path);
        const track: BgmTrack = {
          id: id,
          title: stripExtension(name).trim().length > 0 ? stripExtension(name).trim() : name,
          fileName: name,
          path: path,
          extension: ext,
          addedAt: Date.now()
        };
        data.bgmTracks.push(track);
        result.added.push(track);
      } catch (error) {
        result.failures.push({ fileName: name, message: `导入失败：${describeError(error as Object)}` });
      }
    }
    if (result.added.length > 0) {
      await AppService.get().persist();
      this.notify();
    }
    return result;
  }

  async deleteTrack(trackId: string): Promise<void> {
    this.refreshSettings();
    const data = AppService.get().getData();
    let target: BgmTrack | undefined = undefined;
    for (let i = 0; i < data.bgmTracks.length; i++) {
      if (data.bgmTracks[i].id === trackId) {
        target = data.bgmTracks[i];
        break;
      }
    }
    if (target === undefined) {
      return;
    }
    const wasCurrent = this.currentTrackId === trackId;
    if (wasCurrent) {
      await this.resetSource();
      this.currentTrackId = '';
      this.message = '';
      this.resumeAfterSuspend = false;
      this.playerState = 'idle';
    }
    deleteFileIfExists(target.path);
    data.bgmTracks = data.bgmTracks.filter((item: BgmTrack): boolean => item.id !== trackId);
    await AppService.get().persist();
    this.notify();
  }

  private addSuspendReason(reason: string): void {
    if (this.suspendReasons.indexOf(reason) < 0) {
      this.suspendReasons.push(reason);
    }
  }

  private removeSuspendReason(reason: string): void {
    this.suspendReasons = this.suspendReasons.filter((item: string): boolean => item !== reason);
  }

  private async suspendFor(reason: string): Promise<void> {
    this.addSuspendReason(reason);
    if (this.playerState === 'playing') {
      this.resumeAfterSuspend = true;
      await this.pauseInternal(true);
    }
  }

  private async resumeFor(reason: string): Promise<void> {
    this.removeSuspendReason(reason);
    if (this.suspendReasons.length === 0 && this.resumeAfterSuspend) {
      this.resumeAfterSuspend = false;
      await this.resumePlayback();
    }
  }

  // Called by the Reader when EntryAbility reports foreground/background.
  // pauseInBackground=false leaves playback untouched (the OS may still
  // suspend it); no background-audio permission is requested by this app.
  async handleAppForeground(foreground: boolean): Promise<void> {
    this.refreshSettings();
    if (!foreground) {
      if (this.pauseInBackground) {
        await this.suspendFor('background');
      }
    } else {
      await this.resumeFor('background');
    }
  }

  async pauseForPageLeave(): Promise<void> {
    await this.suspendFor('page');
  }

  async resumeAfterPageReturn(): Promise<void> {
    await this.resumeFor('page');
  }

  async pauseForTts(): Promise<void> {
    await this.suspendFor('tts');
  }

  async resumeAfterTts(): Promise<void> {
    await this.resumeFor('tts');
  }

  async dispose(): Promise<void> {
    this.fadeToken++;
    await this.resetSource();
    if (this.player !== undefined) {
      try {
        await this.player.release();
      } catch (error) {
        // Best-effort cleanup.
      }
      this.player = undefined;
    }
    this.playerState = 'released';
    this.currentTrackId = '';
    this.suspendReasons = [];
    this.resumeAfterSuspend = false;
  }
}
