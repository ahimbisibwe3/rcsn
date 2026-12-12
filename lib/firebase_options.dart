// Firebase options for rcsn-app (Android, Windows); regenerate with FlutterFire
// CLI.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.windows:
        if (windows.appId.startsWith('REPLACE_')) {
          throw UnsupportedError(
            'The Windows Firebase app is not registered yet. Replace the '
            'REPLACE_ placeholders in firebase_options.dart.',
          );
        }
        return windows;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCPjOVpEoRUz27nLvViIe3u4XhKv26Hke8',
    appId: '1:451785158608:android:d4fd170abad49c7ca9d3d5',
    messagingSenderId: '451785158608',
    projectId: 'rcsn-app',
    storageBucket: 'rcsn-app.firebasestorage.app',
  );
  // Windows apps register as web apps, hence `web` in the id.
  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBqFaLg_wpQ5cffSoO9yx_jxPF5XAXZ_MM',
    appId: '1:451785158608:web:34adb2fd97610a9fa9d3d5',
    messagingSenderId: '451785158608',
    projectId: 'rcsn-app',
    authDomain: 'rcsn-app.firebaseapp.com',
    storageBucket: 'rcsn-app.firebasestorage.app',
    measurementId: 'G-RXP00M5185',
  );
}
