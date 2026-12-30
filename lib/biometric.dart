import 'dart:io';
import 'package:local_auth/local_auth.dart';
import 'main.dart';
import 'util.dart';

// Kept outside the database, so it never travels with a backup.
File get bioFile => File('$dbPath.bio');

Future<bool> _auth() async {
  external = true;
  try {
    return await LocalAuthentication().authenticate(localizedReason: 'ورود به حسابداری',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true));
  } finally { external = false; }
}

Future<String?> bioLogin() async {
  if (!await _auth()) return null;
  final name = bioFile.readAsStringSync();
  final role = l.roleOf(name);
  if (role != null) l.user = name;
  return role;
}

Future<void> toggleBio() async {
  if (bioFile.existsSync()) {
    bioFile.deleteSync();
    return;
  }
  if ((await LocalAuthentication().getAvailableBiometrics()).isEmpty) {
    throw StateError('روی این گوشی اثر انگشتی ثبت نشده است');
  }
  if (await _auth()) bioFile.writeAsStringSync(l.user);
}
