import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sust_swe_society/features/admin/admin_management_screen.dart';
import 'helpers/mock_api_client.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Granting adminship updates CURRENT ADMINS list immediately',
      (tester) async {
    final server = MockApiServer();
    await server.signInAs('p_gs');

    await tester.pumpWidget(
      ProviderScope(
        overrides: server.providerOverrides(),
        child: const MaterialApp(
          home: AdminManagementScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CURRENT ADMINS'), findsOneWidget);
    expect(find.text('Dr. Karim Uddin'), findsNothing);

    await tester.tap(find.text('Add admin'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Search by name, reg no, or email'),
      'Karim',
    );
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();

    expect(find.text('Dr. Karim Uddin'), findsOneWidget);
    await tester.tap(find.text('Dr. Karim Uddin'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Grant Admin role'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Current password'),
      'Password123!',
    );
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();

    // Newly promoted admin appears in the CURRENT ADMINS list.
    expect(find.text('Dr. Karim Uddin'), findsOneWidget);
    expect(find.text('Dr. Karim Uddin is now an Admin.'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
  });
}
