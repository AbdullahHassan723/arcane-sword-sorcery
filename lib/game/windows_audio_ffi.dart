import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'audio_service.dart';

/// Returns a WinMM-backed [AudioService] on Windows, or `null` elsewhere.
AudioService? createWindowsAudioService() {
  if (!Platform.isWindows) return null;
  return FallbackAudioService(
    primary: _WinMmAudioService(),
    fallback: FlameAudioService(),
  );
}

final class _WaveFormatEx extends Struct {
  @Uint16()
  external int wFormatTag;
  @Uint16()
  external int nChannels;
  @Uint32()
  external int nSamplesPerSec;
  @Uint32()
  external int nAvgBytesPerSec;
  @Uint16()
  external int nBlockAlign;
  @Uint16()
  external int wBitsPerSample;
  @Uint16()
  external int cbSize;
}

final class _WaveHdr extends Struct {
  external Pointer<Uint8> lpData;
  @Uint32()
  external int dwBufferLength;
  @Uint32()
  external int dwBytesRecorded;
  @IntPtr()
  external int dwUser;
  @Uint32()
  external int dwFlags;
  @Uint32()
  external int dwLoops;
  external Pointer<Void> lpNext;
  @IntPtr()
  external int reserved;
}

typedef _WaveOutOpenNative = Uint32 Function(
  Pointer<IntPtr> phwo,
  Uint32 uDeviceID,
  Pointer<_WaveFormatEx> pwfx,
  IntPtr dwCallback,
  IntPtr dwInstance,
  Uint32 fdwOpen,
);
typedef _WaveOutOpenDart = int Function(
  Pointer<IntPtr> phwo,
  int uDeviceID,
  Pointer<_WaveFormatEx> pwfx,
  int dwCallback,
  int dwInstance,
  int fdwOpen,
);

typedef _WaveOutHdrNative = Uint32 Function(
  IntPtr hwo,
  Pointer<_WaveHdr> pwh,
  Uint32 cbwh,
);
typedef _WaveOutHdrDart = int Function(
  int hwo,
  Pointer<_WaveHdr> pwh,
  int cbwh,
);

typedef _WaveOutHandleNative = Uint32 Function(IntPtr hwo);
typedef _WaveOutHandleDart = int Function(int hwo);

class _ParsedWav {
  const _ParsedWav({
    required this.channels,
    required this.sampleRate,
    required this.bitsPerSample,
    required this.pcmBytes,
  });

  final int channels;
  final int sampleRate;
  final int bitsPerSample;
  final Uint8List pcmBytes;
}

class _WinMmVoice {
  _WinMmVoice({required this.handle, required this.hdr});

  final int handle;
  final Pointer<_WaveHdr> hdr;
  Pointer<Uint8>? buffer;
  int bufferCapacity = 0;
  bool prepared = false;
  int lastUsedMs = 0;
}

/// Windows PCM WAV audio service using `winmm.dll` `waveOut` directly.
///
/// Avoids `audioplayers_windows` MediaFoundation callbacks that fire on
/// non-platform threads and trigger Flutter shell threading errors.
class _WinMmAudioService implements AudioService {
  static const int _voiceCount = 8;
  static const int _waveMapper = 0xFFFFFFFF;
  static const int _whdrDone = 0x00000001;
  static const int _whdrPrepared = 0x00000002;

  DynamicLibrary? _winmm;
  _WaveOutOpenDart? _waveOutOpen;
  _WaveOutHdrDart? _waveOutPrepareHeader;
  _WaveOutHdrDart? _waveOutWrite;
  _WaveOutHdrDart? _waveOutUnprepareHeader;
  _WaveOutHandleDart? _waveOutReset;
  _WaveOutHandleDart? _waveOutClose;

  final Map<GameSfx, _ParsedWav> _clips = {};
  final List<_WinMmVoice> _voices = [];
  final Map<GameSfx, int> _lastPlayedMs = {};
  bool _initialized = false;
  bool _disabled = false;
  int _sampleRate = 22050;
  int _channels = 1;
  int _bitsPerSample = 16;

  @override
  Future<bool> init() async {
    if (_initialized || _disabled) return !_disabled;
    _initialized = true;
    await _preload();
    return !_disabled;
  }

  Future<void> _preload() async {
    try {
      final lib = DynamicLibrary.open('winmm.dll');
      _winmm = lib;
      _waveOutOpen = lib.lookupFunction<_WaveOutOpenNative, _WaveOutOpenDart>(
        'waveOutOpen',
      );
      _waveOutPrepareHeader = lib
          .lookupFunction<_WaveOutHdrNative, _WaveOutHdrDart>(
            'waveOutPrepareHeader',
          );
      _waveOutWrite = lib.lookupFunction<_WaveOutHdrNative, _WaveOutHdrDart>(
        'waveOutWrite',
      );
      _waveOutUnprepareHeader = lib
          .lookupFunction<_WaveOutHdrNative, _WaveOutHdrDart>(
            'waveOutUnprepareHeader',
          );
      _waveOutReset = lib
          .lookupFunction<_WaveOutHandleNative, _WaveOutHandleDart>(
            'waveOutReset',
          );
      _waveOutClose = lib
          .lookupFunction<_WaveOutHandleNative, _WaveOutHandleDart>(
            'waveOutClose',
          );

      for (final sfx in GameSfx.values) {
        final data = await rootBundle.load('assets/audio/${sfx.assetName}');
        final parsed = _parseWav(data.buffer.asUint8List());
        if (parsed != null) {
          _clips[sfx] = parsed;
          _sampleRate = parsed.sampleRate;
          _channels = parsed.channels;
          _bitsPerSample = parsed.bitsPerSample;
        }
      }

      if (_clips.isEmpty) {
        _disabled = true;
        return;
      }

      _openVoices();
    } catch (err) {
      debugPrint('WinMM audio init skipped: $err');
      _disabled = true;
    }
  }

  void _openVoices() {
    if (_winmm == null) return;
    final fmt = calloc<_WaveFormatEx>();
    final outHandle = calloc<IntPtr>();
    try {
      fmt.ref.wFormatTag = 1; // WAVE_FORMAT_PCM
      fmt.ref.nChannels = _channels;
      fmt.ref.nSamplesPerSec = _sampleRate;
      final blockAlign = (_channels * _bitsPerSample) ~/ 8;
      fmt.ref.nBlockAlign = blockAlign;
      fmt.ref.nAvgBytesPerSec = _sampleRate * blockAlign;
      fmt.ref.wBitsPerSample = _bitsPerSample;
      fmt.ref.cbSize = 0;

      for (var i = 0; i < _voiceCount; i++) {
        outHandle.value = 0;
        final res = _waveOutOpen!(outHandle, _waveMapper, fmt, 0, 0, 0);
        if (res != 0 || outHandle.value == 0) {
          break;
        }
        final hdr = calloc<_WaveHdr>();
        _voices.add(_WinMmVoice(handle: outHandle.value, hdr: hdr));
      }
      if (_voices.isEmpty) {
        _disabled = true;
      }
    } finally {
      calloc.free(fmt);
      calloc.free(outHandle);
    }
  }

  @override
  void play(GameSfx sfx, {double volume = 1.0}) {
    if (_disabled || _voices.isEmpty || volume <= 0.01) return;

    final clip = _clips[sfx];
    if (clip == null) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final minInterval = switch (sfx) {
      GameSfx.hit || GameSfx.magicHit || GameSfx.xpPickup => 45,
      _ => 0,
    };
    final last = _lastPlayedMs[sfx] ?? 0;
    if (minInterval > 0 && now - last < minInterval) return;
    _lastPlayedMs[sfx] = now;

    // Pick a finished/unused voice, or recycle the oldest active voice.
    _WinMmVoice? voice;
    _WinMmVoice oldest = _voices.first;
    for (final candidate in _voices) {
      if (!candidate.prepared || (candidate.hdr.ref.dwFlags & _whdrDone) != 0) {
        voice = candidate;
        break;
      }
      if (candidate.lastUsedMs < oldest.lastUsedMs) {
        oldest = candidate;
      }
    }
    if (voice == null) {
      voice = oldest;
      _waveOutReset!(voice.handle);
    }

    final hdrSize = sizeOf<_WaveHdr>();
    if (voice.prepared && (voice.hdr.ref.dwFlags & _whdrPrepared) != 0) {
      _waveOutUnprepareHeader!(voice.handle, voice.hdr, hdrSize);
      voice.prepared = false;
    }

    final byteLength = clip.pcmBytes.length;
    if (voice.buffer == null || voice.bufferCapacity < byteLength) {
      if (voice.buffer != null) calloc.free(voice.buffer!);
      voice.buffer = calloc<Uint8>(byteLength);
      voice.bufferCapacity = byteLength;
    }

    // Scale 16-bit PCM samples by volume in Dart so hardware channel volume
    // doesn't interfere with other apps or devices.
    final vol = volume.clamp(0.0, 1.0);
    final dst = voice.buffer!.asTypedList(byteLength);
    if (vol >= 0.99 || clip.bitsPerSample != 16) {
      dst.setAll(0, clip.pcmBytes);
    } else {
      final srcSamples = clip.pcmBytes.buffer.asInt16List(
        clip.pcmBytes.offsetInBytes,
        byteLength ~/ 2,
      );
      final dstSamples = dst.buffer.asInt16List(0, byteLength ~/ 2);
      for (var i = 0; i < srcSamples.length; i++) {
        dstSamples[i] = (srcSamples[i] * vol).round().clamp(-32768, 32767);
      }
    }

    voice.hdr.ref
      ..lpData = voice.buffer!
      ..dwBufferLength = byteLength
      ..dwBytesRecorded = 0
      ..dwUser = 0
      ..dwFlags = 0
      ..dwLoops = 0
      ..lpNext = nullptr
      ..reserved = 0;

    if (_waveOutPrepareHeader!(voice.handle, voice.hdr, hdrSize) == 0) {
      voice.prepared = true;
      voice.lastUsedMs = now;
      _waveOutWrite!(voice.handle, voice.hdr, hdrSize);
    }
  }

  _ParsedWav? _parseWav(Uint8List bytes) {
    if (bytes.length < 44) return null;
    final bd = ByteData.sublistView(bytes);
    // Verify 'RIFF' and 'WAVE'
    if (bd.getUint32(0, Endian.big) != 0x52494646 ||
        bd.getUint32(8, Endian.big) != 0x57415645) {
      return null;
    }
    var offset = 12;
    int channels = 1;
    int sampleRate = 22050;
    int bitsPerSample = 16;
    while (offset + 8 <= bytes.length) {
      final chunkId = bd.getUint32(offset, Endian.big);
      final chunkSize = bd.getUint32(offset + 4, Endian.little);
      final dataStart = offset + 8;
      if (chunkId == 0x666D7420 && dataStart + 16 <= bytes.length) {
        // 'fmt '
        channels = bd.getUint16(dataStart + 2, Endian.little);
        sampleRate = bd.getUint32(dataStart + 4, Endian.little);
        bitsPerSample = bd.getUint16(dataStart + 14, Endian.little);
      } else if (chunkId == 0x64617461) {
        // 'data'
        final end = (dataStart + chunkSize).clamp(dataStart, bytes.length);
        return _ParsedWav(
          channels: channels,
          sampleRate: sampleRate,
          bitsPerSample: bitsPerSample,
          pcmBytes: Uint8List.sublistView(bytes, dataStart, end),
        );
      }
      offset = dataStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }
    return null;
  }

  @override
  Future<void> dispose() async {
    for (final voice in _voices) {
      _waveOutReset?.call(voice.handle);
      if (voice.prepared) {
        _waveOutUnprepareHeader?.call(
          voice.handle,
          voice.hdr,
          sizeOf<_WaveHdr>(),
        );
      }
      _waveOutClose?.call(voice.handle);
      if (voice.buffer != null) calloc.free(voice.buffer!);
      calloc.free(voice.hdr);
    }
    _voices.clear();
  }
}
