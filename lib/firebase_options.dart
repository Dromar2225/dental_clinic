import 'package:firebase_core/firebase_core.dart';

/// Android options from the clinic's Firebase project registration.
/// iOS initialization needs its own GoogleService-Info.plist registration.
class DefaultFirebaseOptions {
  static const android = FirebaseOptions(
    apiKey: 'AIzaSyAM7dogO9Qe2DcEK2SOsI14gnljkKZkqv0',
    appId: '1:536250784344:android:cb296240b311d93ff6082d',
    messagingSenderId: '536250784344',
    projectId: 'my-ghoson-dentalclinic',
    storageBucket: 'my-ghoson-dentalclinic.firebasestorage.app',
  );
}
