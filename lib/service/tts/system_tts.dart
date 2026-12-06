import 'dart:async';
import 'dart:io';
import 'package:anx_reader/utils/platform_utils.dart';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/tts/base_tts.dart';
import 'package:anx_reader/service/tts/models/tts_voice.dart';
import 'package:anx_reader/service/tts/tts_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

class SystemTts extends BaseTts {
  static final SystemTts _instance = SystemTts._internal();

  factory SystemTts() {
    return _instance;
  }

  SystemTts._internal();

  final FlutterTts flutterTts = FlutterTts();

  Process? _spdProcess;
  String? _linuxEngine; // 'spd-say', 'espeak-ng', 'espeak', or ''
  bool _linuxEngineChecked = false;

  static const Set<String> _spdVoiceNames = {
    'male1',
    'male2',
    'male3',
    'female1',
    'female2',
    'female3',
    'child_male',
    'child_female',
  };

  Future<String> _resolveLinuxEngine() async {
    if (_linuxEngineChecked) return _linuxEngine ?? '';
    _linuxEngineChecked = true;
    for (final candidate in const ['spd-say', 'espeak-ng', 'espeak']) {
      try {
        final res = await Process.run('which', [candidate]);
        if (res.exitCode == 0 && (res.stdout as String).trim().isNotEmpty) {
          _linuxEngine = candidate;
          return candidate;
        }
      } catch (_) {}
    }
    _linuxEngine = '';
    return '';
  }

  int _mapVolume(double volume) => ((volume * 200) - 100).clamp(-100, 100).toInt();
  int _mapPitch(double pitch) => ((pitch - 1.0) * 100).clamp(-100, 100).toInt();
  int _mapRate(double rate) => ((rate - 1.0) * 100).clamp(-100, 100).toInt();

  int _mapEspeakAmplitude(double volume) => (volume * 200).clamp(0, 200).round();
  int _mapEspeakPitch(double pitch) => (pitch * 50).clamp(0, 99).round();
  int _mapEspeakSpeed(double rate) => (rate * 175).clamp(80, 450).round();

  List<String> _buildLinuxTtsArgs(
      String engine, String text, String voiceName) {
    if (engine == 'spd-say') {
      return [
        '-w',
        '-r',
        _mapRate(rate).toString(),
        '-p',
        _mapPitch(pitch).toString(),
        '-i',
        _mapVolume(volume).toString(),
        if (voiceName.isNotEmpty) ...['-t', voiceName],
        text,
      ];
    }
    // espeak-ng / espeak
    final useVoice =
        voiceName.isNotEmpty && !_spdVoiceNames.contains(voiceName);
    return [
      '-s',
      _mapEspeakSpeed(rate).toString(),
      '-p',
      _mapEspeakPitch(pitch).toString(),
      '-a',
      _mapEspeakAmplitude(volume).toString(),
      if (useVoice) ...['-v', voiceName],
      '--',
      text,
    ];
  }

  Future<void> _stopLinuxProcess() async {
    _spdProcess?.kill();
    _spdProcess = null;
    if (_linuxEngine == 'spd-say') {
      try {
        await Process.run('spd-say', ['-S']);
      } catch (_) {}
    }
  }

  String? _currentVoiceText;
  static String? _prevVoiceText;

  bool restarting = false;

  late Function getHereFunction;
  late Function getNextTextFunction;
  late Function getPrevTextFunction;

  @override
  final ValueNotifier<TtsStateEnum> ttsStateNotifier =
      ValueNotifier<TtsStateEnum>(TtsStateEnum.stopped);

  @override
  void updateTtsState(TtsStateEnum newState) {
    ttsStateNotifier.value = newState;
  }

  bool get isIOS => AnxPlatform.isIOS;
  bool get isAndroid => AnxPlatform.isAndroid;
  bool get isWindows => AnxPlatform.isWindows;
  bool get isWeb => kIsWeb;

  @override
  double get volume => Prefs().ttsVolume;

  @override
  set volume(double volume) {
    Prefs().ttsVolume = volume;
    restart();
  }

  @override
  double get pitch => Prefs().ttsPitch;

  @override
  set pitch(double pitch) {
    Prefs().ttsPitch = pitch;
    restart();
  }

  @override
  double get rate => Prefs().ttsRate;

  @override
  set rate(double rate) {
    Prefs().ttsRate = rate;
    restart();
  }

  @override
  bool get isPlaying => ttsStateNotifier.value == TtsStateEnum.playing;

  @override
  String? get currentVoiceText => _currentVoiceText;

  @override
  Future<void> init(Function getCurrentText, Function getNextText,
      Function getPrevText) async {
    getHereFunction = getCurrentText;
    getNextTextFunction = getNextText;
    getPrevTextFunction = getPrevText;

    if (AnxPlatform.isLinux) {
      return;
    }

    await setAwaitOptions();

    if (isAndroid) {
      await getDefaultEngine();
      await getDefaultVoice();
    }

    flutterTts.setStartHandler(() async {
      updateTtsState(TtsStateEnum.playing);
      if (!isAndroid) {
        return;
      }
      _prevVoiceText = _currentVoiceText;
      _currentVoiceText = await epubPlayerKey.currentState!.ttsPrepare();

      if (_currentVoiceText?.isNotEmpty ?? false) {
        flutterTts.speak(_currentVoiceText!);
      }
    });

    flutterTts.setCompletionHandler(() async {
      if (!isAndroid) {
        return;
      }
      updateTtsState(TtsStateEnum.playing);
      if (_currentVoiceText?.isEmpty ?? true) {
        _currentVoiceText = await getNextText();
        await speak();
      } else {
        await getNextText();
      }
    });
  }

  Future<void> setAwaitOptions() async {
    if (AnxPlatform.isLinux) return;
    await flutterTts.awaitSpeakCompletion(true);
    if (isAndroid) {
      await flutterTts.awaitSynthCompletion(true);
      await flutterTts.setQueueMode(1);
    }
  }

  Future<void> getDefaultEngine() async {
    var engine = await flutterTts.getDefaultEngine;
    if (engine != null) {}
  }

  Future<void> getDefaultVoice() async {
    var voice = await flutterTts.getDefaultVoice;
    if (voice != null) {}
  }

  /// Apply the voice by shortName
  Future<void> _applyVoice(String? voiceShortName) async {
    if (AnxPlatform.isLinux) return;
    if (voiceShortName == null || voiceShortName.isEmpty) {
      return;
    }

    try {
      // Get all voices to find the matching one
      final voices = await flutterTts.getVoices;
      if (voices is List) {
        for (var voice in voices) {
          final map = Map<String, dynamic>.from(voice);
          if (map['name'] == voiceShortName) {
            // flutter_tts setVoice expects a Map with 'name' and 'locale'
            await flutterTts.setVoice({
              'name': map['name'],
              'locale': map['locale'],
            });
            return;
          }
        }
      }
    } catch (e) {
      // Fallback: try to set voice directly (some platforms support this)
      // Ignore errors if voice not found
    }
  }

  /// For testing a specific voice in settings (matching OnlineTts API)
  Future<void> speakWithVoice(String content, String voiceShortName) async {
    await stop();
    if (AnxPlatform.isLinux) {
      final engine = await _resolveLinuxEngine();
      if (engine.isEmpty) {
        updateTtsState(TtsStateEnum.stopped);
        throw StateError(
            'No Linux TTS engine found. Install espeak-ng or speech-dispatcher.');
      }
      updateTtsState(TtsStateEnum.playing);
      try {
        _spdProcess = await Process.start(
          engine,
          _buildLinuxTtsArgs(engine, content, voiceShortName),
        );
        await _spdProcess!.exitCode;
        _spdProcess = null;
        updateTtsState(TtsStateEnum.stopped);
      } catch (e) {
        _spdProcess = null;
        updateTtsState(TtsStateEnum.stopped);
        rethrow;
      }
      return;
    }
    await flutterTts.setVolume(volume);
    await flutterTts.setSpeechRate(rate);
    await flutterTts.setPitch(pitch);
    await _applyVoice(voiceShortName);
    await flutterTts.speak(content);
  }

  @override
  Future<void> speak({String? content}) async {
    await setAwaitOptions();
    if (content != null) {
      _currentVoiceText = content;
    }
    if (_currentVoiceText == null) {
      // getHereFunction() is initTts() — it initialises the JS TTS position
      // but returns void.  Fetch the actual first sentence via getNextTextFunction.
      await getHereFunction();
      _currentVoiceText = await getNextTextFunction();
    }

    // Guard: if still null or empty (e.g. WebView not ready), abort.
    if (_currentVoiceText == null || _currentVoiceText!.isEmpty) {
      return;
    }

    if (AnxPlatform.isLinux) {
      final engine = await _resolveLinuxEngine();
      if (engine.isEmpty) {
        updateTtsState(TtsStateEnum.stopped);
        if (content != null) {
          throw StateError(
              'No Linux TTS engine found. Install espeak-ng or speech-dispatcher.');
        }
        return;
      }
      updateTtsState(TtsStateEnum.playing);
      final voice = SystemTtsProvider().getSelectedVoice();
      try {
        _spdProcess = await Process.start(
          engine,
          _buildLinuxTtsArgs(engine, _currentVoiceText!, voice),
        );

        final exitCode = await _spdProcess!.exitCode;
        _spdProcess = null;

        if (exitCode == 0 && ttsStateNotifier.value == TtsStateEnum.playing) {
          if (content != null && epubPlayerKey.currentState == null) {
            updateTtsState(TtsStateEnum.stopped);
            return;
          }
          _currentVoiceText = await getNextTextFunction();
          speak();
        }
      } catch (e) {
        _spdProcess = null;
        updateTtsState(TtsStateEnum.stopped);
      }
      return;
    }

    await flutterTts.setVolume(volume);
    await flutterTts.setSpeechRate(rate);
    await flutterTts.setPitch(pitch);

    // Apply the saved voice model
    final selectedVoice = SystemTtsProvider().resolveVoice(null);
    await _applyVoice(selectedVoice);

    await flutterTts.speak(_currentVoiceText!);

    if (!isAndroid && ttsStateNotifier.value == TtsStateEnum.playing) {
      if (content != null && epubPlayerKey.currentState == null) {
        updateTtsState(TtsStateEnum.stopped);
        return;
      }
      _currentVoiceText = await getNextTextFunction();
      speak();
    }
  }

  @override
  Future<dynamic> stop() async {
    updateTtsState(TtsStateEnum.stopped);
    if (AnxPlatform.isLinux) {
      await _stopLinuxProcess();
      _currentVoiceText = null;
      return 1;
    }
    final result = await flutterTts.stop();
    _currentVoiceText = null;
    return result;
  }

  @override
  Future<void> pause() async {
    if (AnxPlatform.isLinux) {
      await _stopLinuxProcess();
      updateTtsState(TtsStateEnum.paused);
      return;
    }
    final result = await flutterTts.stop();
    if (result == 1) {
      updateTtsState(TtsStateEnum.paused);
    }
  }

  @override
  Future<void> resume() async {
    if (isAndroid) {
      speak(content: _prevVoiceText);
      return;
    }
    speak(content: _currentVoiceText);
  }

  @override
  Future<void> prev() async {
    if (restarting) {
      return;
    }
    restarting = true;
    await stop();
    _currentVoiceText = await getPrevTextFunction();
    speak();
    restarting = false;
  }

  @override
  Future<void> next() async {
    if (restarting) {
      return;
    }
    restarting = true;
    await stop();
    _currentVoiceText = await getNextTextFunction();
    speak();
    restarting = false;
  }

  @override
  Future<void> restart() async {
    if (restarting) {
      return;
    }
    restarting = true;
    await stop();
    speak();
    restarting = false;
  }

  Future<List<TtsVoice>> _parseEspeakVoices(String engine) async {
    try {
      final result = await Process.run(engine, ['--voices']);
      if (result.exitCode != 0) return [];
      final lines = (result.stdout as String).split('\n');
      final voices = <TtsVoice>[];
      for (var i = 1; i < lines.length; i++) {
        final trimmed = lines[i].trim();
        if (trimmed.isEmpty) continue;
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length < 4) continue;
        final lang = parts[1];
        if (lang == 'variant') continue;
        final ageGender = parts[2];
        final name = parts[3].replaceAll('_', ' ');
        final gender = ageGender.endsWith('/F')
            ? 'female'
            : (ageGender.endsWith('/M') ? 'male' : '');
        voices.add(TtsVoice(
          shortName: lang,
          name: name,
          locale: lang,
          gender: gender,
        ));
      }
      return voices;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<List<TtsVoice>> getVoices() async {
    if (AnxPlatform.isLinux) {
      final engine = await _resolveLinuxEngine();
      if (engine == 'espeak-ng' || engine == 'espeak') {
        final parsed = await _parseEspeakVoices(engine);
        if (parsed.isNotEmpty) return parsed;
      }
      return const [
        TtsVoice(shortName: 'male1', name: 'Male 1', locale: 'en-US', gender: 'male'),
        TtsVoice(shortName: 'male2', name: 'Male 2', locale: 'en-US', gender: 'male'),
        TtsVoice(shortName: 'male3', name: 'Male 3', locale: 'en-US', gender: 'male'),
        TtsVoice(shortName: 'female1', name: 'Female 1', locale: 'en-US', gender: 'female'),
        TtsVoice(shortName: 'female2', name: 'Female 2', locale: 'en-US', gender: 'female'),
        TtsVoice(shortName: 'female3', name: 'Female 3', locale: 'en-US', gender: 'female'),
        TtsVoice(shortName: 'child_male', name: 'Child Male', locale: 'en-US', gender: 'male'),
        TtsVoice(shortName: 'child_female', name: 'Child Female', locale: 'en-US', gender: 'female'),
      ];
    }
    try {
      dynamic voices = await flutterTts.getVoices;
      if (voices is List) {
        return voices.map((e) {
          final map = Map<String, dynamic>.from(e);
          return TtsVoice(
              shortName: map['name'] ?? '',
              name: map['name'] ?? '',
              locale: map['locale']?.replaceAll('_', '-') ?? '',
              gender: map['gender']?.toString().toLowerCase() ?? '',
              rawData: map);
        }).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  @override
  Future<void> dispose() async {
    if (AnxPlatform.isLinux) {
      await _stopLinuxProcess();
      return;
    }
    await flutterTts.stop();
  }
}
