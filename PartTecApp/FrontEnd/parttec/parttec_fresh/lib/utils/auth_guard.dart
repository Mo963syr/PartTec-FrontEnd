import 'package:flutter/material.dart';

import '../screens/auth/auth_page.dart';
import 'session_store.dart';

class AuthGuard {
  const AuthGuard._();

  static Future<bool> requireLogin(
    BuildContext context, {
    required String action,
  }) async {
    final userId = await SessionStore.userId();
    if (userId != null && userId.trim().isNotEmpty) return true;
    if (!context.mounted) return false;

    final shouldLogin = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          icon: const Icon(Icons.lock_outline,
              color: Color(0xFF1565C0), size: 36),
          title: const Text('يلزم تسجيل الدخول'),
          content: Text('سجّل الدخول أو أنشئ حساباً للمتابعة إلى $action.'),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('المتابعة كزائر'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.login),
              label: const Text('تسجيل الدخول'),
            ),
          ],
        ),
      ),
    );

    if (shouldLogin != true || !context.mounted) return false;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AuthPage(clearStackOnSuccess: true),
      ),
    );
    // Actions are retried by the user after authentication, avoiding use of a
    // guest page that may have been replaced during the login flow.
    return false;
  }
}
