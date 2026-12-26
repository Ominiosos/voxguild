import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;

  external Pointer<Uint8> pbData;
}

typedef _CryptProtectDataNative = Int32 Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Utf16> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  Uint32 dwFlags,
  Pointer<_DataBlob> pDataOut,
);
typedef _CryptProtectDataDart = int Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Utf16> szDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  int dwFlags,
  Pointer<_DataBlob> pDataOut,
);

typedef _CryptUnprotectDataNative = Int32 Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Pointer<Utf16>> ppszDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  Uint32 dwFlags,
  Pointer<_DataBlob> pDataOut,
);
typedef _CryptUnprotectDataDart = int Function(
  Pointer<_DataBlob> pDataIn,
  Pointer<Pointer<Utf16>> ppszDataDescr,
  Pointer<_DataBlob> pOptionalEntropy,
  Pointer<Void> pvReserved,
  Pointer<Void> pPromptStruct,
  int dwFlags,
  Pointer<_DataBlob> pDataOut,
);

typedef _LocalFreeNative = Pointer<Void> Function(Pointer<Void> hMem);
typedef _LocalFreeDart = Pointer<Void> Function(Pointer<Void> hMem);

/// Hardware/OS user-bound credential encryption on Windows via Win32 DPAPI (`crypt32.dll`).
/// Prevents stolen `shared_preferences.json` files from exposing session JWTs on other machines
/// or other OS user accounts, and adds application-specific entropy.
class DpapiSecureStore {
  static const String _prefix = 'dpapi:v1:';
  static const int _cryptProtectUiForbidden = 0x1;
  static final List<int> _entropyBytes = utf8.encode('VoxGuild::LocalVault::v1');

  static DynamicLibrary? _crypt32;
  static DynamicLibrary? _kernel32;
  static _CryptProtectDataDart? _protectFn;
  static _CryptUnprotectDataDart? _unprotectFn;
  static _LocalFreeDart? _localFreeFn;

  static bool get isSupported => Platform.isWindows;

  static void _ensureLoaded() {
    if (!Platform.isWindows || _protectFn != null) return;
    _crypt32 = DynamicLibrary.open('crypt32.dll');
    _kernel32 = DynamicLibrary.open('kernel32.dll');
    _protectFn =
        _crypt32!.lookupFunction<_CryptProtectDataNative, _CryptProtectDataDart>('CryptProtectData');
    _unprotectFn = _crypt32!
        .lookupFunction<_CryptUnprotectDataNative, _CryptUnprotectDataDart>('CryptUnprotectData');
    _localFreeFn = _kernel32!.lookupFunction<_LocalFreeNative, _LocalFreeDart>('LocalFree');
  }

  static String protectString(String plainText) {
    if (plainText.isEmpty || !Platform.isWindows) return plainText;
    _ensureLoaded();

    final plainBytes = utf8.encode(plainText);
    return using((arena) {
      final inPtr = arena<Uint8>(plainBytes.length);
      inPtr.asTypedList(plainBytes.length).setAll(0, plainBytes);

      final entPtr = arena<Uint8>(_entropyBytes.length);
      entPtr.asTypedList(_entropyBytes.length).setAll(0, _entropyBytes);

      final inBlob = arena<_DataBlob>()
        ..ref.cbData = plainBytes.length
        ..ref.pbData = inPtr;
      final entBlob = arena<_DataBlob>()
        ..ref.cbData = _entropyBytes.length
        ..ref.pbData = entPtr;
      final outBlob = arena<_DataBlob>();

      final ok = _protectFn!(
        inBlob,
        nullptr,
        entBlob,
        nullptr,
        nullptr,
        _cryptProtectUiForbidden,
        outBlob,
      );

      if (ok == 0 || outBlob.ref.pbData == nullptr || outBlob.ref.cbData <= 0) {
        throw StateError('Falha ao criptografar credencial via Windows DPAPI.');
      }

      try {
        final encrypted = Uint8List.fromList(
          outBlob.ref.pbData.asTypedList(outBlob.ref.cbData),
        );
        return '$_prefix${base64Encode(encrypted)}';
      } finally {
        _localFreeFn!(outBlob.ref.pbData.cast<Void>());
      }
    });
  }

  static String? unprotectString(String storedValue) {
    if (storedValue.isEmpty) return null;
    if (!storedValue.startsWith(_prefix)) {
      return storedValue;
    }
    if (!Platform.isWindows) return null;
    _ensureLoaded();

    final b64 = storedValue.substring(_prefix.length);
    Uint8List cipherBytes;
    try {
      cipherBytes = base64Decode(b64);
    } catch (_) {
      return null;
    }
    if (cipherBytes.isEmpty) return null;

    return using((arena) {
      final inPtr = arena<Uint8>(cipherBytes.length);
      inPtr.asTypedList(cipherBytes.length).setAll(0, cipherBytes);

      final entPtr = arena<Uint8>(_entropyBytes.length);
      entPtr.asTypedList(_entropyBytes.length).setAll(0, _entropyBytes);

      final inBlob = arena<_DataBlob>()
        ..ref.cbData = cipherBytes.length
        ..ref.pbData = inPtr;
      final entBlob = arena<_DataBlob>()
        ..ref.cbData = _entropyBytes.length
        ..ref.pbData = entPtr;
      final outBlob = arena<_DataBlob>();

      final ok = _unprotectFn!(
        inBlob,
        nullptr,
        entBlob,
        nullptr,
        nullptr,
        _cryptProtectUiForbidden,
        outBlob,
      );

      if (ok == 0 || outBlob.ref.pbData == nullptr) {
        return null;
      }

      try {
        final clearBytes = Uint8List.fromList(
          outBlob.ref.pbData.asTypedList(outBlob.ref.cbData),
        );
        return utf8.decode(clearBytes);
      } catch (_) {
        return null;
      } finally {
        _localFreeFn!(outBlob.ref.pbData.cast<Void>());
      }
    });
  }

  static Future<void> writeSecret(SharedPreferences prefs, String key, String plainValue) async {
    final protected = Platform.isWindows ? protectString(plainValue) : plainValue;
    await prefs.setString(key, protected);
  }

  static Future<String?> readSecret(SharedPreferences prefs, String key) async {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;

    if (raw.startsWith(_prefix)) {
      final clear = unprotectString(raw);
      if (clear == null) {
        // Unreadable/tampered DPAPI payload from another user or machine — purge immediately.
        await prefs.remove(key);
      }
      return clear;
    }

    // Seamless one-time migration of legacy plaintext tokens into Windows DPAPI vault
    if (Platform.isWindows) {
      try {
        await writeSecret(prefs, key, raw);
      } catch (_) {}
    }
    return raw;
  }
}

/// Scrubs JWTs, HMAC media signatures, and Bearer headers from exceptions and UI alerts
/// so users never accidentally leak credentials in screenshots or bug reports.
class SecuritySanitizer {
  static final RegExp _queryTokenRe =
      RegExp(r'(token|sig|secret|password)=([^&\s#"' "'" r']+)', caseSensitive: false);
  static final RegExp _bearerRe =
      RegExp(r'Bearer\s+[A-Za-z0-9._~+/-]+=*', caseSensitive: false);
  static final RegExp _jwtRe =
      RegExp(r'eyJ[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{6,}');

  static String redact(Object? input) {
    if (input == null) return '';
    var text = input.toString().replaceFirst('Exception: ', '').trim();
    text = text.replaceAllMapped(_queryTokenRe, (m) => '${m.group(1)}=[PROTEGIDO]');
    text = text.replaceAll(_bearerRe, 'Bearer [PROTEGIDO]');
    text = text.replaceAll(_jwtRe, '[TOKEN_PROTEGIDO]');
    return text;
  }
}
