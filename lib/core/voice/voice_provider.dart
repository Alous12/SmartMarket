import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'voice_service.dart';

final voiceServiceProvider = Provider<VoiceService>((ref) {
  final service = VoiceService();
  ref.onDispose(service.dispose);
  return service;
});
