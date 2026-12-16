import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// A Google sign-in failure with a message that is safe to show the user.
class GoogleAuthException implements Exception {
  const GoogleAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A signed-in Google account.
class GoogleAccount {
  const GoogleAccount({required this.email, this.photoUrl = ''});

  final String email;
  final String photoUrl;
}

/// Signs the user in with their Google account through Firebase Auth.
///
/// The web OAuth client of the Firebase project is passed as the server
/// client id: the Android client mints an ID token for it, and Firebase
/// verifies that token. The id is a public client identifier, not a secret.
class GoogleAuthService {
  GoogleAuthService._();

  static final GoogleAuthService instance = GoogleAuthService._();

  static const String _serverClientId =
      '615285327-qul5kk47i32c7abpl71aj6mluv9dsp47.apps.googleusercontent.com';

  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _initialized = true;
  }

  /// Runs the Google account picker and signs in to Firebase.
  ///
  /// Returns the account, or null when the user backed out of the picker.
  /// A real failure throws [GoogleAuthException].
  Future<GoogleAccount?> signIn() async {
    try {
      await _ensureInitialized();
    } catch (_) {
      throw const GoogleAuthException('התחברות לגוגל אינה זמינה במכשיר הזה.');
    }

    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw const GoogleAuthException('ההתחברות לגוגל נכשלה. נסה שוב.');
    }

    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const GoogleAuthException('גוגל לא החזירה אסימון התחברות.');
    }

    try {
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final result = await FirebaseAuth.instance.signInWithCredential(
        credential,
      );
      final user = result.user;
      return GoogleAccount(
        email: user?.email ?? account.email,
        photoUrl: user?.photoURL ?? account.photoUrl ?? '',
      );
    } on FirebaseAuthException catch (error) {
      throw GoogleAuthException(_authMessage(error));
    }
  }

  /// Forgets the Google and Firebase sessions.
  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Not signed in to Google: nothing to clear there.
    }
    await FirebaseAuth.instance.signOut();
  }

  static String _authMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'account-exists-with-different-credential':
        return 'האימייל הזה כבר רשום בדרך התחברות אחרת.';
      case 'network-request-failed':
        return 'אין חיבור לאינטרנט. בדוק את הרשת ונסה שוב.';
      case 'operation-not-allowed':
        return 'ספק ההתחברות של גוגל לא הופעל בפרויקט Firebase.';
      default:
        return 'ההתחברות נכשלה (${error.code}).';
    }
  }
}
