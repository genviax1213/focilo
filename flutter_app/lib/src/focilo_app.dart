import 'package:flutter/material.dart';

import 'focilo_home.dart';
import 'focilo_store.dart';

class FociloApp extends StatefulWidget {
  const FociloApp({super.key, this.storeFactory});

  final Future<FociloStore> Function()? storeFactory;

  @override
  State<FociloApp> createState() => _FociloAppState();
}

class _FociloAppState extends State<FociloApp> {
  static const Color _seed = Color(0xFF0F4C5C);
  static const Color _canvas = Color(0xFFF3F7F7);
  late final Future<FociloStore> _storeFuture;

  @override
  void initState() {
    super.initState();
    _storeFuture = (widget.storeFactory ?? FociloStore.create)();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Focilo',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _seed,
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: _canvas,
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      home: FutureBuilder<FociloStore>(
        future: _storeFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (snapshot.hasError || !snapshot.hasData) {
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.error_outline_rounded, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        'Focilo could not start.',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'The local database could not be opened.',
                        style: Theme.of(context).textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return FociloHomeShell(store: snapshot.data!);
        },
      ),
    );
  }
}
