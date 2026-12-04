import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:realoptions/blocs/api/api_bloc.dart';
import 'package:realoptions/blocs/select_model/select_model_bloc.dart';
import 'package:realoptions/components/AppScaffold.dart';
import 'package:realoptions/models/forms.dart';
import 'package:realoptions/models/models.dart';
import 'package:realoptions/models/response.dart';
import '../mocks/api_repository_mock.dart';
import '../mocks/finside_api_mock.dart';
import '../support/form_fixtures.dart';

/// The text a form field is showing, straight off its controller.
///
/// The field is the thing the bug was about: its controller is created by the
/// `TextFormField`'s own State, so it is exactly what a remount throws away.
String fieldText(WidgetTester tester, int index) => tester
    .widget<EditableText>(find.byType(EditableText).at(index))
    .controller
    .text;

Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// Picks a model through the app bar, which is the path a user has.
Future<void> pickModel(WidgetTester tester, String label) async {
  await tester.tap(find.byIcon(Icons.more_vert));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  late MockFinsideService finside;
  late List<InputConstraint> constraints;
  late MockFirebaseAuth auth;
  late MockApiRepository apiRepository;
  late ApiBloc apiBloc;

  setUp(() {
    finside = MockFinsideService();
    constraints = fullHestonConstraints();
    auth = MockFirebaseAuth(signedIn: true);
    apiRepository = MockApiRepository();
    apiBloc = ApiBloc(firebaseAuth: auth, apiRepository: apiRepository);
    when(finside.fetchConstraints(any))
        .thenAnswer((_) => Future.value(constraints));
    when(finside.fetchOptionPrices(any)).thenAnswer((_) => Future.value(
        OptionPrices(
            calls: [ModelResult(value: 4, atPoint: 4)],
            puts: [ModelResult(value: 4, atPoint: 4)])));
    when(finside.fetchDensityAndVaR(any)).thenAnswer((_) => Future.value(
        DensityAndVaR(
            density: [ModelResult(atPoint: 4, value: 3)],
            riskMetrics: VaRResult(valueAtRisk: 0.3, expectedShortfall: 0.4))));
  });

  tearDown(() {
    apiBloc.close();
  });

  Future<void> pumpShell(WidgetTester tester, {String apiKey = "token"}) async {
    await tester.pumpWidget(MaterialApp(
        home: MultiBlocProvider(providers: [
      BlocProvider<ApiBloc>(create: (_) => apiBloc),
      BlocProvider<SelectModelBloc>(create: (_) => SelectModelBloc()),
    ], child: AppScaffold(title: "Hello", apiKey: apiKey, finside: finside))));
    await tester.pumpAndSettle();
  }

  testWidgets('a tab switch leaves the form alone', (tester) async {
    await pumpShell(tester);
    // The market `asset` default, formatted the way the field shows it.
    expect(fieldText(tester, 0), "4.00");
    await tester.enterText(find.byType(TextFormField).first, "2.5");
    await tester.pumpAndSettle();
    await tapTab(tester, 'Density');
    await tapTab(tester, 'Entry');
    expect(fieldText(tester, 0), "2.5");
  });

  testWidgets('a submitted value survives a tab switch', (tester) async {
    await pumpShell(tester);
    await tester.enterText(find.byType(TextFormField).first, "2.5");
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Submit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    await tapTab(tester, 'Prices');
    await tapTab(tester, 'Entry');
    expect(fieldText(tester, 0), "2.5");
  });

  testWidgets('the selected tab survives a model switch', (tester) async {
    await pumpShell(tester);
    await tapTab(tester, 'Density');
    expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .currentIndex,
        1);
    await pickModel(tester, "CGMY");
    expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .currentIndex,
        1);
  });

  testWidgets('a model switch fetches constraints once', (tester) async {
    await pumpShell(tester);
    verify(finside.fetchConstraints("heston")).called(1);
    clearInteractions(finside);
    await pickModel(tester, "CGMY");
    // Exactly one round trip for a switch. It used to be two - the shell asked
    // again on rebuild and the app bar asked on the pick - and the answer that
    // won was whichever came back first.
    verify(finside.fetchConstraints("cgmy")).called(1);
    verifyNever(finside.fetchConstraints("heston"));
  });

  testWidgets('a model change from anywhere refetches the constraints',
      (tester) async {
    await pumpShell(tester);
    clearInteractions(finside);
    // Deliberately not through the app bar: the shell reacts to the model, not
    // to the widget that changed it, which is what stops a restored session or
    // a deep link from rendering one model's parameters under another's name.
    tester
        .element(find.byType(BottomNavigationBar))
        .read<SelectModelBloc>()
        .setModel(const Model(label: "Merton", value: "merton"));
    await tester.pumpAndSettle();
    verify(finside.fetchConstraints("merton")).called(1);
  });

  testWidgets('re-picking the current model fetches nothing', (tester) async {
    await pumpShell(tester);
    clearInteractions(finside);
    await pickModel(tester, "Heston");
    // The model did not change, so there is nothing new to ask for. A listener
    // wired to rebuilds rather than to state changes would fetch here.
    verifyNoMoreInteractions(finside);
  });

  testWidgets('a new api token restarts the service and the fetch',
      (tester) async {
    await pumpShell(tester);
    clearInteractions(finside);
    await pumpShell(tester, apiKey: "fresh-token");
    await tester.pumpAndSettle();
    // The old token's service is gone with it, so the constraints have to be
    // asked for again rather than trusted.
    verify(finside.fetchConstraints("heston")).called(1);
  });
}
