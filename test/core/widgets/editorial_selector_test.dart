import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('EditorialSelectorField searches, selects option, and triggers onAddNew', (
    tester,
  ) async {
    String? selected = 'gaji';
    var addNewCalled = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(useGoogleFonts: false),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Padding(
              padding: const EdgeInsets.all(16),
              child: EditorialSelectorField<String>(
                key: const Key('test_selector'),
                value: selected,
                labelText: 'Kategori',
                searchable: true,
                addNewLabel: 'Tambah kategori baru',
                onAddNew: () async {
                  addNewCalled += 1;
                  return 'custom';
                },
                options: const [
                  EditorialOption(value: 'gaji', label: 'Gaji Barista', badge: 'HPP'),
                  EditorialOption(value: 'gas', label: 'Gas LPG', badge: 'HPP'),
                  EditorialOption(value: 'listrik', label: 'Listrik PLN', badge: 'HPP'),
                  EditorialOption(value: 'custom', label: 'Kemasan Khusus'),
                ],
                onChanged: (v) => setState(() => selected = v),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Gaji Barista'), findsOneWidget);

    await tester.tap(find.byKey(const Key('test_selector')));
    await tester.pumpAndSettle();

    // Filter with search field
    await tester.enterText(find.byType(TextField), 'gas');
    await tester.pumpAndSettle();
    expect(find.text('Gas LPG'), findsOneWidget);
    expect(find.text('Listrik PLN'), findsNothing);

    await tester.tap(find.text('Gas LPG'));
    await tester.pumpAndSettle();
    expect(selected, 'gas');
    expect(find.text('Gas LPG'), findsOneWidget);

    // Reopen and tap addNew footer action
    await tester.tap(find.byKey(const Key('test_selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah kategori baru'));
    await tester.pumpAndSettle();
    expect(addNewCalled, 1);
    expect(selected, 'custom');
  });
}
