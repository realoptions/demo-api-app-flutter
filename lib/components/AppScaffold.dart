import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:realoptions/blocs/api/api_bloc.dart';
import 'package:realoptions/blocs/constraints/constraints_bloc.dart';
import 'package:realoptions/blocs/constraints/constraints_events.dart';
import 'package:realoptions/blocs/constraints/constraints_state.dart';
import 'package:realoptions/blocs/options/options_bloc.dart';
import 'package:realoptions/blocs/density/density_bloc.dart';
import 'package:realoptions/blocs/select_model/select_model_bloc.dart';
import 'package:realoptions/services/finside_service.dart';
import 'package:flutter/material.dart';
import 'package:realoptions/models/pages.dart';
import 'package:realoptions/components/OptionsAppBar.dart';
import 'package:realoptions/pages/form.dart';
import 'package:realoptions/pages/options.dart';
import 'package:realoptions/pages/density.dart';
import 'package:realoptions/components/ShowBadge.dart' as badge;
import 'package:realoptions/models/models.dart';
import 'package:realoptions/blocs/select_page/select_page_bloc.dart';
import 'package:realoptions/blocs/form/form_bloc.dart';

/// The signed-in shell: the API service, the tab bar, and the three pages.
///
/// Stateful on purpose. The service and the two long-lived blocs used to be
/// built inside `build`, which meant every rebuild handed `BlocProvider` a
/// brand new `create` closure — and a new closure makes `provider` dispose the
/// old value and build a new one. So a model switch (which rebuilt this widget)
/// silently threw away the http client, the tab the user was standing on, and
/// any badge they had earned. Holding them on the [State] instead gives them
/// the lifetime they were always meant to have.
class AppScaffold extends StatefulWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.apiKey,
    this.finside,
  });
  final String title;
  final String apiKey;

  /// The API service, when the caller owns one.
  ///
  /// Left out in production, where this widget builds one from [apiKey] and
  /// closes it along with itself. Injecting one (tests, or a shared client
  /// later) hands the ownership question back to the caller: an injected
  /// service is never closed here.
  final FinsideApi? finside;

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  late final SelectPageBloc _selectPageBloc;
  late ConstraintsBloc _constraintsBloc;

  /// Keeps the constraints in step with the model.
  ///
  /// This is the only place the refetch is triggered, which is the point: this
  /// State owns the [ConstraintsBloc], so "the model is now X" is all that is
  /// needed to know the constraints have to be asked for again. Wiring it at
  /// the pick site instead made the fetch one of the things the app bar had to
  /// remember to do, so a model change from anywhere else - a restored session,
  /// a deep link, a settings screen - left the form rendering the previous
  /// model's parameters under the new model's name, with nothing about it
  /// looking wrong.
  StreamSubscription<Model>? _modelSubscription;

  /// The service this widget created, if it created one.
  FinsideApi? _ownedFinside;

  /// The service everything below reads: the injected one when there is one,
  /// otherwise the lazily built one for the current [AppScaffold.apiKey].
  FinsideApi get _finside =>
      widget.finside ?? (_ownedFinside ??= FinsideApi(apiKey: widget.apiKey));

  @override
  void initState() {
    super.initState();
    _selectPageBloc = SelectPageBloc();
    final SelectModelBloc modelBloc = context.read<SelectModelBloc>();
    _constraintsBloc = _newConstraintsBloc(modelBloc.state);
    // The stream rather than a BlocBuilder: nothing here needs to rebuild, and
    // rebuilding is what used to tear down the blocs along with the tab.
    _modelSubscription = modelBloc.stream.listen((Model model) {
      // The field, not a captured local: a token change swaps the bloc out
      // from under this closure (see didUpdateWidget).
      _constraintsBloc.getConstraints(model);
    });
  }

  ConstraintsBloc _newConstraintsBloc(Model model) => ConstraintsBloc(
        finside: _finside,
        apiBloc: context.read<ApiBloc>(),
      )
        // The first load has to be seeded here: nothing has been picked yet, so
        // no selection change is coming to ask for it.
        ..add(RequestConstraints(model: model));

  @override
  void didUpdateWidget(AppScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sameService = identical(oldWidget.finside, widget.finside);
    if (oldWidget.apiKey == widget.apiKey && sameService) return;
    // A new token means a new service, and the constraints that came through
    // the old one are as good as unknown: ask again, for the model in use now.
    _ownedFinside?.close();
    _ownedFinside = null;
    final old = _constraintsBloc;
    _constraintsBloc =
        _newConstraintsBloc(context.read<SelectModelBloc>().state);
    old.close();
  }

  @override
  void dispose() {
    _modelSubscription?.cancel();
    // Only what this State created. `BlocProvider.value` below deliberately
    // does not close its value, so this is the one place that does.
    _constraintsBloc.close();
    _selectPageBloc.close();
    _ownedFinside?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(providers: [
      // `.value`, because these outlive any single build and are closed in
      // [dispose] — `create` would hand provider the right to close them, and
      // provider would exercise it on the next rebuild.
      BlocProvider<SelectPageBloc>.value(value: _selectPageBloc),
      BlocProvider<ConstraintsBloc>.value(value: _constraintsBloc),
    ], child: WaitForConstraints(finside: _finside, title: widget.title));
  }
}

class WaitForConstraints extends StatelessWidget {
  const WaitForConstraints({
    super.key,
    required this.title,
    required this.finside,
  });
  final String title;
  final FinsideApi finside;
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ConstraintsBloc, ConstraintsState>(
      builder: (BuildContext context, ConstraintsState data) => switch (data) {
        ConstraintsIsFetching() =>
          Scaffold(body: Center(child: CircularProgressIndicator())),
        ConstraintsError(:final constraintsError) =>
          Scaffold(body: Center(child: Text(constraintsError))),
        // The form and both chart blocs need the constraints, so they are
        // provided here rather than re-fetched downstream.
        ConstraintsData(:final constraints) => MultiBlocProvider(
            providers: [
              BlocProvider<OptionsBloc>(
                create: (_) => OptionsBloc(
                    finside: finside,
                    selectPageBloc: context.read<SelectPageBloc>()),
              ),
              BlocProvider<DensityBloc>(
                create: (_) => DensityBloc(
                    finside: finside,
                    selectPageBloc: context.read<SelectPageBloc>()),
              ),
              BlocProvider<FormBloc>(
                create: (_) => FormBloc(constraints: constraints),
              ),
            ],
            child: _Scaffold(title: title),
          ),
      },
    );
  }
}

class _Scaffold extends StatefulWidget {
  const _Scaffold({required this.title});
  final String title;

  @override
  State<_Scaffold> createState() => _ScaffoldState();
}

class _ScaffoldState extends State<_Scaffold> {
  /// The three pages of the shell, allocated once rather than per build.
  ///
  /// This used to be a `_getPages(showBadges)` call run on every build, which
  /// threw away the page bodies and rebuilt every `Icon` just to flip two
  /// badge booleans. Held as `const` instead: the instances are canonicalised,
  /// so a rebuild hands the tree the identical widget and Flutter can skip the
  /// work below it. The badge flag - the only thing that actually varies - is
  /// applied in [_navIcon], on top of the shared icon.
  static const List<PageEntry> _pages = <PageEntry>[
    PageEntry(
      widget: InputForm(),
      icon: Icon(Icons.input),
      text: "Entry",
    ),
    PageEntry(
      widget: ShowDensity(),
      icon: Icon(Icons.show_chart),
      text: "Density",
    ),
    PageEntry(
      widget: ShowOptionPrices(),
      icon: Icon(Icons.scatter_plot),
      text: "Prices",
    ),
  ];

  /// Tabs that carry a "new results" dot. Entry is not one of them - nothing
  /// ever marks it read or unread - so its icon stays unwrapped, exactly as it
  /// was when the badge was baked into the page entry.
  static const Set<int> _badgePages = <int>{DENSITY_PAGE, OPTIONS_PAGE};

  late final PageStorageBucket _bucket;

  @override
  void initState() {
    super.initState();
    // The bucket is mutable storage state: scroll offsets and any other
    // PageStorage reads and writes live in it. It used to be a field on the
    // StatelessWidget, where a new widget instance at any time would drop it
    // (or, if the instance was reused, quietly share it) - a StatelessWidget
    // has no place to keep it.
    _bucket = PageStorageBucket();
  }

  Widget _navIcon(int index, List<bool> showBadges) {
    final Widget icon = _pages[index].icon;
    if (!_badgePages.contains(index)) {
      return icon;
    }
    return badge.ShowBadge(icon: icon, showBadge: showBadges[index]);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SelectPageBloc, PageState>(
      builder: (context, data) {
        final selectedIndex = data.index;
        final showBadges = data.showBadges;
        return Scaffold(
            appBar: OptionsAppBar(
              title: widget.title,
              choices: MODEL_CHOICES,
            ),
            // IndexedStack, not `_pages[selectedIndex].widget`.
            //
            // Swapping the body for the selected page only looked like a
            // change of view: it *unmounts* the page left behind, so its State
            // — every TextEditingController in the form, every scroll offset —
            // is disposed and re-seeded from the blocs on the way back. Typing
            // a rate, glancing at the density chart and coming back reset the
            // field. IndexedStack keeps all three mounted and paints only the
            // selected one, so switching tabs is now a paint change rather than
            // a rebuild of the world.
            body: PageStorage(
                bucket: _bucket,
                child: IndexedStack(
                  index: selectedIndex,
                  // Built fresh each build, but the entries themselves are the
                  // const widgets in `_pages`, so each child is the identical
                  // widget instance and the mounted subtree is reused.
                  children: [for (final PageEntry e in _pages) e.widget],
                )),
            bottomNavigationBar: BottomNavigationBar(
              items: [
                for (int index = 0; index < _pages.length; index++)
                  BottomNavigationBarItem(
                      icon: _navIcon(index, showBadges),
                      label: _pages[index].text),
              ],
              currentIndex: selectedIndex,
              onTap: (index) => context.read<SelectPageBloc>().setPage(index),
            ));
      },
    );
  }
}
