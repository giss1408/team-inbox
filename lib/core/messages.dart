/// What the user reads for each refusal of the server.
String errorSentence(String code) => switch (code) {
      'invalid_credentials' => 'Wrong email or password.',
      'invalid_totp' => 'Wrong or already used code. Wait for the next one.',
      'login_locked' || 'rate_limited' => 'Too many attempts. Try again in 15 minutes.',
      'totp_not_set_up' => 'No authenticator is set up for this account. A super admin must reset it.',
      'not_support' || 'no_access_to_app' => 'This app only accepts the support account.',
      'temp_password_expired' => 'The temporary password has expired. A super admin must reset it.',
      'account_blocked' => 'This account is switched off.',
      'weak_password' || 'password_too_short' || 'validation_error' => 'Not accepted. Check what you typed.',
      'super_admin_only' || 'relay_not_allowed_for_privileged' => 'Staff account: handle it from the computer.',
      'request_closed' || 'request_not_found' || 'already_active' || 'cannot_reject' => 'Already handled.',
      'user_not_found' => 'Nobody has this number.',
      'invalid_phone' => 'This is not a valid phone number.',
      'cannot_disable_self' => 'You cannot switch your own account off.',
      'bad_link' => 'The server sent a link this app will not open.',
      'offline' => 'No connection.',
      _ => 'Something went wrong ($code).',
    };
