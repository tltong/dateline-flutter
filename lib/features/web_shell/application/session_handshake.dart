import '../domain/web_session.dart';

/// A single native session handoff attempt, scoped to the current native UID.
class SessionHandshake {
  SessionHandshake(this.uid);
  final String uid;
  String? _challenge;
  bool _issued = false;
  bool _complete = false;

  bool begin(String challenge) {
    if (_challenge != null || _complete || !validChallenge(challenge)) {
      return false;
    }
    _challenge = challenge;
    return true;
  }

  bool markIssued(String challenge) {
    if (_challenge != challenge || _issued || _complete) return false;
    _issued = true;
    return true;
  }

  bool ready(BridgeEvent event) {
    if (!_issued ||
        _complete ||
        event.type != BridgeEventType.ready ||
        event.challenge != _challenge ||
        event.uid != uid) {
      return false;
    }
    _complete = true;
    return true;
  }
}
