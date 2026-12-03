import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/costs.dart';
import 'screens/models_list.dart';
import 'screens/more.dart';
import 'screens/overview.dart';
import 'screens/scan_page.dart';
import 'screens/update_ui.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const DiecastApp());
}

class DiecastApp extends StatelessWidget {
  const DiecastApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Diecast Inventory',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: PL.theme(),
      darkTheme: PL.theme(),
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
      await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider());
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
                      const CarArt(width: 260),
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
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) UpdateUi.quietCheck(context, store);
    });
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
      const CostsPage(),
      const MorePage(),
    ];
    return StoreScope(
      store: store,
      child: Scaffold(
        body: IndexedStack(index: tab, children: pages),
        bottomNavigationBar: _PitNav(
          index: tab,
          onTap: (i) => setState(() => tab = i),
          onScan: () => ScanPage.start(context, store),
        ),
      ),
    );
  }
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
              Expanded(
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
              item(2, Icons.bar_chart_outlined, 'Costs'),
              item(3, Icons.more_horiz, 'More'),
            ],
          ),
        ),
      ),
    );
  }
}
