import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import 'cart.dart';
import 'screens/home_shell.dart';
import 'screens/splash_screen.dart';
import 'services/push_service.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.init();
  ErrorReporter.install(app: 'customer');
  await PushService.init(); // no-op until Firebase is configured
  runApp(const CustomerApp());
}

class CustomerApp extends StatelessWidget {
  const CustomerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
            create: (_) => Cart(storage: PrefsCartStorage())
              ..restore(fetch: CatalogApi.itemsByIds)),
        ChangeNotifierProvider(create: (_) => StoreState()..load()),
      ],
      child: MaterialApp(
        title: AppConfig.storeName,
        debugShowCheckedModeBanner: false,
        navigatorKey: PushService.navigatorKey,
        theme: satTheme(),
        builder: satFixedTextScale,
        home: const SplashGate(child: HomeShell()),
      ),
    );
  }
}
