import "package:flutter/material.dart";

import "state/app_store.dart";
import "ui/screens/home_screen.dart";
import "ui/screens/operations_screen.dart";
import "ui/screens/products_screen.dart";
import "ui/screens/profile_screen.dart";
import "ui/screens/scanner_screen.dart";
import "ui/theme.dart";
import "ui/widgets.dart";

class VictoriaApp extends StatefulWidget {
  const VictoriaApp({super.key});

  @override
  State<VictoriaApp> createState() => _VictoriaAppState();
}

class _VictoriaAppState extends State<VictoriaApp> {
  late final AppStore store = AppStore();

  @override
  void initState() {
    super.initState();
    store.init();
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: MaterialApp(
        title: "VS Inventory",
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const RootShell(),
      ),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int index = 0;
  AppStore? _store;
  String? _lastToast;

  Widget _pageFor(int value) {
    return switch (value) {
      0 => const HomeScreen(),
      1 => const ProductsScreen(),
      2 => const ScannerPage(),
      3 => const OperationsScreen(),
      _ => const ProfileScreen(),
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.of(context);
    if (_store != store) {
      _store?.removeListener(_onStoreChanged);
      _store = store;
      _store!.addListener(_onStoreChanged);
    }
  }

  void _onStoreChanged() {
    final toast = _store?.toast;
    if (toast != null && toast != _lastToast && mounted) {
      _lastToast = toast;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(toast)));
      _store?.clearToast();
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStoreChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);

    if (store.loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppColors.accent)),
      );
    }

    if (store.error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: AppColors.accent),
                const SizedBox(height: 12),
                const Text("Не удалось открыть базу", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 8),
                Text(store.error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: _pageFor(index),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: "Главная"),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: "Товары",
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner),
            selectedIcon: Icon(Icons.qr_code_scanner),
            label: "Сканер",
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: "Операции",
          ),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: "Профиль"),
        ],
      ),
    );
  }
}
