import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'firebase_web.dart';
import 'screens/costs.dart';
import 'screens/gallery_page.dart';
import 'screens/models_list.dart';
import 'screens/more.dart';
import 'screens/overview.dart';
import 'screens/scan_page.dart';
import 'screens/update_ui.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: kIsWeb ? webFirebaseOptions : null);
  runApp(const DiecastApp());
}

class DiecastApp extends StatelessWidget {
  const DiecastApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Diecast Garage',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: PL.theme(),
      darkTheme: PL.theme(),
      // On a wide screen (PC browser) keep pages to a readable width.
      builder: (context, child) => ColoredBox(
        color: PL.bg,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: child,
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snap.data;
        if (user == null) return const SignInPage();
        return HomeShell(key: ValueKey(user.uid), uid: user.uid);
      },
    );
  }
}

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  bool busy = false;
  String? err;

  Future<void> _signIn() async {
    setState(() {
      busy = true;
      err = null;
    });
    try {
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
      } else {
        await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider());
      }
    } catch (e) {
      setState(() => err = 'Sign-in failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const CheckeredStrip(),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CarArt(width: 310),
                      const SizedBox(height: 20),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'DIECAST ', style: PL.display(40)),
                            TextSpan(
                              text: 'GARAGE',
                              style: PL.display(40, color: PL.red),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: busy ? null : _signIn,
                        icon: const Icon(Icons.login),
                        label: const Text('Sign in with Google'),
                      ),
                      if (err != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          err!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  final String uid;
  const HomeShell({super.key, required this.uid});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final Store store = Store(widget.uid)..start();
  int tab = 0;
  final listKey = GlobalKey<ModelsListPageState>();

  @override
  void initState() {
    super.initState();
    // Look for a newer version once, a few seconds after start-up.
    if (!kIsWeb) {
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted) UpdateUi.quietCheck(context, store);
      });
    }
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  /// Opens the Models tab with a preset filter (used by Overview tiles and bars).
  void openModels({
    String? query,
    Map<String, String>? filters,
    String? chip,
    String? sort,
    bool focusSearch = false,
  }) {
    setState(() => tab = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      listKey.currentState?.preset(
        query: query,
        filters: filters,
        chip: chip,
        sort: sort,
        focusSearch: focusSearch,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      OverviewPage(onOpenModels: openModels),
      ModelsListPage(key: listKey),
      const GalleryPage(),
      const CostsPage(),
      const MorePage(),
    ];
    return StoreScope(
      store: store,
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 800
            ? _wide(pages)
            : Scaffold(
                body: IndexedStack(index: tab, children: pages),
                bottomNavigationBar: _PitNav(
                  index: tab,
                  onTap: (i) => setState(() => tab = i),
                  onScan: () => ScanPage.start(context, store),
                ),
              ),
      ),
    );
  }

  /// Side rail instead of the bottom bar, for a PC screen.
  Widget _wide(List<Widget> pages) => Scaffold(
    body: Row(
      children: [
        NavigationRail(
          backgroundColor: PL.surface2,
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          labelType: NavigationRailLabelType.all,
          leading: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: FloatingActionButton(
              tooltip: 'Do I have it?',
              backgroundColor: PL.red,
              foregroundColor: Colors.white,
              onPressed: () => ScanPage.start(context, store),
              child: const Icon(Icons.image_search),
            ),
          ),
          destinations: const [
            NavigationRailDestination(
              icon: Icon(Icons.home_outlined),
              label: Text('Overview'),
            ),
            NavigationRailDestination(
              icon: Icon(Icons.view_list_outlined),
              label: Text('Models'),
            ),
            NavigationRailDestination(
              icon: Icon(Icons.photo_library_outlined),
              label: Text('Gallery'),
            ),
            NavigationRailDestination(
              icon: Icon(Icons.bar_chart_outlined),
              label: Text('Costs'),
            ),
            NavigationRailDestination(
              icon: Icon(Icons.more_horiz),
              label: Text('More'),
            ),
          ],
        ),
        const VerticalDivider(width: 1, color: PL.border),
        Expanded(
          child: IndexedStack(index: tab, children: pages),
        ),
      ],
    ),
  );
}

class _PitNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onScan;
  const _PitNav({
    required this.index,
    required this.onTap,
    required this.onScan,
  });

  @override
  Widget build(BuildContext context) {
    Widget item(int i, IconData icon, String label) {
      final sel = i == index;
      return Expanded(
        child: InkWell(
          onTap: () => onTap(i),
          child: SizedBox(
            height: 64,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: sel ? PL.red : PL.muted, size: 24),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: sel ? PL.red : PL.muted,
                    fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: PL.surface2,
        border: Border(top: BorderSide(color: PL.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              item(0, Icons.home_outlined, 'Overview'),
              item(1, Icons.view_list_outlined, 'Models'),
              item(2, Icons.photo_library_outlined, 'Gallery'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  child: Material(
                    color: PL.red,
                    shape: const CircleBorder(),
                    elevation: 6,
                    shadowColor: PL.red,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onScan,
                      child: const SizedBox(
                        width: 56,
                        height: 56,
                        child: Icon(
                          Icons.photo_camera_outlined,
                          color: Colors.white,
                          size: 28,
                          semanticLabel: 'Scan',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              item(3, Icons.bar_chart_outlined, 'Costs'),
              item(4, Icons.more_horiz, 'More'),
            ],
          ),
        ),
      ),
    );
  }
}
