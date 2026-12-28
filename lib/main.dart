import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/supabase_config.dart';
import 'app/theme/vyra_theme_controller.dart';
import 'app/vyra_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await VyraThemeController.load();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  runApp(const VyraApp());
}
