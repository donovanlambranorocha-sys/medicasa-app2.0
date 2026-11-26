import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/medicasa_controller.dart';
import '../../shared/models/medicasa_models.dart';

/// PANTALLA 15: Listado de integrantes del hogar y acciones de administración.
class HouseholdMembersScreen extends StatelessWidget {
  final MedicasaController controller;
  final VoidCallback onTapInvite;
  final VoidCallback onTapTransferAdmin;
  final VoidCallback onTapDeleteHousehold;
  final VoidCallback? onTapJoinWithCode;

  const HouseholdMembersScreen({
    super.key,
    required this.controller,
    required this.onTapInvite,
    required this.onTapTransferAdmin,
    required this.onTapDeleteHousehold,
    this.onTapJoinWithCode,
  });

  @override
  Widget build(BuildContext context) {
    final household = controller.activeHousehold;
    final members = controller.householdMembers;
    final currentUserId = controller.currentUser?.id;
    final isAdmin = controller.isCurrentUserAdmin;

    if (household == null) {
      return const Center(
        child: Text('No perteneces a ningún hogar activo.'),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Integrantes',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (isAdmin)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, color: AppColors.primaryBlue),
                  onSelected: (value) {
                    if (value == 'transfer') {
                      onTapTransferAdmin();
                    } else if (value == 'delete') {
                      onTapDeleteHousehold();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'transfer',
                      child: Text('Transferir administración'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        'Eliminar hogar',
                        style: TextStyle(color: AppColors.criticalRed),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Cabecera con casa, nombre del hogar y capacidad "4 de 4 personas" (Pantalla 15)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.lightBlueCard,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.home_outlined,
                    color: AppColors.primaryBlue,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        household.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${members.length} de ${household.maxMembers} personas',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView.builder(
              itemCount: members.length,
              itemBuilder: (context, index) {
                final m = members[index];
                final isMe = m.userId == currentUserId;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: m.isAdmin
                          ? AppColors.turquoise.withValues(alpha: 0.18)
                          : AppColors.lightBlueCard,
                      child: Text(
                        m.fullName.characters.first.toUpperCase(),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: m.isAdmin
                              ? AppColors.turquoise
                              : AppColors.primaryBlue,
                        ),
                      ),
                    ),
                    title: Text(
                      isMe ? '${m.fullName} (Tú)' : m.fullName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      m.isAdmin ? 'Administrador' : 'Integrante',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            m.isAdmin ? FontWeight.w600 : FontWeight.w400,
                        color: m.isAdmin
                            ? AppColors.turquoise
                            : AppColors.textSecondary,
                      ),
                    ),
                    trailing: (isAdmin && !m.isAdmin)
                        ? IconButton(
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textSecondary,
                            ),
                            onPressed: () =>
                                _showMemberActionsSheet(context, m),
                          )
                        : null,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: onTapInvite,
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
            label: const Text('Invitar o unir integrante'),
          ),
          if (onTapJoinWithCode != null) ...[
            const SizedBox(height: 6),
            Center(
              child: TextButton.icon(
                onPressed: onTapJoinWithCode,
                icon: const Icon(
                  Icons.vpn_key_outlined,
                  size: 17,
                  color: AppColors.primaryBlue,
                ),
                label: const Text(
                  'Ingresar código para unirse a otro hogar',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showMemberActionsSheet(BuildContext context, HouseholdMember member) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded, color: AppColors.primaryBlue),
              title: Text('Transferir administración a ${member.fullName}'),
              onTap: () {
                Navigator.pop(ctx);
                onTapTransferAdmin();
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined, color: AppColors.criticalRed),
              title: Text(
                'Retirar a ${member.fullName} del hogar',
                style: const TextStyle(color: AppColors.criticalRed),
              ),
              onTap: () {
                Navigator.pop(ctx);
                controller.removeMember(member.userId);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// PANTALLA 16: Invitar integrante mediante código o enlace ("FAM123") y agregar persona directamente.
class InviteMemberScreen extends StatefulWidget {
  final MedicasaController controller;

  const InviteMemberScreen({super.key, required this.controller});

  @override
  State<InviteMemberScreen> createState() => _InviteMemberScreenState();
}

class _InviteMemberScreenState extends State<InviteMemberScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  void _addMemberDirect() {
    setState(() => _error = null);
    try {
      final added = widget.controller.addMemberDirectlyToActiveHousehold(
        fullName: _nameCtrl.text,
        email: _emailCtrl.text,
      );
      _nameCtrl.clear();
      _emailCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${added.fullName} se ha unido al hogar correctamente.'),
          backgroundColor: AppColors.successGreen,
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      setState(
        () => _error = e
            .toString()
            .replaceAll('Bad state: ', '')
            .replaceAll('Invalid argument(s): ', ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final invitations = widget.controller.householdInvitations;
    final activeCode =
        invitations.isNotEmpty ? invitations.first.code : 'FAM123';

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Invitar integrante'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
        child: Column(
          children: [
            const Text(
              'Comparte el código único de tu hogar\npara que otra persona se una con su cuenta:',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                color: AppColors.lightBlueCard,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        const Text(
                          'Código de invitación del hogar',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          activeCode,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.0,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: activeCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Código $activeCode copiado al portapapeles.',
                          ),
                          backgroundColor: AppColors.primaryBlue,
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.copy_rounded,
                      color: AppColors.primaryBlue,
                    ),
                    tooltip: 'Copiar código',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(
                    text:
                        'https://medicasa-pwa-v1-1.netlify.app/?code=$activeCode',
                  ),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Enlace y código $activeCode copiados para compartir.',
                    ),
                    backgroundColor: AppColors.turquoise,
                  ),
                );
              },
              icon: const Icon(Icons.share_outlined, size: 19),
              label: const Text('Compartir enlace'),
            ),
            const SizedBox(height: 8),
            const Text(
              'El código expira en 7 días.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Divider(color: AppColors.borderLight),
            ),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'O unir directamente a un familiar por correo',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Si agregas su correo aquí, cuando esa persona inicie sesión entrará directo a este hogar.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.lightRedCard,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.criticalRed,
                    fontSize: 12,
                  ),
                ),
              ),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                hintText: 'Nombre completo (ej. Laura Rodríguez)',
                prefixIcon: Icon(
                  Icons.person_outline_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                hintText: 'Correo electrónico de la persona',
                prefixIcon: Icon(
                  Icons.mail_outline_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _addMemberDirect,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 46),
                side: const BorderSide(color: AppColors.primaryBlue),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              icon: const Icon(
                Icons.person_add_alt_1_rounded,
                color: AppColors.primaryBlue,
              ),
              label: const Text(
                'Unir persona al hogar ahora',
                style: TextStyle(
                  color: AppColors.primaryBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// PANTALLA 20: Transferir administración a otro integrante del hogar.
class TransferAdminScreen extends StatefulWidget {
  final MedicasaController controller;

  const TransferAdminScreen({super.key, required this.controller});

  @override
  State<TransferAdminScreen> createState() => _TransferAdminScreenState();
}

class _TransferAdminScreenState extends State<TransferAdminScreen> {
  String? _selectedUserId;

  @override
  void initState() {
    super.initState();
    final candidates = widget.controller.householdMembers
        .where((m) => !m.isAdmin)
        .toList();
    if (candidates.isNotEmpty) {
      _selectedUserId = candidates.length > 1
          ? candidates[1].userId // María Torres seleccionada como en la lámina 20
          : candidates.first.userId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final candidates = widget.controller.householdMembers
        .where((m) => !m.isAdmin)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Transferir administración'),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Column(
          children: [
            const Text(
              'Selecciona un integrante para\ntransferirle la administración del hogar.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: candidates.isEmpty
                  ? const Center(
                      child: Text(
                        'No hay otros integrantes en el hogar para transferir el rol.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: candidates.length,
                      itemBuilder: (context, index) {
                        final member = candidates[index];
                        final selected = _selectedUserId == member.userId;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: RadioListTile<String>(
                            value: member.userId,
                            groupValue: _selectedUserId,
                            activeColor: AppColors.successGreen,
                            onChanged: (v) =>
                                setState(() => _selectedUserId = v),
                            secondary: CircleAvatar(
                              backgroundColor: AppColors.lightBlueCard,
                              child: Text(
                                member.fullName.characters.first,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                            ),
                            title: Text(
                              member.fullName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            selected: selected,
                          ),
                        );
                      },
                    ),
            ),
            ElevatedButton(
              onPressed: _selectedUserId == null
                  ? null
                  : () {
                      widget.controller.transferAdministration(_selectedUserId!);
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Administración transferida atómicamente.',
                          ),
                          backgroundColor: AppColors.successGreen,
                        ),
                      );
                    },
              child: const Text('Transferir'),
            ),
          ],
        ),
      ),
    );
  }
}

/// PANTALLA 21: Modal de confirmación explícita para eliminar el hogar.
Future<bool?> showDeleteHouseholdConfirmationDialog(
  BuildContext context, {
  required String householdName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppColors.surfaceWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: AppColors.lightAmberCard,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.warningAmber,
                size: 32,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Eliminar hogar',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Esta acción eliminará el hogar\n$householdName y todo su\ninventario. No se puede deshacer.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      side: const BorderSide(color: AppColors.borderLight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                    child: const Text(
                      'Cancelar',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.criticalRed,
                      minimumSize: const Size(0, 44),
                    ),
                    child: const Text('Eliminar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
