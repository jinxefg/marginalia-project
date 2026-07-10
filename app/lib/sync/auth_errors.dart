/// Turns Supabase auth failures into words a person can act on. The raw
/// exceptions leak API grammar ("AuthApiException(message: ...)") that reads
/// like a stack trace on a phone screen.
String friendlyAuthError(Object error) {
  final text = error.toString().toLowerCase();
  if (text.contains('rate limit')) {
    return 'The email service has hit its hourly send limit — the built-in '
        'sender only allows a few emails an hour, and every sign-in email '
        'counts. Wait for it to reset, or sign in with your password '
        'instead (no email needed).';
  }
  if (text.contains('invalid login credentials')) {
    return 'That email and password didn’t match. Passwords are set from '
        'the Account tab on a device that’s already signed in.';
  }
  if (text.contains('password should be at least')) {
    return 'Passwords need at least 6 characters.';
  }
  if (text.contains('failed host lookup') ||
      text.contains('failed to fetch') ||
      text.contains('socketexception') ||
      text.contains('clientexception')) {
    return 'Couldn’t reach the server — check your connection and try again.';
  }
  return '$error';
}
