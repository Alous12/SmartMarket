import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Voz local de la aplicación. La IA sigue trabajando con texto: este servicio
/// solo dicta consultas y lee respuestas o indicaciones mediante el dispositivo.
class VoiceService extends ChangeNotifier {
  VoiceService({FlutterTts? tts, SpeechToText? speech})
    : _tts = tts ?? FlutterTts(),
      _speech = speech ?? SpeechToText() {
    _tts.setCompletionHandler(_finishSpeaking);
    _tts.setCancelHandler(_finishSpeaking);
    _tts.setErrorHandler((_) => _finishSpeaking());
  }

  final FlutterTts _tts;
  final SpeechToText _speech;
  bool _speechReady = false;
  bool _initializingSpeech = false;
  bool _speaking = false;
  String? _utteranceId;
  String? _error;

  bool get isListening => _speech.isListening;
  bool get isSpeaking => _speaking;
  String? get utteranceId => _utteranceId;
  String? get error => _error;

  Future<bool> _ensureSpeech() async {
    if (_speechReady) return true;
    if (_initializingSpeech) return false;
    _initializingSpeech = true;
    try {
      _speechReady = await _speech.initialize(
        onStatus: (_) => notifyListeners(),
        onError: (error) {
          _error = _friendlySpeechError(error.errorMsg);
          notifyListeners();
        },
      );
      if (!_speechReady) {
        _error =
            'El reconocimiento de voz no está disponible en este dispositivo.';
      }
      return _speechReady;
    } catch (_) {
      _error = 'No se pudo iniciar el micrófono.';
      return false;
    } finally {
      _initializingSpeech = false;
      notifyListeners();
    }
  }

  Future<void> toggleListening(
    ValueChanged<String> onText, {
    ValueChanged<String>? onFinalText,
  }) async {
    _error = null;
    if (_speech.isListening) {
      await _speech.stop();
      notifyListeners();
      return;
    }
    await stop();
    if (!await _ensureSpeech()) return;
    try {
      var finalResultHandled = false;
      await _speech.listen(
        onResult: (SpeechRecognitionResult result) {
          final text = result.recognizedWords;
          onText(text);
          if (result.finalResult &&
              !finalResultHandled &&
              text.trim().isNotEmpty) {
            finalResultHandled = true;
            onFinalText?.call(text);
          }
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          // Los comandos pueden ser frases completas; el modo de confirmación
          // suele detenerse demasiado pronto en emuladores y teléfonos lentos.
          listenMode: ListenMode.dictation,
          listenFor: const Duration(seconds: 45),
          pauseFor: const Duration(seconds: 6),
          localeId: await _spanishLocale(),
        ),
      );
    } catch (_) {
      _error = 'No se pudo escuchar. Revisa el permiso del micrófono.';
    }
    notifyListeners();
  }

  String _friendlySpeechError(String code) {
    final normalized = code.toLowerCase();
    if (normalized.contains('permission')) {
      return 'SmartMarket no tiene permiso para usar el micrófono.';
    }
    if (normalized.contains('no_match') ||
        normalized.contains('speech_timeout')) {
      return 'No detecté voz. Habla cerca del micrófono y vuelve a intentarlo.';
    }
    if (normalized.contains('audio')) {
      return 'Android no está recibiendo audio del micrófono.';
    }
    if (normalized.contains('network')) {
      return 'El reconocimiento de voz necesita conexión a Internet.';
    }
    if (normalized.contains('busy')) {
      return 'El reconocimiento de voz está ocupado. Inténtalo nuevamente.';
    }
    return 'No se pudo reconocer la voz ($code).';
  }

  Future<String?> _spanishLocale() async {
    final locales = await _speech.locales();
    for (final preferred in const ['es_BO', 'es_ES', 'es_MX']) {
      for (final locale in locales) {
        if (locale.localeId == preferred) return locale.localeId;
      }
    }
    for (final locale in locales) {
      if (locale.localeId.toLowerCase().startsWith('es')) {
        return locale.localeId;
      }
    }
    return null;
  }

  Future<void> speak(String text, {String? id}) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (_speaking && id != null && id == _utteranceId) {
      await stop();
      return;
    }
    try {
      if (_speech.isListening) await _speech.stop();
      await _tts.stop();
      _error = null;
      _speaking = true;
      _utteranceId = id;
      notifyListeners();
      await _tts.setLanguage('es-ES');
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      await _tts.speak(clean);
    } catch (_) {
      _error = 'No se pudo reproducir la voz en este dispositivo.';
      if (_speaking || _utteranceId != null) {
        _finishSpeaking();
      } else {
        notifyListeners();
      }
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {
      _error = 'La voz no está disponible en este dispositivo.';
    }
    if (_speaking || _utteranceId != null) {
      _finishSpeaking();
    } else {
      notifyListeners();
    }
  }

  void _finishSpeaking() {
    if (!_speaking && _utteranceId == null) return;
    _speaking = false;
    _utteranceId = null;
    notifyListeners();
  }

  Future<void> cancelListening() async {
    if (_speech.isListening) await _speech.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_closeSpeech());
    unawaited(_closeTts());
    super.dispose();
  }

  Future<void> _closeSpeech() async {
    try {
      await _speech.cancel();
    } catch (_) {
      // El plugin puede no estar registrado en pruebas o plataformas sin voz.
    }
  }

  Future<void> _closeTts() async {
    try {
      await _tts.stop();
    } catch (_) {
      // El plugin puede no estar registrado en pruebas o plataformas sin voz.
    }
  }
}
