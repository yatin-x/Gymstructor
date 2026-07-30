/// Supabase credentials are injected at build time and never committed:
/// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// (SUPABASE_ANON_KEY accepts either a legacy anon key or a new
/// sb_publishable_... key.)
///
/// Google OAuth dashboard setup (one-time):
/// 1. Google Cloud Console — OAuth 2.0 Web client; authorized redirect URI =
///    https://<PROJECT_REF>.supabase.co/auth/v1/callback
/// 2. Supabase → Auth → Providers → Google — paste Client ID + Secret; enable
/// 3. Supabase → Auth → URL configuration — add [kAuthRedirectUrl] and your
///    Flutter web origin(s) (e.g. http://localhost:xxxxx / deployed URL)
const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String supabaseKey = String.fromEnvironment('SUPABASE_ANON_KEY');

/// True when the app was built with Supabase credentials. Without them the app
/// runs fully offline against the in-memory repository (also used by tests).
const bool kSupabaseEnabled = supabaseUrl.length > 0 && supabaseKey.length > 0;

/// Android deep-link redirect for OAuth. Hyphens only — Google rejects
/// redirect URLs that contain underscores.
const String kAuthRedirectUrl = 'io.formcoach.app://login-callback';
