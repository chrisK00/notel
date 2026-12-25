import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:pointycastle/digests/sha256.dart';

class SimpleEncryptor {
  static final List<int> _backupMagic = ascii.encode('NOTELBK3');

  static String encode(String plainText, String password) {
    final key = _initKey(password);
    final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.ecb));
    return encrypter.encrypt(plainText).base64;
  }

  static String decrypt(String encryptedBase64, String password) {
    final key = _initKey(password);
    final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.ecb));
    return encrypter.decrypt64(encryptedBase64);
  }

  static Future<Uint8List> encodeBackupAsync(
      String plainText, String password) {
    return compute(
      _encodeBackupWorker,
      (plainText: plainText, password: password),
    );
  }

  static Future<String> decodeBackupAsync(
      Uint8List backupBytes, String password) {
    return compute(
      _decodeBackupWorker,
      (backupBytes: backupBytes, password: password),
    );
  }

  /// Runs [encode] on a background Isolate.
  static Future<String> encodeAsync(String plainText, String password) {
    return compute(_encodeWorker, (plainText: plainText, password: password));
  }

  /// Runs [decrypt] on a background Isolate.
  static Future<String> decryptAsync(String encryptedBase64, String password) {
    return compute(_decryptWorker, (encryptedBase64: encryptedBase64, password: password));
  }

  static String _encodeWorker(({String plainText, String password}) args) {
    return encode(args.plainText, args.password);
  }

  static String _decryptWorker(({String encryptedBase64, String password}) args) {
    return decrypt(args.encryptedBase64, args.password);
  }

  static Uint8List _encodeBackupWorker(
      ({String plainText, String password}) args) {
    final compressed = gzip.encode(utf8.encode(args.plainText));
    final encrypted = _encrypter(args.password).encryptBytes(compressed).bytes;
    return Uint8List.fromList([..._backupMagic, ...encrypted]);
  }

  static String _decodeBackupWorker(
      ({Uint8List backupBytes, String password}) args) {
    final backupBytes = args.backupBytes;
    if (!_hasBackupMagic(backupBytes)) {
      return decrypt(utf8.decode(backupBytes), args.password);
    }

    final encryptedBytes = encrypt.Encrypted(
      Uint8List.sublistView(backupBytes, _backupMagic.length),
    );
    final compressed = _encrypter(args.password).decryptBytes(encryptedBytes);
    return utf8.decode(gzip.decode(compressed));
  }

  static bool _hasBackupMagic(List<int> bytes) {
    if (bytes.length < _backupMagic.length) return false;
    for (var i = 0; i < _backupMagic.length; i++) {
      if (bytes[i] != _backupMagic[i]) return false;
    }
    return true;
  }

  static encrypt.Encrypter _encrypter(String password) {
    return encrypt.Encrypter(
      encrypt.AES(_initKey(password), mode: encrypt.AESMode.ecb),
    );
  }

  static encrypt.Key _initKey(String password) {
    final uint8Password = Uint8List.fromList(utf8.encode(password));
    final digest = SHA256Digest().process(uint8Password);
    return encrypt.Key(digest);
  }
}
