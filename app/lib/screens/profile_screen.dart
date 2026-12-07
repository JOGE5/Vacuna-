import 'package:flutter/material.dart';
import '../core/validators.dart';
import '../core/app_store.dart';
import '../design_system/tokens.dart';
import '../widgets/common.dart';
import '../widgets/form_fields.dart';
import '../widgets/page_shell.dart';
import '../widgets/editor_dialog.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context), u = s.currentUser;
    void info(String title, String text) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
    Future<void> edit() async {
      final v = await editorDialog(
        context,
        'Editar perfil',
        const ['Nombre', 'Correo'],
        initial: {'Nombre': u.name, 'Correo': u.email},
        campos: {
          'Nombre': CampoEditor(
            formatters: Formatos.nombre,
            maxLength: 60,
            capitalization: TextCapitalization.words,
            validator: Validators.fullName,
          ),
          'Correo': CampoEditor(
            keyboard: TextInputType.emailAddress,
            maxLength: 80,
            validator: (valor) =>
                Validators.email(valor) ??
                (s.users.any(
                      (otro) =>
                          otro != u &&
                          otro.email.toLowerCase() ==
                              valor!.trim().toLowerCase(),
                    )
                    ? 'Este correo ya está registrado'
                    : null),
          ),
        },
      );
      if (v != null && context.mounted) {
        u.name = v['Nombre']!;
        u.email = v['Correo']!;
        s.changed();
      }
    }

    return PageShell(
      title: 'Mi perfil',
      back: true,
      navIndex: 3,
      child: Column(
        children: [
          Panel(
            child: Column(
              children: [
                Row(
                  children: [
                    CircleMark(text: u.initials, size: 72),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            u.name,
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            u.role,
                            style: TextStyle(
                              color: context.vp.brand,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Row(
                            children: [
                              Icon(
                                Icons.business_outlined,
                                size: 16,
                                color: context.vp.brand,
                              ),
                              SizedBox(width: 6),
                              Text('Centro San Martín'),
                            ],
                          ),
                          Row(
                            children: [
                              Icon(
                                Icons.mail_outline,
                                size: 16,
                                color: context.vp.brand,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  u.email,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                gap,
                ActionButton('Editar perfil', edit, icon: Icons.edit_outlined),
              ],
            ),
          ),
          _group('Mi cuenta', [
            ListTile(
              leading: Icon(Icons.person_outline, color: context.vp.brand),
              title: const Text('Datos personales'),
              trailing: const Icon(Icons.chevron_right),
              onTap: edit,
            ),
            ListTile(
              leading: Icon(Icons.lock_outline, color: context.vp.brand),
              title: const Text('Cambiar contraseña'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => info(
                'Cambiar contraseña',
                'El cambio de contraseña requiere autenticación real. En esta entrega el acceso es de demostración.',
              ),
            ),
          ]),
          _group('Preferencias', [
            SwitchListTile(
              secondary: Icon(
                Icons.notifications_none,
                color: context.vp.brand,
              ),
              title: const Text('Notificaciones'),
              value: s.notifications,
              onChanged: (v) {
                s.notifications = v;
                s.changed();
              },
            ),
            ListTile(
              leading: Icon(Icons.language, color: context.vp.brand),
              title: const Text('Idioma'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => info(
                'Idioma',
                'Español. Las interfaces de esta entrega están en español.',
              ),
            ),
          ]),
          _group('Ayuda', [
            ListTile(
              leading: Icon(Icons.chat_bubble_outline, color: context.vp.brand),
              title: const Text('Soporte'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => info(
                'Soporte',
                'Consulta README.md para ejecutar la aplicación y probar las validaciones.',
              ),
            ),
            ListTile(
              leading: Icon(Icons.shield_outlined, color: context.vp.brand),
              title: const Text('Privacidad'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => info(
                'Privacidad',
                'Los datos son ficticios y se guardan solo en memoria durante la sesión. No se envían a un servidor.',
              ),
            ),
          ]),
          Panel(
            child: TextButton.icon(
              onPressed: () async {
                final listo = await intentar(
                  context,
                  s.signOut,
                  fallo: 'No se pudo cerrar la sesión. Vuelve a intentarlo.',
                );
                if (listo && context.mounted) {
                  Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false);
                }
              },
              icon: Icon(Icons.logout, color: context.vp.danger.icon),
              label: Text(
                'Cerrar sesión',
                style: TextStyle(
                  color: context.vp.danger.icon,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(String title, List<Widget> rows) => Panel(
    padding: 8,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Builder(
            builder: (context) => Text(
              title,
              style: TextStyle(
                color: context.vp.brand,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        ...rows,
      ],
    ),
  );
}
