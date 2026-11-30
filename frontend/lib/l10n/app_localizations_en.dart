// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'POS Billing';

  @override
  String get signIn => 'Sign in';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get invalidCredentials => 'Wrong username or password.';

  @override
  String get accountLocked =>
      'Too many attempts. Ask your admin to unlock this account.';

  @override
  String get resetPassword => 'Reset password';

  @override
  String get newPassword => 'New password';

  @override
  String get sendResetLink => 'Send reset link';

  @override
  String get resetLinkSent =>
      'If that account exists, we have sent a reset link.';

  @override
  String get chooseOutlet => 'Choose an outlet';

  @override
  String get enterPin => 'Enter your PIN';

  @override
  String pinWrongAttemptsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wrong PIN. $count attempts left.',
      one: 'Wrong PIN. 1 attempt left.',
    );
    return '$_temp0';
  }

  @override
  String pinLocked(int minutes) {
    return 'Too many wrong PINs. Try again in $minutes min.';
  }

  @override
  String get search => 'Search';

  @override
  String get notifications => 'Notifications';

  @override
  String get markAllRead => 'Mark all read';

  @override
  String get signOut => 'Sign out';

  @override
  String get switchOutlet => 'Switch outlet';

  @override
  String get language => 'Language';

  @override
  String get darkMode => 'Dark mode';

  @override
  String get pinned => 'Pinned';

  @override
  String get nothingHereYet => 'Nothing here yet';

  @override
  String get couldNotLoad => 'Couldn’t load this. Try again.';

  @override
  String get tryAgain => 'Try again';

  @override
  String get saving => 'Saving…';

  @override
  String get saved => 'Saved';

  @override
  String get undo => 'Undo';

  @override
  String queueMonitorTitle(String outlet) {
    return '${outlet} · Waiting list';
  }

  @override
  String get queueMonitorNowCalling => 'Now calling';

  @override
  String get queueMonitorCallMessage => 'Your table is ready. Please come to the host desk.';

  @override
  String get queueMonitorNobodyCalled => 'No one is being called right now';

  @override
  String get queueMonitorWaiting => 'Waiting';

  @override
  String get queueMonitorNobodyWaiting => 'No one is waiting';

  @override
  String get queueMonitorUpNext => 'Up next';

  @override
  String get queueMonitorWhileYouWait => 'While you wait';

  @override
  String get queueMonitorOnHold => 'On hold';

  @override
  String queueMonitorEta(int minutes) {
    return '~${minutes} min';
  }

  @override
  String get queueMonitorScanToJoin => 'Scan to join the queue from your phone';

  @override
  String get queueMonitorFooterPrivacy => 'Names are shortened for privacy. Updates are also sent on WhatsApp.';

  @override
  String queueMonitorFooterDrink(int age) {
    return 'Please drink responsibly · $age+ only';
  }

  @override
  String get queueMonitorReconnecting => 'Reconnecting…';

  @override
  String get queueMonitorConnecting => 'Connecting to the waiting list…';

  @override
  String get queueMonitorUnpaired => 'This screen is not paired. Enter the TV device key, then reload.';

  @override
  String get queueMonitorSetKey => 'Enter device key';

  @override
  String queuePublicJoinAt(String outlet) {
    return 'Join the queue at ${outlet}';
  }

  @override
  String get queuePublicJoinTitle => 'Join the queue';

  @override
  String queuePublicWaitHint(int minutes) {
    return 'Wait for your party size is about ${minutes} min';
  }

  @override
  String get queuePublicPausedTitle => 'The queue is paused, please ask the host';

  @override
  String get queuePublicPausedBody => 'New guests can still be added at the host desk.';

  @override
  String get queuePublicSelfJoinOffTitle => 'Joining from your phone is off';

  @override
  String get queuePublicSelfJoinOffBody => 'Please ask the host to add you to the queue.';

  @override
  String get queuePublicNameLabel => 'Your name *';

  @override
  String get queuePublicPhoneLabel => 'WhatsApp number *';

  @override
  String get queuePublicPartyLabel => 'Party size *';

  @override
  String get queuePublicAreaLabel => 'Seating preference';

  @override
  String get queuePublicAreaAny => 'Any';

  @override
  String get queuePublicPartySixPlus => '6+';

  @override
  String queuePublicPartyGuests(int count) {
    return '${count} guests';
  }

  @override
  String get queuePublicConsent => 'I agree to get queue updates on WhatsApp. Required to join the queue.';

  @override
  String get queuePublicJoinButton => 'Join the queue';

  @override
  String queuePublicFixThings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fix $count things to join the queue',
      one: 'Fix 1 thing to join the queue',
    );
    return '$_temp0';
  }

  @override
  String get queuePublicErrName => 'Enter your name (first name is enough)';

  @override
  String get queuePublicErrPhone => 'Enter a 10-digit mobile number';

  @override
  String queuePublicErrPhoneCount(int count) {
    return 'Enter a 10-digit mobile number (${count} digits entered)';
  }

  @override
  String get queuePublicErrConsent => 'WhatsApp consent is needed to send updates';

  @override
  String get queuePublicErrParty => 'Choose a party size between 1 and 30';

  @override
  String get queuePublicErrGeneric => 'Something went wrong. Please try again.';

  @override
  String get queuePublicErrOffline => 'You\'re offline. Check your connection and try again.';

  @override
  String get queuePublicRetry => 'Try again';

  @override
  String get queuePublicAlreadyIn => 'This number is already in the queue today.';

  @override
  String get queuePublicViewStatus => 'View your status';

  @override
  String get queuePublicYourToken => 'Your token';

  @override
  String queuePublicPosition(int position) {
    return 'You are number ${position} in line';
  }

  @override
  String get queuePublicEtaLabel => 'Estimated wait';

  @override
  String queuePublicEta(int minutes) {
    return 'about ${minutes} min';
  }

  @override
  String get queuePublicWaitingNote => 'We will message you on WhatsApp when your table is ready. This page updates by itself.';

  @override
  String get queuePublicOnHold => 'Your spot is on hold. Please check with the host.';

  @override
  String get queuePublicCalledTitle => 'Your table is ready';

  @override
  String get queuePublicCalledBody => 'Your table is ready. Please come to the host desk.';

  @override
  String queuePublicGrace(String time) {
    return 'We will hold your table until ${time}.';
  }

  @override
  String get queuePublicSeatedTitle => 'You are seated';

  @override
  String get queuePublicSeatedBody => 'Enjoy your visit.';

  @override
  String get queuePublicCancelledTitle => 'You left the queue';

  @override
  String get queuePublicCancelledBody => 'Your token was cancelled. Ask the host if you would like a new one.';

  @override
  String get queuePublicNoShowTitle => 'Your token has expired';

  @override
  String get queuePublicNoShowBody => 'We could not reach you in time. Please ask the host for a new token.';

  @override
  String get queuePublicLeave => 'Leave queue';

  @override
  String get queuePublicLeaveConfirmTitle => 'Leave the queue?';

  @override
  String get queuePublicLeaveConfirmBody => 'You will lose your place in line.';

  @override
  String get queuePublicLeaveConfirm => 'Leave queue';

  @override
  String get queuePublicStay => 'Stay in queue';

  @override
  String get queuePublicNotFoundTitle => 'We couldn\'t find this token';

  @override
  String get queuePublicNotFoundBody => 'Check the link, or ask the host.';

  @override
  String get queuePublicReconnecting => 'Reconnecting…';
}
