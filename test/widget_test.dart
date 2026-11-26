import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:medicasa/main.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Renderiza el Dashboard principal de MEDICASA y navegación inferior', (WidgetTester tester) async {
    await tester.pumpWidget(const MedicasaApp(startOnHomeShell: true));
    await tester.pumpAndSettle();

    // Verifica que aparece el saludo, hogar e indicadores del Dashboard (Pantalla 8)
    expect(find.textContaining('Hola, Ana'), findsOneWidget);
    expect(find.textContaining('Familia Rodríguez'), findsOneWidget);
    expect(find.text('Productos'), findsOneWidget);
    expect(find.text('Medicamentos'), findsOneWidget);
    expect(find.text('Botiquín'), findsOneWidget);
    expect(find.text('Por vencer'), findsOneWidget);
    expect(find.text('Vencido'), findsOneWidget);

    // Verifica los 5 destinos de la barra inferior (Sección 18.4)
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Inventario'), findsOneWidget);
    expect(find.text('Agregar'), findsOneWidget);
    expect(find.text('Hogar'), findsOneWidget);
    expect(find.text('Perfil'), findsOneWidget);
  });
}
