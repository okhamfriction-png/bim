import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ajout.dart';
import 'consignes.dart';
import 'courses.dart';
import 'google.dart';
import 'kpi.dart';
import 'panier.dart';
import 'liaison.dart';
import 'liaison_code.dart';
import 'notes.dart';
import 'notes_screen.dart';
import 'notifs.dart';
import 'recap.dart';
import 'screens.dart';
import 'tout.dart';
import 'store.dart';
import 'ui.dart';
import 'url_io.dart' if (dart.library.js_interop) 'url_web.dart';

/// Code de liaison reçu dans l'adresse (…/bim/#relier=bim1.…), lu avant que Flutter ne la touche.
String? _liaisonAtStart;

Future<void> main() async {
  _liaisonAtStart = findLiaison(Uri.base.fragment);
  if (_liaisonAtStart != null) clearUrlFragment();
  WidgetsFlutterBinding.ensureInitialized();
  await store.load();
  await notes.load();
  await courses.load();
  await agendas.load();
  consignes.start();
  runApp(const BimApp());
}

ThemeData _theme(Pal p, Brightness b) => ThemeData(
      useMaterial3: true,
      brightness: b,
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme.fromSeed(seedColor: p.accent, brightness: b).copyWith(
        primary: p.accent,
        onPrimary: p.onAccent,
        surface: p.card,
        onSurface: p.ink,
      ),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.line)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: p.ink, width: 1.5)),
      ),
      // Le fond des feuilles suit le thème, même s'il change pendant qu'une feuille est ouverte.
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: p.card,
          modalBackgroundColor: p.card,
          surfaceTintColor: Colors.transparent),
      snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      dialogTheme: DialogThemeData(
          backgroundColor: p.card,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
      popupMenuTheme: PopupMenuThemeData(
          color: p.card,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.line))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: p.ink,
              textStyle: const TextStyle(fontWeight: FontWeight.w700))),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              foregroundColor: p.ink,
              side: BorderSide(color: p.line, width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.card,
        indicatorColor: p.accent,
        iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(
            color: st.contains(WidgetState.selected) ? p.onAccent : p.sub)),
        height: 66,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStatePropertyAll(
            TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink)),
      ),
    );

class BimApp extends StatelessWidget {
  const BimApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'Bim',
        themeMode: switch (store.themeMode) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          'auto' => store.darkNow ? ThemeMode.dark : ThemeMode.light,
          _ => ThemeMode.system,
        },
        debugShowCheckedModeBanner: false,
        theme: _theme(Pal.light, Brightness.light),
        darkTheme: _theme(Pal.dark, Brightness.dark),
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Shell(),
      ));
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  bool refreshing = false; // le logo synchronise puis recharge
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Ouvert depuis un lien de liaison (…/bim/#relier=bim1.…) : on demande le code court.
    final code = _liaisonAtStart;
    _liaisonAtStart = null;
    if (code != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) sheet(context, ReceiveLinkSheet(code: code));
      });
    }
    _life = AppLifecycleListener(onResume: () {
      store.loadWidgetConfig();
      store.sync();
      notes.sync();
      courses.sync();
      agendas.sync();
      // Les rappels à venir sont posés auprès d'Android : ils sonneront appli fermée.
      syncNotifs(store.reminders);
      consignes.refresh();
    });
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store, notes, consignes, agendas]),
      builder: (context, _) => Scaffold(
        // Les icônes du bas ont leur place à elles, sur le fond de l'appli : l'écran s'arrête
        // au-dessus, rien ne défile jamais derrière elles.
        body: SafeArea(
          bottom: false,
          child: Stack(children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 8, 6),
                  child: Row(children: [
                    // Le logo rafraîchit tout : synchro, puis rechargement de la page sur le web.
                    Tooltip(
                      message: 'Rafraîchir Bim',
                      child: GestureDetector(
                        onTap: refreshing
                            ? null
                            : () async {
                                HapticFeedback.mediumImpact();
                                setState(() => refreshing = true);
                                try {
                                  await Future.wait(
                                      [store.sync(), agendas.sync(), notes.sync(), courses.sync()]);
                                } catch (_) {}
                                reloadPage();
                                if (mounted) setState(() => refreshing = false);
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                          decoration: BoxDecoration(
                              color: p.accent, borderRadius: BorderRadius.circular(10)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('bim',
                                style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -.5,
                                    color: p.onAccent)),
                            const SizedBox(width: 6),
                            refreshing
                                ? SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2.4, color: p.onAccent))
                                : Icon(Icons.refresh_rounded, size: 18, color: p.onAccent),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Où en est la semaine, en un chiffre ; un appui mène au détail.
                    WeekPoints(onTap: () => setState(() => tab = 3)),
                    const Spacer(),
                    if (consignes.all.isNotEmpty)
                      IconButton(
                        tooltip: 'Consignes à l\'agent',
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const ConsignesPage())),
                        icon: Icon(Icons.smart_toy_rounded, color: p.sub),
                      ),
                    if (tab == 2 && notes.unlocked)
                      IconButton(
                        tooltip: 'Nouvelle note',
                        onPressed: () => sheet(context, const NoteSheet()),
                        icon: Icon(Icons.add_circle, color: p.ink, size: 30),
                      ),
                    if (tab == 0)
                      IconButton(
                        tooltip: 'Récap des tâches à venir',
                        onPressed: () => openRecap(context),
                        icon: Icon(Icons.event_note_rounded, color: p.ink, size: 27),
                      ),
                    IconButton(
                      tooltip: 'Réglages',
                      onPressed: () => sheet(context, const SyncSheet()),
                      icon: Icon(Icons.settings_rounded,
                          color: store.syncState == 'error' ? prioColors[0] : p.sub),
                    ),
                  ]),
                ),
                const ConsignesBanner(),
                Expanded(
                  child: Stack(children: [
                    Positioned.fill(
                      // Changer de vue : la nouvelle apparaît en fondu, à peine agrandie.
                      child: Arrive(
                        index: tab,
                        child: IndexedStack(index: tab, children: [
                          // Non const : chaque écran se redessine quand le store change.
                          ToutScreen(key: const ValueKey('tout')),
                          AgendaScreen(key: const ValueKey('agenda')),
                          NotesScreen(key: const ValueKey('notes')),
                          KpiPage(key: const ValueKey('kpi'), tab: true),
                        ]),
                      ),
                    ),
                    // Ce qui défile s'efface juste au-dessus des icônes, au lieu d'être coupé net.
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: dockFade,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [p.bg.withValues(alpha: 0), p.bg],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          const Positioned.fill(child: PanierOverlay()),
          ]),
        ),
        // Les quatre vues et le « + » : des ronds posés sur le fond, sous l'écran, pas par-dessus.
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Center(
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _Dock(index: tab, onTap: (i) => setState(() => tab = i)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Les quatre vues de l'appli, chacune sur son rond, et le « + » qui ajoute.
class _Dock extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _Dock({required this.index, required this.onTap});

  static const _items = [
    (Icons.checklist_rounded, 'Ordre du jour'),
    (Icons.calendar_month_rounded, 'Agenda'),
    (Icons.sticky_note_2_rounded, 'Notes'),
    (Icons.insights_rounded, 'KPI'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    // Pas de barre ni de bloc : chaque icône est seule sur son rond, posée sur l'écran. Le rond
    // choisi se colore en douceur, sans saut.
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, (icon, label)) in _items.indexed)
        Padding(
          padding: EdgeInsets.only(left: i == 0 ? 0 : 16),
          child: Tooltip(
            message: label,
            child: Semantics(
              button: true,
              selected: i == index,
              label: label,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: i == index ? 1 : 0),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                builder: (_, t, _) => Transform.scale(
                  scale: 1 + .06 * t,
                  child: Material(
                    color: Color.lerp(p.card.withValues(alpha: .94), p.accent, t),
                    shape: CircleBorder(
                        side: BorderSide(color: p.line.withValues(alpha: 1 - t))),
                    elevation: 7,
                    shadowColor: const Color(0x66000000),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onTap(i);
                      },
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(icon, size: 25, color: Color.lerp(p.ink, p.onAccent, t)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      const Padding(padding: EdgeInsets.only(left: 16), child: AddDockButton()),
    ]);
  }
}

/// La vue qui arrive : un fondu court, à peine agrandie, comme sur un iPhone. Celle qu'on quitte
/// garde tout (défilement, saisie en cours) : seul l'affichage change.
class Arrive extends StatefulWidget {
  final int index;
  final Widget child;
  const Arrive({required this.index, required this.child, super.key});
  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  late final t = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);

  @override
  void didUpdateWidget(Arrive old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.disableAnimationsOf(context)) c.forward(from: 0);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: t,
        child: ScaleTransition(
            scale: Tween(begin: .985, end: 1.0).animate(t), child: widget.child),
      );
}
