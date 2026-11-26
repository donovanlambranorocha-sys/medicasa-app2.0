import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/medicasa_controller.dart';
import '../expiration/upcoming_expirations_screen.dart';
import '../members/members_and_admin_screens.dart';

/// PANTALLA 18: Perfil de usuario ("Mi perfil").
class UserProfileScreen extends StatelessWidget {
  final MedicasaController controller;
  final VoidCallback onOpenSettings;
  final VoidCallback onSignOut;

  const UserProfileScreen({
    super.key,
    required this.controller,
    required this.onOpenSettings,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final user = controller.currentUser;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Mi perfil',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              IconButton(
                onPressed: onOpenSettings,
                icon: const Icon(
                  Icons.settings_outlined,
                  color: AppColors.primaryBlue,
                ),
                tooltip: 'Configuración',
              ),
            ],
          ),
          const SizedBox(height: 16),
          const CircleAvatar(
            radius: 42,
            backgroundColor: AppColors.lightBlueCard,
            child: Icon(
              Icons.person_rounded,
              size: 48,
              color: AppColors.primaryBlue,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            user?.fullName ?? 'Ana Torres',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            user?.email ?? 'ana.torres@gmail.com',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.edit_outlined,
                    color: AppColors.primaryBlue,
                  ),
                  title: const Text(
                    'Editar perfil',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showEditNameDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.lock_outline_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  title: const Text(
                    'Cambiar contraseña',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Se envió un enlace seguro a tu correo para actualizar la contraseña.',
                        ),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  title: const Text(
                    'Notificaciones',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    (user?.notificationsEnabled ?? true)
                        ? 'Activadas'
                        : 'Desactivadas',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  activeColor: AppColors.successGreen,
                  value: user?.notificationsEnabled ?? true,
                  onChanged: controller.toggleNotifications,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.tune_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  title: const Text(
                    'Configuración del hogar y app',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: onOpenSettings,
                ),
              ],
            ),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: onSignOut,
            icon: const Icon(
              Icons.power_settings_new_rounded,
              color: AppColors.criticalRed,
            ),
            label: const Text(
              'Cerrar sesión',
              style: TextStyle(
                color: AppColors.criticalRed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showEditNameDialog(BuildContext context) {
    final ctrl = TextEditingController(
      text: controller.currentUser?.fullName ?? '',
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar perfil'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Nombre completo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
            onPressed: () {
              controller.updateProfileName(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}

/// PANTALLA 19: Configuración general y del hogar.
class SettingsScreen extends StatelessWidget {
  final MedicasaController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final household = controller.activeHousehold;
    final pushEnabled = controller.currentUser?.notificationsEnabled ?? true;

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Configuración'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            leading: const Icon(Icons.home_outlined, color: AppColors.primaryBlue),
            title: const Text(
              'Hogar',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              household != null
                  ? '${household.name} · Capacidad: ${household.maxMembers}'
                  : 'Sin hogar',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: household == null
                ? null
                : () => _showEditHouseholdDialog(context),
          ),
          const Divider(),
          SwitchListTile(
            secondary: const Icon(
              Icons.notifications_none_rounded,
              color: AppColors.primaryBlue,
            ),
            title: const Text(
              'Notificaciones',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(pushEnabled ? 'Activadas' : 'Desactivadas'),
            activeColor: AppColors.successGreen,
            value: pushEnabled,
            onChanged: controller.toggleNotifications,
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.language_rounded, color: AppColors.primaryBlue),
            title: Text(
              'Idioma',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('Español (Zona horaria: America/Bogota)'),
            trailing: Icon(Icons.chevron_right_rounded),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(
              Icons.swap_horiz_rounded,
              color: AppColors.primaryBlue,
            ),
            title: const Text(
              'Transferir administración',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Cambiar el administrador único del hogar'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TransferAdminScreen(controller: controller),
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(
              Icons.help_outline_rounded,
              color: AppColors.primaryBlue,
            ),
            title: const Text(
              'Estados y política de alertas (120, 30, 7, 0 días)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Guía visual y aviso sanitario'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const StatusAndAlertsReferenceScreen(),
                ),
              );
            },
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.info_outline_rounded, color: AppColors.primaryBlue),
            title: Text(
              'Acerca de MEDICASA',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(AppConfig.appVersion),
          ),
          if (controller.isCurrentUserAdmin && household != null) ...[
            const Divider(),
            ListTile(
              leading: const Icon(
                Icons.delete_forever_outlined,
                color: AppColors.criticalRed,
              ),
              title: const Text(
                'Eliminar hogar',
                style: TextStyle(
                  color: AppColors.criticalRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onTap: () async {
                final confirmed = await showDeleteHouseholdConfirmationDialog(
                  context,
                  householdName: household.name,
                );
                if (confirmed == true && context.mounted) {
                  controller.deleteActiveHouseholdConfirmed();
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  void _showEditHouseholdDialog(BuildContext context) {
    final hh = controller.activeHousehold!;
    final nameCtrl = TextEditingController(text: hh.name);
    int capacity = hh.maxMembers;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Editar hogar'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nombre del hogar'),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Capacidad máxima:'),
                  Row(
                    children: [
                      IconButton(
                        onPressed: capacity > controller.householdMembers.length
                            ? () => setDialogState(() => capacity--)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text(
                        '$capacity',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      IconButton(
                        onPressed: () => setDialogState(() => capacity++),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
              onPressed: () {
                controller.updateHouseholdSettings(
                  name: nameCtrl.text,
                  maxMembers: capacity,
                );
                Navigator.pop(ctx);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
