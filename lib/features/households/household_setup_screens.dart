import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// PANTALLA 6: Crear un hogar (nombre y capacidad máxima con selector - / +).
class CreateHouseholdScreen extends StatefulWidget {
  final void Function(String name, int maxMembers) onCreateHousehold;
  final VoidCallback onSwitchToJoin;

  const CreateHouseholdScreen({
    super.key,
    required this.onCreateHousehold,
    required this.onSwitchToJoin,
  });

  @override
  State<CreateHouseholdScreen> createState() => _CreateHouseholdScreenState();
}

class _CreateHouseholdScreenState extends State<CreateHouseholdScreen> {
  final _nameCtrl = TextEditingController(text: 'Familia Rodríguez');
  int _maxMembers = 4;
  String? _errorMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _errorMessage = null);
    if (_nameCtrl.text.trim().length < 2) {
      setState(() => _errorMessage = 'Ingresa el nombre del hogar.');
      return;
    }
    try {
      widget.onCreateHousehold(_nameCtrl.text.trim(), _maxMembers);
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
          child: Column(
            children: [
              const SizedBox(height: 20),
              // Icono de casa con símbolo '+' en esquina inferior derecha (Pantalla 6)
              SizedBox(
                width: 82,
                height: 82,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.lightBlueCard,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.home_outlined,
                        size: 46,
                        color: AppColors.turquoise,
                      ),
                    ),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(
                          color: AppColors.turquoise,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Crear un hogar',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 26),
              if (_errorMessage != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.lightRedCard,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: AppColors.criticalRed, fontSize: 12.5),
                  ),
                ),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Nombre del hogar',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  hintText: 'Ej. Familia Rodríguez',
                ),
              ),
              const SizedBox(height: 20),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Número de personas',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: _maxMembers > 1
                          ? () => setState(() => _maxMembers--)
                          : null,
                      icon: const Icon(Icons.remove_rounded, color: AppColors.primaryBlue),
                    ),
                    Text(
                      '$_maxMembers',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    IconButton(
                      onPressed: _maxMembers < 50
                          ? () => setState(() => _maxMembers++)
                          : null,
                      icon: const Icon(Icons.add_rounded, color: AppColors.primaryBlue),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Incluye al administrador',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: _submit,
                child: const Text('Crear hogar'),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: widget.onSwitchToJoin,
                child: const Text(
                  '¿Tienes un código de invitación? Unirse a un hogar',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// PANTALLA 7: Unirse a un hogar mediante código de invitación.
class JoinHouseholdScreen extends StatefulWidget {
  final void Function(String code) onJoinHousehold;
  final VoidCallback onSwitchToCreate;
  final List<String> availableCodes;

  const JoinHouseholdScreen({
    super.key,
    required this.onJoinHousehold,
    required this.onSwitchToCreate,
    this.availableCodes = const [],
  });

  @override
  State<JoinHouseholdScreen> createState() => _JoinHouseholdScreenState();
}

class _JoinHouseholdScreenState extends State<JoinHouseholdScreen> {
  late final TextEditingController _codeCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(
      text: widget.availableCodes.isNotEmpty
          ? widget.availableCodes.first
          : 'FAM123',
    );
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _error = null);
    final code = _codeCtrl.text.trim();
    if (code.length < 4) {
      setState(() => _error = 'Ingresa un código de invitación válido.');
      return;
    }
    try {
      widget.onJoinHousehold(code);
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
    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
          child: Column(
            children: [
              const SizedBox(height: 24),
              SizedBox(
                width: 82,
                height: 82,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.lightBlueCard,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.groups_outlined,
                        size: 46,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: const BoxDecoration(
                          color: AppColors.turquoise,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.vpn_key_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Unirse a un hogar',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Ingresa el código de invitación\nque te compartió el administrador.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              if (widget.availableCodes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: widget.availableCodes.map((c) {
                    return ActionChip(
                      backgroundColor: AppColors.lightBlueCard,
                      label: Text(
                        'Código: $c',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                      onPressed: () => setState(() => _codeCtrl.text = c),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 20),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.lightRedCard,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.criticalRed, fontSize: 12.5),
                  ),
                ),
              TextField(
                controller: _codeCtrl,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                ),
                decoration: const InputDecoration(
                  hintText: 'Código de invitación',
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _submit,
                child: const Text('Unirme'),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: widget.onSwitchToCreate,
                child: const Text(
                  '¿Deseas crear un nuevo hogar?',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
