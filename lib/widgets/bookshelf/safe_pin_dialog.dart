import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:flutter/material.dart';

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
                Expanded(child: Text('Configurar Caja Fuerte')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Crea un PIN o contraseña local para proteger tus libros ocultos.',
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
                Expanded(child: Text('Desbloquear Caja Fuerte')),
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
