// Web demo only: stand-ins for the Android platform channels.
//
// In a browser there is no notification listener, full-screen warning,
// screenshot OCR (ML Kit), on-device speech or share intake: those are
// Kotlin code in android/. These stubs say "not available" so every screen
// falls back to typing, exactly as it does when a phone lacks a feature.
// Android builds never use them (see PausentryApp.webDemo in main.dart).
import '../ui/inputs_api.dart';
import '../ui/message_checks/message_checks_api.dart';

/// Message checks can't run in a browser. [getStatus] fails, so
/// MessageChecksController marks itself unsupported and stays off.
class WebMessageChecksApi implements MessageChecksApi {
  const WebMessageChecksApi();

  Never _unsupported() =>
      throw UnsupportedError('Message checks need the Android app.');

  @override
  Future<MessageCheckStatus> getStatus() async => _unsupported();

  @override
  Future<OpenPayload?> takeLaunchPayload() async => null;

  @override
  Future<void> openAccessSettings() async {}

  @override
  Future<bool> requestPostNotifications() async => false;

  @override
  Future<MessageCheckStatus> setEnabled(bool on) async => _unsupported();

  @override
  Future<MessageCheckStatus> setPaused(bool paused) async => _unsupported();

  @override
  Future<MessageCheckStatus> setApps(List<String> apps) async => _unsupported();

  @override
  Future<void> alertClosed() async {}

  @override
  void setHandlers({
    required void Function() onStateChanged,
    required void Function(OpenPayload payload) onOpen,
  }) {}
}

/// No screenshot reading, speech or full-screen warnings in a browser.
class WebInputsApi implements InputsApi {
  const WebInputsApi();

  @override
  Future<String?> readScreenshot() async => null;

  @override
  Future<bool> speechAvailable() async => false;

  @override
  Future<void> startListening(void Function(SpeechEvent) onEvent) async =>
      onEvent(const SpeechFailed('no_speech'));

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> cancelListening() async {}

  @override
  Future<bool> canFullScreen() async => false;

  @override
  Future<void> openFullScreenSettings() async {}
}
