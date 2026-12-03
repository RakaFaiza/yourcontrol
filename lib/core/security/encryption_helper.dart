import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;

class EncryptionHelper {
  EncryptionHelper();

  static final Random _secureRandom = Random.secure();

  String generateRandomBase64(int length) {
    if (length <= 0) {
      throw ArgumentError.value(
        length,
        'length',
        'Panjang harus lebih dari 0.',
      );
    }
    final bytes = Uint8List.fromList(
      List<int>.generate(length, (_) => _secureRandom.nextInt(256)),
    );
    return base64Encode(bytes);
  }

  Uint8List _deriveKey(String pinOrPassword, String saltBase64) {
    if (pinOrPassword.isEmpty) {
      throw ArgumentError.value(
        pinOrPassword,
        'pinOrPassword',
        'PIN atau password wajib diisi.',
      );
    }
    final digest = sha256.convert(utf8.encode('$pinOrPassword$saltBase64'));
    return Uint8List.fromList(digest.bytes);
  }

  String encryptText(
    String plainText,
    String pinOrPassword,
    String saltBase64,
    String ivBase64,
  ) {
    final keyBytes = _deriveKey(pinOrPassword, saltBase64);
    final authenticatedPayload = jsonEncode({
      'content': plainText,
      'mac': Hmac(sha256, keyBytes).convert(utf8.encode(plainText)).toString(),
    });
    final encrypter = encrypt.Encrypter(
      encrypt.AES(encrypt.Key(keyBytes), mode: encrypt.AESMode.cbc),
    );
    return encrypter
        .encrypt(authenticatedPayload, iv: encrypt.IV.fromBase64(ivBase64))
        .base64;
  }

  String? decryptText(
    String cipherBase64,
    String pinOrPassword,
    String saltBase64,
    String ivBase64,
  ) {
    try {
      final keyBytes = _deriveKey(pinOrPassword, saltBase64);
      final encrypter = encrypt.Encrypter(
        encrypt.AES(encrypt.Key(keyBytes), mode: encrypt.AESMode.cbc),
      );
      final decryptedPayload = encrypter.decrypt(
        encrypt.Encrypted.fromBase64(cipherBase64),
        iv: encrypt.IV.fromBase64(ivBase64),
      );
      final payload = jsonDecode(decryptedPayload) as Map<String, dynamic>;
      final content = payload['content'] as String;
      final storedMac = payload['mac'] as String;
      final expectedMac = Hmac(
        sha256,
        keyBytes,
      ).convert(utf8.encode(content)).toString();

      if (!_constantTimeEquals(storedMac, expectedMac)) return null;
      return content;
    } on Object {
      // CBC padding errors, malformed ciphertext, and wrong credentials all
      // resolve to the same locked result; the payload MAC rejects valid padding.
      return null;
    }
  }

  bool _constantTimeEquals(String left, String right) {
    if (left.length != right.length) return false;
    var difference = 0;
    for (var index = 0; index < left.length; index++) {
      difference |= left.codeUnitAt(index) ^ right.codeUnitAt(index);
    }
    return difference == 0;
  }
}
