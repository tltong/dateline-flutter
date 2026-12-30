import 'package:cloud_functions/cloud_functions.dart';

/// Uses the current authenticated native Firebase session; callers never provide
/// or forward an ID token. The Functions SDK attaches it to callable requests.
abstract interface class CallableGateway {
  Future<Object?> call(String name, Map<String, Object?> data);
}

class FirebaseCallableGateway implements CallableGateway {
  FirebaseCallableGateway({FirebaseFunctions? functions})
    : _functions =
          functions ?? FirebaseFunctions.instanceFor(region: 'asia-southeast1');

  final FirebaseFunctions _functions;

  @override
  Future<Object?> call(String name, Map<String, Object?> data) async {
    final result = await _functions
        .httpsCallable(
          name,
          options: HttpsCallableOptions(timeout: const Duration(seconds: 20)),
        )
        .call(data);
    return result.data;
  }
}
