import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/costs.dart';
import 'screens/models_list.dart';
import 'screens/more.dart';
import 'screens/overview.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const DiecastApp());
}

class DiecastApp extends StatelessWidget {
  const DiecastApp({super.key});

  static const seed = Color(0xFF3D5A80); // neutral blue; accent is Mehmet's pick later

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Diecast Inventory',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.light),
      darkTheme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.dark),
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
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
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
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.directions_car_filled_outlined,
                  size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text('Diecast Inventory', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: busy ? null : _signIn,
                icon: const Icon(Icons.login),
                label: const Text('Sign in with Google'),
              ),
              if (err != null) ...[
                const SizedBox(height: 16),
                Text(err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ]),
          ),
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
  void dispose() {
    store.dispose();
    super.dispose();
  }

  /// Opens the Models tab with a preset filter (used by Overview tiles and bars).
  void openModels({String? query, Map<String, String>? filters, String? chip, String? sort}) {
    setState(() => tab = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      listKey.currentState?.preset(query: query, filters: filters, chip: chip, sort: sort);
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
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Overview'),
            NavigationDestination(icon: Icon(Icons.view_list_outlined), label: 'Models'),
            NavigationDestination(icon: Icon(Icons.payments_outlined), label: 'Costs'),
            NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
          ],
        ),
      ),
    );
  }
}
