import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

final LocalAuthentication _localAuth = LocalAuthentication();

/// Returns `true` if this device supports biometric authentication
/// (Android/iOS with enrolled biometrics or device credentials).
Future<bool> canUseBunkerBiometrics() async {
  if (!AnxPlatform.isAndroid && !AnxPlatform.isIOS) return false;
  try {
    final canCheck = await _localAuth.canCheckBiometrics;
    final isSupported = await _localAuth.isDeviceSupported();
    return canCheck || isSupported;
  } catch (_) {
    return false;
  }
}

/// Attempts biometric authentication for the Bunker.
Future<bool> authenticateBunkerWithBiometrics() async {
  if (!await canUseBunkerBiometrics()) return false;
  try {
    return await _localAuth.authenticate(
      localizedReason: 'Autentícate para abrir el Búnker',
      options: const AuthenticationOptions(
        stickyAuth: true,
        biometricOnly: false,
      ),
    );
  } catch (_) {
    return false;
  }
}

/// Unified Bunker entry flow:
/// - If no PIN is configured yet, prompts to create one.
/// - If biometrics are enabled on this device, tries biometrics first and
///   falls back to the PIN dialog if cancelled/failed.
Future<bool> unlockBunker(BuildContext context) async {
  if (!Prefs().hasSafePin) {
    return showSetupSafePinDialog(context);
  }
  if (Prefs().bunkerBiometricEnabled) {
    final bioOk = await authenticateBunkerWithBiometrics();
    if (bioOk) return true;
    if (!context.mounted) return false;
  }
  return showUnlockSafeDialog(context);
}

/// Prompts the user to create and confirm a local PIN/password for the Safe.
/// Returns `true` if a PIN was saved, `false` if cancelled.
Future<bool> showSetupSafePinDialog(BuildContext context) async {
  final pinController = TextEditingController();
  final confirmController = TextEditingController();
  String? errorText;
  bool obscure = true;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          void submit() {
            final pin = pinController.text.trim();
            final confirm = confirmController.text.trim();
            if (pin.length < 4) {
              setState(() {
                errorText = 'El PIN debe tener al menos 4 caracteres.';
              });
              return;
            }
            if (pin != confirm) {
              setState(() {
                errorText = 'Los PINs no coinciden.';
              });
              return;
            }
            Prefs().setSafePin(pin);
            Navigator.of(ctx).pop(true);
          }

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.lock_outline),
                SizedBox(width: 8),
                Expanded(child: Text('Configurar Búnker')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Crea un PIN o contraseña local para proteger los libros en tu Búnker.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pinController,
                  obscureText: obscure,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'PIN o contraseña (mín. 4)',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () => setState(() => obscure = !obscure),
                    ),
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmController,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'Confirmar PIN o contraseña',
                    border: const OutlineInputBorder(),
                    errorText: errorText,
                  ),
                  onSubmitted: (_) => submit(),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(L10n.of(ctx).commonCancel),
              ),
              FilledButton(
                onPressed: submit,
                child: Text(L10n.of(ctx).commonSave),
              ),
            ],
          );
        },
      );
    },
  );

  pinController.dispose();
  confirmController.dispose();
  return result == true;
}

/// Prompts the user to enter their Safe PIN to unlock it.
/// Returns `true` if verified, `false` otherwise.
Future<bool> showUnlockSafeDialog(BuildContext context) async {
  final pinController = TextEditingController();
  String? errorText;
  bool obscure = true;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          void submit() {
            if (Prefs().verifySafePin(pinController.text)) {
              Navigator.of(ctx).pop(true);
            } else {
              setState(() {
                errorText = 'PIN incorrecto.';
              });
            }
          }

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.shield_outlined),
                SizedBox(width: 8),
                Expanded(child: Text('Desbloquear Búnker')),
              ],
            ),
            content: TextField(
              controller: pinController,
              obscureText: obscure,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Ingresa tu PIN',
                border: const OutlineInputBorder(),
                errorText: errorText,
                suffixIcon: IconButton(
                  icon: Icon(
                    obscure ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(() => obscure = !obscure),
                ),
              ),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(L10n.of(ctx).commonCancel),
              ),
              FilledButton(
                onPressed: submit,
                child: const Text('Desbloquear'),
              ),
            ],
          );
        },
      );
    },
  );

  pinController.dispose();
  return result == true;
}

/// Ensures a PIN is configured before moving books into the Safe.
Future<bool> ensureSafePinConfigured(BuildContext context) async {
  if (Prefs().hasSafePin) return true;
  return showSetupSafePinDialog(context);
}

/// Prompts the user to verify the current PIN and set a new one.
Future<bool> showChangeSafePinDialog(BuildContext context) async {
  if (Prefs().hasSafePin) {
    final verified = await showUnlockSafeDialog(context);
    if (!verified || !context.mounted) return false;
  }
  return showSetupSafePinDialog(context);
}
