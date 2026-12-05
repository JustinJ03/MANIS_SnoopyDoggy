import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/data/repositories.dart';
import 'core/data/shelf_api_client.dart';
import 'core/data/supabase_repositories.dart';
import 'features/auth/supabase_auth_repository.dart';
import 'features/chatbot/chatbot_client.dart';

// Set via `flutter run --dart-define-from-file=env.json` (gitignored).
// Without them the app runs on the mock repositories.
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _apiUrl = String.fromEnvironment('API_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const useSupabase = _supabaseUrl != '' && _supabaseKey != '';
  if (useSupabase) {
    await Supabase.initialize(url: _supabaseUrl, publishableKey: _supabaseKey);
  }
  runApp(
    ProviderScope(
      overrides: [
        if (useSupabase) ...[
          authRepositoryProvider.overrideWithValue(
            SupabaseAuthRepository(Supabase.instance.client.auth),
          ),
          appointmentRepositoryProvider.overrideWithValue(
            SupabaseAppointmentRepository(Supabase.instance.client),
          ),
          customerRepositoryProvider.overrideWithValue(
            SupabaseCustomerRepository(Supabase.instance.client),
          ),
          appointmentsRealtimeProvider.overrideWith(
            (ref) => ref.watch(
              supabaseAppointmentsRealtimeProvider(Supabase.instance.client),
            ),
          ),
          botAdminRepositoryProvider.overrideWithValue(
            SupabaseBotAdminRepository(Supabase.instance.client),
          ),
        ],
        if (_apiUrl != '')
          serviceRepositoryProvider.overrideWithValue(
            ShelfServiceRepository(ShelfApiClient(baseUrl: _apiUrl)),
          ),
      ],
      child: const ManisApp(),
    ),
  );
}
