import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_theme.dart';
import 'voice_provider.dart';

/// Botón accesible para leer o detener un texto del asistente.
class VoicePlaybackButton extends ConsumerWidget {
  const VoicePlaybackButton({super.key, required this.text, required this.id});

  final String text;
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = ref.watch(voiceServiceProvider);
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final playing = voice.isSpeaking && voice.utteranceId == id;
        return Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            label: playing ? 'Detener lectura' : 'Escuchar respuesta',
            child: TextButton.icon(
              onPressed: () => voice.speak(text, id: id),
              icon: Icon(
                playing ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
                size: 21,
              ),
              label: Text(playing ? 'Detener' : 'Escuchar'),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.green,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ),
        );
      },
    );
  }
}
