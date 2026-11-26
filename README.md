# MEDICASA v1.1 — Aplicación de Inventario y Control de Vencimientos de Botiquín del Hogar

Aplicación móvil multiplataforma (**Flutter + Dart**) respaldada por **Supabase (PostgreSQL + Auth + RLS + Cron + Edge Functions)** y **Firebase Cloud Messaging (FCM)**, desarrollada conforme al **Expediente Técnico y Especificación Maestra de Desarrollo v1.1** y su lámina visual oficial de 22 pantallas.

---

## 1. Decisiones Arquitectónicas y Reglas de Negocio Implementadas

| Regla / Criterio | Especificación v1.1 Implementada |
| :--- | :--- |
| **Pertenencia a hogares** | Máximo **un hogar activo por usuario** (`idx_unique_active_household_per_user` en PostgreSQL). |
| **Administrador único** | Un único administrador activo por hogar (`idx_unique_active_admin_per_household`) y transferencia atómica mediante RPC `transfer_household_admin`. |
| **Control de capacidad** | Validación transaccional con bloqueo `FOR UPDATE` en `accept_household_invitation` para evitar superar `max_members` en aceptaciones concurrentes. |
| **Catálogo global** | Compartido entre todos los hogares, con normalización (`normalize_catalog_text`) sin tildes ni espacios repetidos y diferenciación por presentación y concentración. |
| **Manejo de lotes** | Cada lote se almacena y controla individualmente con su propia cantidad y fecha de vencimiento. |
| **Política de alertas v1.1** | Hitos aprobados: **120, 30, 7 y 0 días** en zona horaria `America/Bogota` por fecha calendario. |
| **Clasificación dinámica** | Calculada dinámicamente (no almacenada estáticamente): **Vigente** ($> 120$ días), **Por vencer** ($1$ a $120$ días), **Vence hoy** ($0$ días), **Vencido** ($< 0$ días). |
| **Idempotencia y fallos push** | Clave única `{inventory_id}:{target_expiration_date}:{milestone_days}:{recipient_user_id}`. Los permisos denegados o tokens inválidos de un integrante no bloquean el envío a los demás. |

---

## 2. Estructura del Proyecto

```text
├── supabase/
│   ├── config.toml
│   ├── migrations/
│   │   ├── 20261114000001_initial_schema.sql          # Tablas principales y auditoría
│   │   ├── 20261114000002_constraints_and_indexes.sql # Índices únicos parciales y triggers
│   │   ├── 20261114000003_transactional_rpcs.sql      # Funciones RPC transaccionales
│   │   ├── 20261114000004_rls_policies.sql            # Políticas RLS restrictivas
│   │   └── 20261114000005_cron_and_expiration_views.sql # Vistas dinámicas America/Bogota
│   ├── functions/
│   │   └── process-expirations/index.ts               # Edge Function diaria + FCM HTTP v1
│   └── tests/
│       └── rls_and_integrity_test.sql                 # Suite SQL de integridad (CP01-CP20)
├── lib/
│   ├── main.dart                                      # Shell de navegación de 5 destinos
│   ├── core/
│   │   ├── config/app_config.dart
│   │   ├── constants/app_colors.dart                  # Paleta oficial (#0D47A1, #00B8A9...)
│   │   ├── constants/app_constants.dart               # Hitos 120/30/7/0 y categorías
│   │   ├── services/medicasa_controller.dart          # Dominio, estado y reglas CP01-CP20
│   │   ├── theme/app_theme.dart                       # Tema Poppins Material 3
│   │   └── utils/expiration_calculator.dart           # Cálculo dinámico America/Bogota
│   ├── shared/
│   │   ├── models/medicasa_models.dart
│   │   └── widgets/
│   │       ├── medicasa_logo.dart                     # Isotipo vectorial (Casa+Cruz+Cápsula)
│   │       └── expiration_status_badge.dart           # Tarjetas e indicadores con icono+texto+color
│   └── features/
│       ├── onboarding/onboarding_screens.dart         # 1. Splash, 2. Bienvenida
│       ├── authentication/auth_screens.dart           # 3. Registro, 4. Login, 5. Recuperación
│       ├── households/household_setup_screens.dart    # 6. Crear hogar, 7. Unirse a hogar
│       ├── dashboard/dashboard_screen.dart            # 8. Panel principal (Dashboard)
│       ├── inventory/inventory_screens.dart           # 9-13. Inventario, Catálogo, Lote, Detalle
│       ├── expiration/upcoming_expirations_screen.dart # 14. Próximos vencimientos, 22. Estados
│       ├── members/members_and_admin_screens.dart     # 15-16. Integrantes/Invitar, 20-21. Admin/Eliminar
│       ├── notifications/notifications_screen.dart    # 17. Historial de notificaciones
│       └── profile/profile_and_settings_screens.dart  # 18. Mi perfil, 19. Configuración
└── test/
    └── medicasa_acceptance_test.dart                  # Pruebas automatizadas CP01-CP20
```

---

## 3. Configuración y Ejecución

### Backend (Supabase)
1. Aplicar las migraciones SQL en orden dentro de tu proyecto Supabase (`supabase db push` o desde el SQL Editor ejecutando `20261114000001` a `20261114000005`).
2. Desplegar la Edge Function:
   ```bash
   supabase functions deploy process-expirations
   ```
3. Configurar las variables secretas de la Edge Function (`FCM_PROJECT_ID`, `FCM_OAUTH_ACCESS_TOKEN`).

### Aplicación Móvil (Flutter)
1. Copiar `.env.example` y pasar las variables públicas al ejecutar:
   ```bash
   flutter pub get
   flutter run --dart-define=SUPABASE_URL=https://tu-proyecto.supabase.co --dart-define=SUPABASE_ANON_KEY=tu-anon-key
   ```
2. Ejecutar las pruebas de criterios de aceptación (`CP01`–`CP20`):
   ```bash
   flutter test
   ```
