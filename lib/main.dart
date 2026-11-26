import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/constants/app_colors.dart';
import 'core/services/medicasa_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/authentication/auth_screens.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/expiration/upcoming_expirations_screen.dart';
import 'features/households/household_setup_screens.dart';
import 'features/inventory/inventory_screens.dart';
import 'features/members/members_and_admin_screens.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/onboarding/onboarding_screens.dart';
import 'features/profile/profile_and_settings_screens.dart';
import 'shared/models/medicasa_models.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializar Supabase de forma tolerante a fallos sin bloquear el arranque móvil
  if (AppConfig.isSupabaseConfigured) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        anonKey: AppConfig.supabaseAnonKey,
      );
    } catch (e) {
      debugPrint('Supabase init notice: $e');
    }
  }

  runApp(const MedicasaApp(startOnHomeShell: false));
}

enum AppFlowStep {
  splash,
  welcome,
  register,
  login,
  recovery,
  createHousehold,
  joinHousehold,
  homeShell,
}

class MedicasaApp extends StatefulWidget {
  final MedicasaController? controller;
  final bool startOnHomeShell;

  const MedicasaApp({
    super.key,
    this.controller,
    this.startOnHomeShell = true,
  });

  @override
  State<MedicasaApp> createState() => _MedicasaAppState();
}

class _MedicasaAppState extends State<MedicasaApp> {
  late final MedicasaController _controller;
  late AppFlowStep _flowStep;
  final GlobalKey<NavigatorState> _deviceNavKey = GlobalKey<NavigatorState>();
  int _shellTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? MedicasaController();
    if (widget.controller == null) {
      _controller.enableCloudSync();
      _controller.loadPersistedState();
    }
    _flowStep = widget.startOnHomeShell
        ? AppFlowStep.homeShell
        : AppFlowStep.splash;
  }

  void _jumpToOfficialScreen(int screenNumber) {
    // Asegurar que exista hogar semilla cuando se salta a vistas autenticadas
    if (screenNumber >= 8 && _controller.activeHousehold == null) {
      if (_controller.currentUser == null) {
        _controller.signIn(
          email: 'ana.torres@gmail.com',
          password: 'Medicasa2026',
        );
      }
      if (_controller.activeHousehold == null) {
        _controller.createHousehold(name: 'Familia Rodríguez', maxMembers: 4);
      }
    }

    _deviceNavKey.currentState?.popUntil((route) => route.isFirst);

    setState(() {
      switch (screenNumber) {
        case 1:
          _flowStep = AppFlowStep.splash;
          break;
        case 2:
          _flowStep = AppFlowStep.welcome;
          break;
        case 3:
          _flowStep = AppFlowStep.register;
          break;
        case 4:
          _flowStep = AppFlowStep.login;
          break;
        case 5:
          _flowStep = AppFlowStep.recovery;
          break;
        case 6:
          _flowStep = AppFlowStep.createHousehold;
          break;
        case 7:
          _flowStep = AppFlowStep.joinHousehold;
          break;
        case 8:
          _flowStep = AppFlowStep.homeShell;
          _shellTabIndex = 0;
          break;
        case 9:
          _flowStep = AppFlowStep.homeShell;
          _shellTabIndex = 1;
          break;
        case 15:
          _flowStep = AppFlowStep.homeShell;
          _shellTabIndex = 3;
          break;
        case 18:
          _flowStep = AppFlowStep.homeShell;
          _shellTabIndex = 4;
          break;
        default:
          _flowStep = AppFlowStep.homeShell;
          _shellTabIndex = 0;
          break;
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final nav = _deviceNavKey.currentState;
      if (nav == null) return;
      final sampleItem = _controller.catalogItems.length > 2
          ? _controller.catalogItems[2]
          : _controller.catalogItems.first;
      final sampleLot = _controller.householdInventory.isNotEmpty
          ? _controller.householdInventory.first
          : null;

      switch (screenNumber) {
        case 10:
          nav.push(
            MaterialPageRoute(
              builder: (_) => CatalogSearchScreen(
                controller: _controller,
                onSelectCatalogItem: (_) => nav.pop(),
                onCreateNewProduct: (_, __) => _jumpToOfficialScreen(11),
              ),
            ),
          );
          break;
        case 11:
          nav.push(
            MaterialPageRoute(
              builder: (_) => CreateCatalogProductScreen(
                onSaved: (_) => nav.pop(),
              ),
            ),
          );
          break;
        case 12:
          nav.push(
            MaterialPageRoute(
              builder: (_) => RegisterInventoryLotScreen(
                catalogItem: sampleItem,
                onSaveLot: ({
                  required quantity,
                  required unit,
                  lotNumber,
                  expirationDate,
                  location,
                  observations,
                }) {
                  _controller.registerInventoryLot(
                    catalogItem: sampleItem,
                    quantity: quantity,
                    unit: unit,
                    lotNumber: lotNumber,
                    expirationDate: expirationDate,
                    location: location,
                    observations: observations,
                  );
                  nav.pop();
                },
              ),
            ),
          );
          break;
        case 13:
          if (sampleLot != null) {
            nav.push(
              MaterialPageRoute(
                builder: (_) => ProductLotDetailScreen(
                  lot: sampleLot,
                  onEdit: () => _jumpToOfficialScreen(12),
                  onDelete: () {
                    _controller.deleteInventoryLot(sampleLot.id);
                    nav.pop();
                  },
                ),
              ),
            );
          }
          break;
        case 14:
          nav.push(
            MaterialPageRoute(
              builder: (_) => UpcomingExpirationsScreen(
                controller: _controller,
                onTapLot: (_) => _jumpToOfficialScreen(13),
              ),
            ),
          );
          break;
        case 16:
          nav.push(
            MaterialPageRoute(
              builder: (_) => InviteMemberScreen(controller: _controller),
            ),
          );
          break;
        case 17:
          nav.push(
            MaterialPageRoute(
              builder: (_) => NotificationsHistoryScreen(controller: _controller),
            ),
          );
          break;
        case 19:
          nav.push(
            MaterialPageRoute(
              builder: (_) => SettingsScreen(controller: _controller),
            ),
          );
          break;
        case 20:
          nav.push(
            MaterialPageRoute(
              builder: (_) => TransferAdminScreen(controller: _controller),
            ),
          );
          break;
        case 21:
          if (_deviceNavKey.currentContext != null) {
            showDeleteHouseholdConfirmationDialog(
              _deviceNavKey.currentContext!,
              householdName:
                  _controller.activeHousehold?.name ?? 'Familia Rodríguez',
            );
          }
          break;
        case 22:
          nav.push(
            MaterialPageRoute(
              builder: (_) => const StatusAndAlertsReferenceScreen(),
            ),
          );
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'MEDICASA',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            // En teléfonos reales (ancho <= 520) renderiza a pantalla completa.
            // En PC/Escritorio muestra un emulador móvil interactivo de Flutter con las 22 pantallas.
            if (media.size.width <= 520) {
              return child ?? const SizedBox.shrink();
            }
            return _FlutterDesktopMobileEmulatorWrapper(
              child: MediaQuery(
                data: media.copyWith(
                  size: const Size(390, 820),
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          navigatorKey: _deviceNavKey,
          home: _buildCurrentFlowScreen(),
        );
      },
    );
  }

  Widget _buildCurrentFlowScreen() {
    switch (_flowStep) {
      case AppFlowStep.splash:
        return SplashScreen(
          onContinue: () => setState(() => _flowStep = AppFlowStep.welcome),
        );
      case AppFlowStep.welcome:
        return WelcomeScreen(
          onStart: () => setState(() => _flowStep = AppFlowStep.register),
          onSignIn: () => setState(() => _flowStep = AppFlowStep.login),
        );
      case AppFlowStep.register:
        return RegisterScreen(
          onRegister: (name, email, password) {
            _controller.registerUser(
              fullName: name,
              email: email,
              password: password,
            );
            setState(() => _flowStep = AppFlowStep.login);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final ctx = _deviceNavKey.currentContext;
              if (ctx != null) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Cuenta creada correctamente. Ahora inicia sesión con tus datos.',
                    ),
                    backgroundColor: AppColors.successGreen,
                  ),
                );
              }
            });
          },
          onNavigateToLogin: () =>
              setState(() => _flowStep = AppFlowStep.login),
        );
      case AppFlowStep.login:
        return LoginScreen(
          initialEmail: _controller.lastRegisteredEmail,
          onLogin: (email, password) {
            _controller.signIn(email: email, password: password);
            setState(() {
              _flowStep = _controller.activeHousehold != null
                  ? AppFlowStep.homeShell
                  : AppFlowStep.createHousehold;
            });
            // También sincronizar inmediatamente con la nube por si otro celular lo agregó recién
            _controller.pullSharedCloudState().then((_) {
              if (mounted &&
                  _controller.activeHousehold != null &&
                  _flowStep == AppFlowStep.createHousehold) {
                setState(() => _flowStep = AppFlowStep.homeShell);
              }
            });
          },
          onNavigateToRegister: () =>
              setState(() => _flowStep = AppFlowStep.register),
          onNavigateToRecovery: () =>
              setState(() => _flowStep = AppFlowStep.recovery),
        );
      case AppFlowStep.recovery:
        return PasswordRecoveryScreen(
          onBackToLogin: () => setState(() => _flowStep = AppFlowStep.login),
        );
      case AppFlowStep.createHousehold:
        // Si otro dispositivo ya lo unió a un hogar en la nube, entrar automáticamente al hogar
        if (_controller.activeHousehold != null) {
          return MainNavigationShell(
            controller: _controller,
            selectedIndex: _shellTabIndex,
            onTabChanged: (idx) => setState(() => _shellTabIndex = idx),
            onSelectFlowStep: (step) => setState(() => _flowStep = step),
          );
        }
        return CreateHouseholdScreen(
          onCreateHousehold: (name, maxMembers) {
            _controller.createHousehold(name: name, maxMembers: maxMembers);
            setState(() => _flowStep = AppFlowStep.homeShell);
          },
          onSwitchToJoin: () {
            _controller.pullSharedCloudState();
            setState(() => _flowStep = AppFlowStep.joinHousehold);
          },
        );
      case AppFlowStep.joinHousehold:
        return JoinHouseholdScreen(
          availableCodes: _controller.allAvailableInvitationCodes,
          onJoinHousehold: (code) {
            _controller.acceptInvitation(code: code);
            setState(() => _flowStep = AppFlowStep.homeShell);
          },
          onSwitchToCreate: () =>
              setState(() => _flowStep = AppFlowStep.createHousehold),
        );
      case AppFlowStep.homeShell:
        if (_controller.activeHousehold == null) {
          return CreateHouseholdScreen(
            onCreateHousehold: (name, maxMembers) {
              _controller.createHousehold(name: name, maxMembers: maxMembers);
              setState(() => _flowStep = AppFlowStep.homeShell);
            },
            onSwitchToJoin: () =>
                setState(() => _flowStep = AppFlowStep.joinHousehold),
          );
        }
        return MainNavigationShell(
          controller: _controller,
          selectedIndex: _shellTabIndex,
          onTabChanged: (idx) => setState(() => _shellTabIndex = idx),
          onSelectFlowStep: (step) => setState(() => _flowStep = step),
        );
    }
  }
}

/// Emulador móvil limpio (únicamente el teléfono emulado centrado en pantalla).
class _FlutterDesktopMobileEmulatorWrapper extends StatelessWidget {
  final Widget child;

  const _FlutterDesktopMobileEmulatorWrapper({
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE6ECF5),
      body: Center(
        child: Container(
          width: 408,
          height: 848,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(48),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue.withValues(alpha: 0.22),
                blurRadius: 36,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(38),
            child: Column(
              children: [
                // Barra de estado superior del dispositivo móvil
                Container(
                  height: 28,
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '9:41',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Row(
                        children: [
                          Icon(Icons.signal_cellular_alt_rounded, size: 14),
                          SizedBox(width: 4),
                          Icon(Icons.wifi_rounded, size: 14),
                          SizedBox(width: 4),
                          Icon(Icons.battery_full_rounded, size: 14),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra inferior oficial con 5 destinos (Sección 18.4 y Pantallas 8 y 9):
/// 1. Inicio | 2. Inventario | 3. Agregar (acción central) | 4. Hogar | 5. Perfil
class MainNavigationShell extends StatefulWidget {
  final MedicasaController controller;
  final int selectedIndex;
  final void Function(int index) onTabChanged;
  final void Function(AppFlowStep step) onSelectFlowStep;

  const MainNavigationShell({
    super.key,
    required this.controller,
    this.selectedIndex = 0,
    required this.onTabChanged,
    required this.onSelectFlowStep,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  void _openCatalogSearchFlow() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => CatalogSearchScreen(
          controller: widget.controller,
          onSelectCatalogItem: (item) {
            Navigator.of(ctx).pushReplacement(
              MaterialPageRoute(
                builder: (regCtx) => RegisterInventoryLotScreen(
                  catalogItem: item,
                  onSaveLot: ({
                    required quantity,
                    required unit,
                    lotNumber,
                    expirationDate,
                    location,
                    observations,
                  }) {
                    final result = widget.controller.registerInventoryLot(
                      catalogItem: item,
                      quantity: quantity,
                      unit: unit,
                      lotNumber: lotNumber,
                      expirationDate: expirationDate,
                      location: location,
                      observations: observations,
                    );
                    Navigator.of(regCtx).pop();
                    widget.onTabChanged(1);
                    if (widget.controller.lastRegistrationWasAccumulated &&
                        mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppColors.successGreen,
                          content: Text(
                            'Mismas características y vencimiento detectados: se sumaron +$quantity ${unit.toLowerCase()} a ${item.displayName} (Total: ${result.quantity}).',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
            );
          },
          onCreateNewProduct: (initialName, category) {
            Navigator.of(ctx).push(
              MaterialPageRoute(
                builder: (newProdCtx) => CreateCatalogProductScreen(
                  initialName: initialName,
                  initialCategory: category,
                  onSaved: (draft) {
                    final created = widget.controller.createCatalogItem(
                      name: draft.name,
                      genericName: draft.genericName,
                      category: draft.category,
                      presentation: draft.presentation,
                      concentration: draft.concentration,
                      defaultUnit: draft.defaultUnit,
                    );
                    Navigator.of(newProdCtx).pushReplacement(
                      MaterialPageRoute(
                        builder: (regCtx) => RegisterInventoryLotScreen(
                          catalogItem: created,
                          onSaveLot: ({
                            required quantity,
                            required unit,
                            lotNumber,
                            expirationDate,
                            location,
                            observations,
                          }) {
                            widget.controller.registerInventoryLot(
                              catalogItem: created,
                              quantity: quantity,
                              unit: unit,
                              lotNumber: lotNumber,
                              expirationDate: expirationDate,
                              location: location,
                              observations: observations,
                            );
                            Navigator.of(regCtx).pop();
                            Navigator.of(ctx).pop();
                            widget.onTabChanged(1);
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openLotDetail(InventoryLot lot) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (detailCtx) => ProductLotDetailScreen(
          lot: lot,
          onAdjustQuantity: (delta) =>
              widget.controller.adjustInventoryLotQuantity(lot.id, delta),
          onEdit: () {
            Navigator.of(detailCtx).pushReplacement(
              MaterialPageRoute(
                builder: (editCtx) => RegisterInventoryLotScreen(
                  catalogItem: lot.catalogItem,
                  existingLot: lot,
                  onSaveLot: ({
                    required quantity,
                    required unit,
                    lotNumber,
                    expirationDate,
                    location,
                    observations,
                  }) {
                    widget.controller.updateInventoryLot(
                      lotId: lot.id,
                      quantity: quantity,
                      unit: unit,
                      lotNumber: lotNumber,
                      expirationDate: expirationDate,
                      location: location,
                      observations: observations,
                    );
                    Navigator.of(editCtx).pop();
                  },
                ),
              ),
            );
          },
          onDelete: () {
            widget.controller.deleteInventoryLot(lot.id);
            Navigator.of(detailCtx).pop();
          },
        ),
      ),
    );
  }

  void _openExpirations({required bool showExpired}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UpcomingExpirationsScreen(
          controller: widget.controller,
          initialShowExpired: showExpired,
          onTapLot: _openLotDetail,
        ),
      ),
    );
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NotificationsHistoryScreen(
          controller: widget.controller,
        ),
      ),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (widget.selectedIndex) {
      case 0:
        body = DashboardScreen(
          controller: widget.controller,
          onOpenNotifications: _openNotifications,
          onOpenExpiringSoon: () => _openExpirations(showExpired: false),
          onOpenExpired: () => _openExpirations(showExpired: true),
          onOpenInventory: () => widget.onTabChanged(1),
          onOpenHouseholdSettings: _openSettings,
          onOpenLotDetail: _openLotDetail,
        );
        break;
      case 1:
        body = InventoryListScreen(
          controller: widget.controller,
          onTapAddProduct: _openCatalogSearchFlow,
          onTapLot: _openLotDetail,
        );
        break;
      case 3:
        body = HouseholdMembersScreen(
          controller: widget.controller,
          onTapJoinWithCode: () {
            widget.onSelectFlowStep(AppFlowStep.joinHousehold);
          },
          onTapInvite: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => InviteMemberScreen(
                  controller: widget.controller,
                ),
              ),
            );
          },
          onTapTransferAdmin: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => TransferAdminScreen(
                  controller: widget.controller,
                ),
              ),
            );
          },
          onTapDeleteHousehold: () async {
            final name = widget.controller.activeHousehold?.name ?? '';
            final confirmed = await showDeleteHouseholdConfirmationDialog(
              context,
              householdName: name,
            );
            if (confirmed == true) {
              widget.controller.deleteActiveHouseholdConfirmed();
            }
          },
        );
        break;
      case 4:
      default:
        body = UserProfileScreen(
          controller: widget.controller,
          onOpenSettings: _openSettings,
          onSignOut: () {
            widget.controller.signOut();
            widget.onSelectFlowStep(AppFlowStep.splash);
          },
        );
        break;
    }

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(child: body),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceWhite,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SafeArea(
          child: SizedBox(
            height: 66,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.home_rounded,
                    label: 'Inicio',
                    selected: widget.selectedIndex == 0,
                    onTap: () => widget.onTabChanged(0),
                  ),
                ),
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.inventory_2_outlined,
                    label: 'Inventario',
                    selected: widget.selectedIndex == 1,
                    onTap: () => widget.onTabChanged(1),
                  ),
                ),
                // Acción central "Agregar" (Sección 18.4)
                Expanded(
                  child: GestureDetector(
                    onTap: _openCatalogSearchFlow,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryBlue,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Agregar',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.groups_outlined,
                    label: 'Hogar',
                    selected: widget.selectedIndex == 3,
                    onTap: () => widget.onTabChanged(3),
                  ),
                ),
                Expanded(
                  child: _BottomNavItem(
                    icon: Icons.person_outline_rounded,
                    label: 'Perfil',
                    selected: widget.selectedIndex == 4,
                    onTap: () => widget.onTabChanged(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primaryBlue : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
