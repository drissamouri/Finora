import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const finoraStorage = FlutterSecureStorage(
  iOptions: IOSOptions(accountName: 'com.drissamouri.finora'),
  mOptions: MacOsOptions(
    accountName: 'com.drissamouri.finora',
    usesDataProtectionKeychain: false,
  ),
);
