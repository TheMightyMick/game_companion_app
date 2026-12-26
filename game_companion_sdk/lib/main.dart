import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:maplibre/maplibre.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ui/providers/custom_pin_provider.dart';
import 'ui/theme/app_theme.dart';
import 'ui/screens/splash_screen.dart';
import 'ui/screens/shell_screen.dart';
import 'ui/screens/map_tab.dart';
import 'ui/screens/wiki_tab.dart';
import 'ui/screens/guides_tab.dart';
import 'ui/screens/search_screen.dart';
import 'ui/screens/wiki_detail_screen.dart';
import 'sdk/models/wiki_item.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    // Pre-warm the MapLibre WebGL/WASM runtime while the splash screen animates.
    unawaited(MapLibreMap.preload());
  }
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF141218),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWith((ref) => prefs),
      ],
      child: const GameCompanionApp(),
    ),
  );
}

GoRouter _createRouter() {
  return GoRouter(
    initialLocation: '/splash',
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/',
        redirect: (context, state) => '/splash',
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/map',
                builder: (context, state) => const MapTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wiki',
                builder: (context, state) => const WikiTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/guides',
                builder: (context, state) => const GuidesTab(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) {
          final query = state.extra is String ? state.extra as String : '';
          return SearchScreen(query: query);
        },
      ),
      GoRoute(
        path: '/wiki/detail',
        builder: (context, state) {
          final extra = state.extra;
          final WikiItem? item = switch (extra) {
            WikiItem wikiItem => wikiItem,
            Map<String, dynamic> map => WikiItem.fromJson(map),
            _ => null,
          };
          if (item == null) {
            // Fallback for web refresh without extra state
            return const Scaffold(body: Center(child: Text('Item not found')));
          }
          return WikiDetailScreen(item: item);
        },
      ),
    ],
  );
}

class GameCompanionApp extends StatefulWidget {
  const GameCompanionApp({super.key});

  @override
  State<GameCompanionApp> createState() => _GameCompanionAppState();
}

class _GameCompanionAppState extends State<GameCompanionApp> {
  late final GoRouter _router = _createRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Games Companion',
      theme: appTheme,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }
}
