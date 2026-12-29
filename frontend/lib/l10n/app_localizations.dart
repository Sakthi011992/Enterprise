import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_ta.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
    Locale('ta')
  ];

  /// App name shown in the title bar
  ///
  /// In en, this message translates to:
  /// **'POS Billing'**
  String get appTitle;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @invalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Wrong username or password.'**
  String get invalidCredentials;

  /// No description provided for @accountLocked.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Ask your admin to unlock this account.'**
  String get accountLocked;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @sendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get sendResetLink;

  /// No description provided for @resetLinkSent.
  ///
  /// In en, this message translates to:
  /// **'If that account exists, we have sent a reset link.'**
  String get resetLinkSent;

  /// No description provided for @chooseOutlet.
  ///
  /// In en, this message translates to:
  /// **'Choose an outlet'**
  String get chooseOutlet;

  /// No description provided for @enterPin.
  ///
  /// In en, this message translates to:
  /// **'Enter your PIN'**
  String get enterPin;

  /// Shown after a wrong PIN; count is attempts left before lockout
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Wrong PIN. 1 attempt left.} other{Wrong PIN. {count} attempts left.}}'**
  String pinWrongAttemptsLeft(int count);

  /// Shown when the PIN is locked
  ///
  /// In en, this message translates to:
  /// **'Too many wrong PINs. Try again in {minutes} min.'**
  String pinLocked(int minutes);

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @markAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get markAllRead;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @switchOutlet.
  ///
  /// In en, this message translates to:
  /// **'Switch outlet'**
  String get switchOutlet;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @darkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get darkMode;

  /// No description provided for @pinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get pinned;

  /// No description provided for @nothingHereYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get nothingHereYet;

  /// No description provided for @couldNotLoad.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load this. Try again.'**
  String get couldNotLoad;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get saved;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// Waiting-area TV header; outlet is the venue name
  ///
  /// In en, this message translates to:
  /// **'{outlet} · Waiting list'**
  String queueMonitorTitle(String outlet);

  /// No description provided for @queueMonitorNowCalling.
  ///
  /// In en, this message translates to:
  /// **'Now calling'**
  String get queueMonitorNowCalling;

  /// No description provided for @queueMonitorCallMessage.
  ///
  /// In en, this message translates to:
  /// **'Your table is ready. Please come to the host desk.'**
  String get queueMonitorCallMessage;

  /// No description provided for @queueMonitorNobodyCalled.
  ///
  /// In en, this message translates to:
  /// **'No one is being called right now'**
  String get queueMonitorNobodyCalled;

  /// No description provided for @queueMonitorWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get queueMonitorWaiting;

  /// No description provided for @queueMonitorNobodyWaiting.
  ///
  /// In en, this message translates to:
  /// **'No one is waiting'**
  String get queueMonitorNobodyWaiting;

  /// No description provided for @queueMonitorUpNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get queueMonitorUpNext;

  /// No description provided for @queueMonitorWhileYouWait.
  ///
  /// In en, this message translates to:
  /// **'While you wait'**
  String get queueMonitorWhileYouWait;

  /// No description provided for @queueMonitorOnHold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get queueMonitorOnHold;

  /// Estimated wait on a monitor card
  ///
  /// In en, this message translates to:
  /// **'~{minutes} min'**
  String queueMonitorEta(int minutes);

  /// No description provided for @queueMonitorScanToJoin.
  ///
  /// In en, this message translates to:
  /// **'Scan to join the queue from your phone'**
  String get queueMonitorScanToJoin;

  /// No description provided for @queueMonitorFooterPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Names are shortened for privacy. Updates are also sent on WhatsApp.'**
  String get queueMonitorFooterPrivacy;

  /// No description provided for @queueMonitorFooterDrink.
  ///
  /// In en, this message translates to:
  /// **'Please drink responsibly · {age}+ only'**
  String queueMonitorFooterDrink(int age);

  /// No description provided for @queueMonitorReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get queueMonitorReconnecting;

  /// No description provided for @queueMonitorConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the waiting list…'**
  String get queueMonitorConnecting;

  /// No description provided for @queueMonitorUnpaired.
  ///
  /// In en, this message translates to:
  /// **'This screen is not paired. Enter the TV device key, then reload.'**
  String get queueMonitorUnpaired;

  /// No description provided for @queueMonitorSetKey.
  ///
  /// In en, this message translates to:
  /// **'Enter device key'**
  String get queueMonitorSetKey;

  /// No description provided for @queuePublicJoinAt.
  ///
  /// In en, this message translates to:
  /// **'Join the queue at {outlet}'**
  String queuePublicJoinAt(String outlet);

  /// No description provided for @queuePublicJoinTitle.
  ///
  /// In en, this message translates to:
  /// **'Join the queue'**
  String get queuePublicJoinTitle;

  /// No description provided for @queuePublicWaitHint.
  ///
  /// In en, this message translates to:
  /// **'Wait for your party size is about {minutes} min'**
  String queuePublicWaitHint(int minutes);

  /// No description provided for @queuePublicPausedTitle.
  ///
  /// In en, this message translates to:
  /// **'The queue is paused, please ask the host'**
  String get queuePublicPausedTitle;

  /// No description provided for @queuePublicPausedBody.
  ///
  /// In en, this message translates to:
  /// **'New guests can still be added at the host desk.'**
  String get queuePublicPausedBody;

  /// No description provided for @queuePublicSelfJoinOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Joining from your phone is off'**
  String get queuePublicSelfJoinOffTitle;

  /// No description provided for @queuePublicSelfJoinOffBody.
  ///
  /// In en, this message translates to:
  /// **'Please ask the host to add you to the queue.'**
  String get queuePublicSelfJoinOffBody;

  /// No description provided for @queuePublicNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Your name *'**
  String get queuePublicNameLabel;

  /// No description provided for @queuePublicPhoneLabel.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp number *'**
  String get queuePublicPhoneLabel;

  /// No description provided for @queuePublicPartyLabel.
  ///
  /// In en, this message translates to:
  /// **'Party size *'**
  String get queuePublicPartyLabel;

  /// No description provided for @queuePublicAreaLabel.
  ///
  /// In en, this message translates to:
  /// **'Seating preference'**
  String get queuePublicAreaLabel;

  /// No description provided for @queuePublicAreaAny.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get queuePublicAreaAny;

  /// No description provided for @queuePublicPartySixPlus.
  ///
  /// In en, this message translates to:
  /// **'6+'**
  String get queuePublicPartySixPlus;

  /// Stepper value for a party of 6 or more
  ///
  /// In en, this message translates to:
  /// **'{count} guests'**
  String queuePublicPartyGuests(int count);

  /// No description provided for @queuePublicConsent.
  ///
  /// In en, this message translates to:
  /// **'I agree to get queue updates on WhatsApp. Required to join the queue.'**
  String get queuePublicConsent;

  /// No description provided for @queuePublicJoinButton.
  ///
  /// In en, this message translates to:
  /// **'Join the queue'**
  String get queuePublicJoinButton;

  /// Summary above the form when validation fails
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Fix 1 thing to join the queue} other{Fix {count} things to join the queue}}'**
  String queuePublicFixThings(int count);

  /// No description provided for @queuePublicErrName.
  ///
  /// In en, this message translates to:
  /// **'Enter your name (first name is enough)'**
  String get queuePublicErrName;

  /// No description provided for @queuePublicErrPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a 10-digit mobile number'**
  String get queuePublicErrPhone;

  /// No description provided for @queuePublicErrPhoneCount.
  ///
  /// In en, this message translates to:
  /// **'Enter a 10-digit mobile number ({count} digits entered)'**
  String queuePublicErrPhoneCount(int count);

  /// No description provided for @queuePublicErrConsent.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp consent is needed to send updates'**
  String get queuePublicErrConsent;

  /// No description provided for @queuePublicErrParty.
  ///
  /// In en, this message translates to:
  /// **'Choose a party size between 1 and 30'**
  String get queuePublicErrParty;

  /// No description provided for @queuePublicErrGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get queuePublicErrGeneric;

  /// No description provided for @queuePublicErrOffline.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Check your connection and try again.'**
  String get queuePublicErrOffline;

  /// No description provided for @queuePublicRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get queuePublicRetry;

  /// No description provided for @queuePublicAlreadyIn.
  ///
  /// In en, this message translates to:
  /// **'This number is already in the queue today.'**
  String get queuePublicAlreadyIn;

  /// No description provided for @queuePublicViewStatus.
  ///
  /// In en, this message translates to:
  /// **'View your status'**
  String get queuePublicViewStatus;

  /// No description provided for @queuePublicYourToken.
  ///
  /// In en, this message translates to:
  /// **'Your token'**
  String get queuePublicYourToken;

  /// No description provided for @queuePublicPosition.
  ///
  /// In en, this message translates to:
  /// **'You are number {position} in line'**
  String queuePublicPosition(int position);

  /// No description provided for @queuePublicEtaLabel.
  ///
  /// In en, this message translates to:
  /// **'Estimated wait'**
  String get queuePublicEtaLabel;

  /// No description provided for @queuePublicEta.
  ///
  /// In en, this message translates to:
  /// **'about {minutes} min'**
  String queuePublicEta(int minutes);

  /// No description provided for @queuePublicWaitingNote.
  ///
  /// In en, this message translates to:
  /// **'We will message you on WhatsApp when your table is ready. This page updates by itself.'**
  String get queuePublicWaitingNote;

  /// No description provided for @queuePublicOnHold.
  ///
  /// In en, this message translates to:
  /// **'Your spot is on hold. Please check with the host.'**
  String get queuePublicOnHold;

  /// No description provided for @queuePublicCalledTitle.
  ///
  /// In en, this message translates to:
  /// **'Your table is ready'**
  String get queuePublicCalledTitle;

  /// No description provided for @queuePublicCalledBody.
  ///
  /// In en, this message translates to:
  /// **'Your table is ready. Please come to the host desk.'**
  String get queuePublicCalledBody;

  /// No description provided for @queuePublicGrace.
  ///
  /// In en, this message translates to:
  /// **'We will hold your table until {time}.'**
  String queuePublicGrace(String time);

  /// No description provided for @queuePublicSeatedTitle.
  ///
  /// In en, this message translates to:
  /// **'You are seated'**
  String get queuePublicSeatedTitle;

  /// No description provided for @queuePublicSeatedBody.
  ///
  /// In en, this message translates to:
  /// **'Enjoy your visit.'**
  String get queuePublicSeatedBody;

  /// No description provided for @queuePublicCancelledTitle.
  ///
  /// In en, this message translates to:
  /// **'You left the queue'**
  String get queuePublicCancelledTitle;

  /// No description provided for @queuePublicCancelledBody.
  ///
  /// In en, this message translates to:
  /// **'Your token was cancelled. Ask the host if you would like a new one.'**
  String get queuePublicCancelledBody;

  /// No description provided for @queuePublicNoShowTitle.
  ///
  /// In en, this message translates to:
  /// **'Your token has expired'**
  String get queuePublicNoShowTitle;

  /// No description provided for @queuePublicNoShowBody.
  ///
  /// In en, this message translates to:
  /// **'We could not reach you in time. Please ask the host for a new token.'**
  String get queuePublicNoShowBody;

  /// No description provided for @queuePublicLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave queue'**
  String get queuePublicLeave;

  /// No description provided for @queuePublicLeaveConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave the queue?'**
  String get queuePublicLeaveConfirmTitle;

  /// No description provided for @queuePublicLeaveConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'You will lose your place in line.'**
  String get queuePublicLeaveConfirmBody;

  /// No description provided for @queuePublicLeaveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Leave queue'**
  String get queuePublicLeaveConfirm;

  /// No description provided for @queuePublicStay.
  ///
  /// In en, this message translates to:
  /// **'Stay in queue'**
  String get queuePublicStay;

  /// No description provided for @queuePublicNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find this token'**
  String get queuePublicNotFoundTitle;

  /// No description provided for @queuePublicNotFoundBody.
  ///
  /// In en, this message translates to:
  /// **'Check the link, or ask the host.'**
  String get queuePublicNotFoundBody;

  /// No description provided for @queuePublicReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get queuePublicReconnecting;

  /// No description provided for @queue_title.
  ///
  /// In en, this message translates to:
  /// **'Walk-in queue'**
  String get queue_title;

  /// No description provided for @queue_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get queue_breadcrumb;

  /// No description provided for @queue_pause_queue.
  ///
  /// In en, this message translates to:
  /// **'Pause queue'**
  String get queue_pause_queue;

  /// No description provided for @queue_resume_queue.
  ///
  /// In en, this message translates to:
  /// **'Resume queue'**
  String get queue_resume_queue;

  /// No description provided for @queue_settings_button.
  ///
  /// In en, this message translates to:
  /// **'Queue settings'**
  String get queue_settings_button;

  /// No description provided for @queue_open_monitor.
  ///
  /// In en, this message translates to:
  /// **'Open monitor view'**
  String get queue_open_monitor;

  /// No description provided for @queue_new_token.
  ///
  /// In en, this message translates to:
  /// **'New token'**
  String get queue_new_token;

  /// No description provided for @queue_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see the walk-in queue on this device.'**
  String get queue_no_access;

  /// No description provided for @queue_paused_banner.
  ///
  /// In en, this message translates to:
  /// **'The queue is paused for guests joining from their phone. You can still add tokens here.'**
  String get queue_paused_banner;

  /// No description provided for @queue_paused_toast.
  ///
  /// In en, this message translates to:
  /// **'Queue paused. Guests can’t join from their phone.'**
  String get queue_paused_toast;

  /// No description provided for @queue_resumed_queue_toast.
  ///
  /// In en, this message translates to:
  /// **'Queue resumed.'**
  String get queue_resumed_queue_toast;

  /// No description provided for @queue_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get queue_close;

  /// No description provided for @queue_more_actions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get queue_more_actions;

  /// No description provided for @queue_search_hint.
  ///
  /// In en, this message translates to:
  /// **'Search token, name or phone'**
  String get queue_search_hint;

  /// No description provided for @queue_stats_label.
  ///
  /// In en, this message translates to:
  /// **'Queue summary'**
  String get queue_stats_label;

  /// No description provided for @queue_stat_waiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get queue_stat_waiting;

  /// No description provided for @queue_stat_avg_wait.
  ///
  /// In en, this message translates to:
  /// **'Avg wait'**
  String get queue_stat_avg_wait;

  /// No description provided for @queue_stat_longest_wait.
  ///
  /// In en, this message translates to:
  /// **'Longest wait'**
  String get queue_stat_longest_wait;

  /// No description provided for @queue_stat_seated_today.
  ///
  /// In en, this message translates to:
  /// **'Seated today'**
  String get queue_stat_seated_today;

  /// No description provided for @queue_stat_no_shows.
  ///
  /// In en, this message translates to:
  /// **'No-shows'**
  String get queue_stat_no_shows;

  /// No description provided for @queue_minutes_short.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String queue_minutes_short(int minutes);

  /// No description provided for @queue_guests.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 guest} other{{count} guests}}'**
  String queue_guests(int count);

  /// Suggestion banner title when a table frees up
  ///
  /// In en, this message translates to:
  /// **'Table {table} ({seats} seats, {area}) is free'**
  String queue_match_title(String table, int seats, String area);

  /// No description provided for @queue_match_best.
  ///
  /// In en, this message translates to:
  /// **'Best match: {token}'**
  String queue_match_best(String token);

  /// No description provided for @queue_match_prefers.
  ///
  /// In en, this message translates to:
  /// **'prefers {area}'**
  String queue_match_prefers(String area);

  /// No description provided for @queue_match_any_area.
  ///
  /// In en, this message translates to:
  /// **'any area'**
  String get queue_match_any_area;

  /// No description provided for @queue_match_waited.
  ///
  /// In en, this message translates to:
  /// **'waited {minutes} min'**
  String queue_match_waited(int minutes);

  /// No description provided for @queue_pick_another.
  ///
  /// In en, this message translates to:
  /// **'Pick another'**
  String get queue_pick_another;

  /// No description provided for @queue_call_token.
  ///
  /// In en, this message translates to:
  /// **'Call {token}'**
  String queue_call_token(String token);

  /// No description provided for @queue_pick_title.
  ///
  /// In en, this message translates to:
  /// **'Pick a party for {table}'**
  String queue_pick_title(String table);

  /// No description provided for @queue_pick_none.
  ///
  /// In en, this message translates to:
  /// **'No waiting party fits this table.'**
  String get queue_pick_none;

  /// No description provided for @queue_filter_party.
  ///
  /// In en, this message translates to:
  /// **'Party size'**
  String get queue_filter_party;

  /// No description provided for @queue_filter_all_parties.
  ///
  /// In en, this message translates to:
  /// **'All party sizes'**
  String get queue_filter_all_parties;

  /// No description provided for @queue_filter_group_a.
  ///
  /// In en, this message translates to:
  /// **'A · 1–2'**
  String get queue_filter_group_a;

  /// No description provided for @queue_filter_group_b.
  ///
  /// In en, this message translates to:
  /// **'B · 3–4'**
  String get queue_filter_group_b;

  /// No description provided for @queue_filter_group_c.
  ///
  /// In en, this message translates to:
  /// **'C · 5+'**
  String get queue_filter_group_c;

  /// No description provided for @queue_filter_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get queue_filter_status;

  /// No description provided for @queue_filter_active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get queue_filter_active;

  /// No description provided for @queue_filter_called.
  ///
  /// In en, this message translates to:
  /// **'Called'**
  String get queue_filter_called;

  /// No description provided for @queue_filter_on_hold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get queue_filter_on_hold;

  /// No description provided for @queue_filter_seated.
  ///
  /// In en, this message translates to:
  /// **'Seated'**
  String get queue_filter_seated;

  /// No description provided for @queue_filter_closed.
  ///
  /// In en, this message translates to:
  /// **'Cancelled / no-show'**
  String get queue_filter_closed;

  /// No description provided for @queue_col_token.
  ///
  /// In en, this message translates to:
  /// **'Token'**
  String get queue_col_token;

  /// No description provided for @queue_col_guest.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get queue_col_guest;

  /// No description provided for @queue_col_party.
  ///
  /// In en, this message translates to:
  /// **'Party'**
  String get queue_col_party;

  /// No description provided for @queue_col_prefers.
  ///
  /// In en, this message translates to:
  /// **'Prefers'**
  String get queue_col_prefers;

  /// No description provided for @queue_col_waited.
  ///
  /// In en, this message translates to:
  /// **'Waited'**
  String get queue_col_waited;

  /// No description provided for @queue_col_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get queue_col_whatsapp;

  /// No description provided for @queue_col_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get queue_col_status;

  /// No description provided for @queue_col_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get queue_col_actions;

  /// No description provided for @queue_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No parties in this view'**
  String get queue_empty_title;

  /// No description provided for @queue_empty_message.
  ///
  /// In en, this message translates to:
  /// **'New walk-in tokens appear here as soon as they are created.'**
  String get queue_empty_message;

  /// No description provided for @queue_card_prefers.
  ///
  /// In en, this message translates to:
  /// **'Prefers {area}'**
  String queue_card_prefers(String area);

  /// No description provided for @queue_area_any.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get queue_area_any;

  /// No description provided for @queue_tab_pill.
  ///
  /// In en, this message translates to:
  /// **'Tab {number}'**
  String queue_tab_pill(String number);

  /// No description provided for @queue_tab_items.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String queue_tab_items(int count);

  /// No description provided for @queue_status_waiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get queue_status_waiting;

  /// No description provided for @queue_status_on_hold.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get queue_status_on_hold;

  /// No description provided for @queue_status_called.
  ///
  /// In en, this message translates to:
  /// **'Called'**
  String get queue_status_called;

  /// No description provided for @queue_status_called_min.
  ///
  /// In en, this message translates to:
  /// **'Called {minutes} min'**
  String queue_status_called_min(int minutes);

  /// No description provided for @queue_status_grace_over.
  ///
  /// In en, this message translates to:
  /// **'Grace over'**
  String get queue_status_grace_over;

  /// No description provided for @queue_status_seated.
  ///
  /// In en, this message translates to:
  /// **'Seated'**
  String get queue_status_seated;

  /// No description provided for @queue_status_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get queue_status_cancelled;

  /// No description provided for @queue_status_no_show.
  ///
  /// In en, this message translates to:
  /// **'No-show'**
  String get queue_status_no_show;

  /// No description provided for @queue_wa_replied.
  ///
  /// In en, this message translates to:
  /// **'Replied “{text}”'**
  String queue_wa_replied(String text);

  /// No description provided for @queue_wa_called.
  ///
  /// In en, this message translates to:
  /// **'Called · {status}'**
  String queue_wa_called(String status);

  /// No description provided for @queue_wa_not_sent.
  ///
  /// In en, this message translates to:
  /// **'Not sent yet'**
  String get queue_wa_not_sent;

  /// No description provided for @queue_wa_no_consent.
  ///
  /// In en, this message translates to:
  /// **'No WhatsApp'**
  String get queue_wa_no_consent;

  /// No description provided for @queue_wa_sms_fallback.
  ///
  /// In en, this message translates to:
  /// **'SMS fallback'**
  String get queue_wa_sms_fallback;

  /// No description provided for @queue_msg_queued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get queue_msg_queued;

  /// No description provided for @queue_msg_sent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get queue_msg_sent;

  /// No description provided for @queue_msg_delivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get queue_msg_delivered;

  /// No description provided for @queue_msg_read.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get queue_msg_read;

  /// No description provided for @queue_msg_failed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get queue_msg_failed;

  /// No description provided for @queue_messages_title.
  ///
  /// In en, this message translates to:
  /// **'Messages · {token} {name}'**
  String queue_messages_title(String token, String name);

  /// No description provided for @queue_messages_empty.
  ///
  /// In en, this message translates to:
  /// **'No messages yet.'**
  String get queue_messages_empty;

  /// No description provided for @queue_msg_from_guest.
  ///
  /// In en, this message translates to:
  /// **'From guest'**
  String get queue_msg_from_guest;

  /// No description provided for @queue_msg_to_guest.
  ///
  /// In en, this message translates to:
  /// **'To guest'**
  String get queue_msg_to_guest;

  /// No description provided for @queue_msg_channel_sms.
  ///
  /// In en, this message translates to:
  /// **'SMS'**
  String get queue_msg_channel_sms;

  /// No description provided for @queue_action_call.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get queue_action_call;

  /// No description provided for @queue_action_recall.
  ///
  /// In en, this message translates to:
  /// **'Re-call'**
  String get queue_action_recall;

  /// No description provided for @queue_action_seat.
  ///
  /// In en, this message translates to:
  /// **'Seat'**
  String get queue_action_seat;

  /// No description provided for @queue_action_hold.
  ///
  /// In en, this message translates to:
  /// **'Hold'**
  String get queue_action_hold;

  /// No description provided for @queue_action_resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get queue_action_resume;

  /// No description provided for @queue_action_no_show.
  ///
  /// In en, this message translates to:
  /// **'No-show'**
  String get queue_action_no_show;

  /// No description provided for @queue_action_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get queue_action_cancel;

  /// No description provided for @queue_action_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get queue_action_edit;

  /// No description provided for @queue_action_link_tab.
  ///
  /// In en, this message translates to:
  /// **'Link tab'**
  String get queue_action_link_tab;

  /// No description provided for @queue_action_print.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get queue_action_print;

  /// No description provided for @queue_action_messages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get queue_action_messages;

  /// No description provided for @queue_called_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} called.'**
  String queue_called_toast(String token);

  /// No description provided for @queue_held_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} is on hold.'**
  String queue_held_toast(String token);

  /// No description provided for @queue_resumed_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} is back in the queue.'**
  String queue_resumed_toast(String token);

  /// No description provided for @queue_seated_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} seated at {table}.'**
  String queue_seated_toast(String token, String table);

  /// No description provided for @queue_linked_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} linked to tab {tab}.'**
  String queue_linked_toast(String token, String tab);

  /// No description provided for @queue_printed_toast.
  ///
  /// In en, this message translates to:
  /// **'Paper token {token} sent to the printer.'**
  String queue_printed_toast(String token);

  /// No description provided for @queue_paper_toast.
  ///
  /// In en, this message translates to:
  /// **'Paper token {token} sent to the printer.'**
  String queue_paper_toast(String token);

  /// No description provided for @queue_created_toast.
  ///
  /// In en, this message translates to:
  /// **'Token {token} · position {position} · about {minutes} min'**
  String queue_created_toast(String token, int position, int minutes);

  /// No description provided for @queue_created_simple.
  ///
  /// In en, this message translates to:
  /// **'Token {token} created.'**
  String queue_created_simple(String token);

  /// No description provided for @queue_saved_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} updated.'**
  String queue_saved_toast(String token);

  /// No description provided for @queue_cancel_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} cancelled.'**
  String queue_cancel_toast(String token);

  /// No description provided for @queue_no_show_toast.
  ///
  /// In en, this message translates to:
  /// **'{token} marked as no-show.'**
  String queue_no_show_toast(String token);

  /// No description provided for @queue_cancel_title.
  ///
  /// In en, this message translates to:
  /// **'Cancel {token}?'**
  String queue_cancel_title(String token);

  /// No description provided for @queue_cancel_message.
  ///
  /// In en, this message translates to:
  /// **'{name} will be removed from the queue.'**
  String queue_cancel_message(String name);

  /// No description provided for @queue_no_show_title.
  ///
  /// In en, this message translates to:
  /// **'Mark {token} as no-show?'**
  String queue_no_show_title(String token);

  /// No description provided for @queue_no_show_message.
  ///
  /// In en, this message translates to:
  /// **'{name} didn’t come to the desk after being called.'**
  String queue_no_show_message(String name);

  /// No description provided for @queue_seat_title.
  ///
  /// In en, this message translates to:
  /// **'Seat {token} · {name}'**
  String queue_seat_title(String token, String name);

  /// No description provided for @queue_seat_hint.
  ///
  /// In en, this message translates to:
  /// **'Free tables with at least {count} seats.'**
  String queue_seat_hint(int count);

  /// No description provided for @queue_seat_none.
  ///
  /// In en, this message translates to:
  /// **'No free table fits {count} guests right now.'**
  String queue_seat_none(int count);

  /// No description provided for @queue_seat_table_line.
  ///
  /// In en, this message translates to:
  /// **'{table} · {seats} seats · {area}'**
  String queue_seat_table_line(String table, int seats, String area);

  /// No description provided for @queue_seat_suggested.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get queue_seat_suggested;

  /// No description provided for @queue_seat_confirm.
  ///
  /// In en, this message translates to:
  /// **'Seat here'**
  String get queue_seat_confirm;

  /// No description provided for @queue_link_title.
  ///
  /// In en, this message translates to:
  /// **'Link a bar tab to {token} · {name}'**
  String queue_link_title(String token, String name);

  /// No description provided for @queue_link_none.
  ///
  /// In en, this message translates to:
  /// **'No open bar tab to link. Open one from Bar tabs first.'**
  String get queue_link_none;

  /// No description provided for @queue_replies_title.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp replies'**
  String get queue_replies_title;

  /// No description provided for @queue_replies_empty.
  ///
  /// In en, this message translates to:
  /// **'No replies yet.'**
  String get queue_replies_empty;

  /// No description provided for @queue_reply_grace_extended.
  ///
  /// In en, this message translates to:
  /// **'grace extended once'**
  String get queue_reply_grace_extended;

  /// No description provided for @queue_reply_token_removed.
  ///
  /// In en, this message translates to:
  /// **'token removed'**
  String get queue_reply_token_removed;

  /// No description provided for @queue_reply_status_position.
  ///
  /// In en, this message translates to:
  /// **'auto-replied position {position}'**
  String queue_reply_status_position(int position);

  /// No description provided for @queue_form_title_new.
  ///
  /// In en, this message translates to:
  /// **'New walk-in token'**
  String get queue_form_title_new;

  /// No description provided for @queue_form_title_new_phone.
  ///
  /// In en, this message translates to:
  /// **'New walk-in token'**
  String get queue_form_title_new_phone;

  /// No description provided for @queue_form_title_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit {token}'**
  String queue_form_title_edit(String token);

  /// No description provided for @queue_form_name_required.
  ///
  /// In en, this message translates to:
  /// **'Guest name *'**
  String get queue_form_name_required;

  /// No description provided for @queue_form_name.
  ///
  /// In en, this message translates to:
  /// **'Guest name'**
  String get queue_form_name;

  /// No description provided for @queue_form_name_hint.
  ///
  /// In en, this message translates to:
  /// **'First name is enough'**
  String get queue_form_name_hint;

  /// No description provided for @queue_form_name_error.
  ///
  /// In en, this message translates to:
  /// **'Enter the guest’s name (first name is enough)'**
  String get queue_form_name_error;

  /// No description provided for @queue_form_phone_required.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp number *'**
  String get queue_form_phone_required;

  /// No description provided for @queue_form_phone.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp number'**
  String get queue_form_phone;

  /// No description provided for @queue_form_phone_error.
  ///
  /// In en, this message translates to:
  /// **'Enter a 10-digit mobile number ({digits} digits entered)'**
  String queue_form_phone_error(int digits);

  /// No description provided for @queue_form_phone_keep.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to keep {phone}'**
  String queue_form_phone_keep(String phone);

  /// No description provided for @queue_form_party.
  ///
  /// In en, this message translates to:
  /// **'Party size'**
  String get queue_form_party;

  /// No description provided for @queue_form_party_big.
  ///
  /// In en, this message translates to:
  /// **'Exact party size (6 or more)'**
  String get queue_form_party_big;

  /// No description provided for @queue_form_area.
  ///
  /// In en, this message translates to:
  /// **'Seating preference'**
  String get queue_form_area;

  /// No description provided for @queue_form_notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get queue_form_notes;

  /// No description provided for @queue_form_notes_hint.
  ///
  /// In en, this message translates to:
  /// **'High chair, birthday, wheelchair access'**
  String get queue_form_notes_hint;

  /// No description provided for @queue_form_notes_count.
  ///
  /// In en, this message translates to:
  /// **'{count} / 120'**
  String queue_form_notes_count(int count);

  /// No description provided for @queue_form_consent.
  ///
  /// In en, this message translates to:
  /// **'Guest agrees to get queue updates on WhatsApp.'**
  String get queue_form_consent;

  /// No description provided for @queue_form_consent_error.
  ///
  /// In en, this message translates to:
  /// **'Required to send the token. Without consent, print a paper token instead.'**
  String get queue_form_consent_error;

  /// No description provided for @queue_form_ahead.
  ///
  /// In en, this message translates to:
  /// **'Group {group} · {count, plural, =0{no one ahead} =1{1 party ahead} other{{count} parties ahead}}'**
  String queue_form_ahead(String group, int count);

  /// No description provided for @queue_form_fix_things.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Fix 1 thing to create the token} other{Fix {count} things to create the token}}'**
  String queue_form_fix_things(int count);

  /// No description provided for @queue_form_clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get queue_form_clear;

  /// No description provided for @queue_form_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get queue_form_cancel;

  /// No description provided for @queue_form_create.
  ///
  /// In en, this message translates to:
  /// **'Create token'**
  String get queue_form_create;

  /// No description provided for @queue_form_create_send.
  ///
  /// In en, this message translates to:
  /// **'Create & send WhatsApp'**
  String get queue_form_create_send;

  /// No description provided for @queue_form_save.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get queue_form_save;

  /// No description provided for @queue_form_print_paper.
  ///
  /// In en, this message translates to:
  /// **'Print paper token'**
  String get queue_form_print_paper;

  /// No description provided for @queue_err_summary_name.
  ///
  /// In en, this message translates to:
  /// **'Guest name is required'**
  String get queue_err_summary_name;

  /// No description provided for @queue_err_summary_phone.
  ///
  /// In en, this message translates to:
  /// **'Mobile number is not valid'**
  String get queue_err_summary_phone;

  /// No description provided for @queue_err_summary_consent.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp consent is needed to send updates'**
  String get queue_err_summary_consent;

  /// No description provided for @queue_err_party_range.
  ///
  /// In en, this message translates to:
  /// **'Enter a party size from 1 to 30'**
  String get queue_err_party_range;

  /// No description provided for @queue_err_notes_long.
  ///
  /// In en, this message translates to:
  /// **'Notes can be up to 120 characters'**
  String get queue_err_notes_long;

  /// No description provided for @queue_err_guest_name_required.
  ///
  /// In en, this message translates to:
  /// **'Enter the guest’s name.'**
  String get queue_err_guest_name_required;

  /// No description provided for @queue_err_phone_invalid.
  ///
  /// In en, this message translates to:
  /// **'That mobile number isn’t valid.'**
  String get queue_err_phone_invalid;

  /// No description provided for @queue_err_consent_required.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp consent is needed to send updates. Untick it and print a paper token instead.'**
  String get queue_err_consent_required;

  /// No description provided for @queue_err_area_not_found.
  ///
  /// In en, this message translates to:
  /// **'That seating area no longer exists. Pick another.'**
  String get queue_err_area_not_found;

  /// No description provided for @queue_err_disabled.
  ///
  /// In en, this message translates to:
  /// **'The walk-in queue is turned off for this outlet.'**
  String get queue_err_disabled;

  /// No description provided for @queue_err_entry_closed.
  ///
  /// In en, this message translates to:
  /// **'This token is already closed.'**
  String get queue_err_entry_closed;

  /// No description provided for @queue_err_bad_status.
  ///
  /// In en, this message translates to:
  /// **'That can’t be done in the token’s current state. Refresh and try again.'**
  String get queue_err_bad_status;

  /// No description provided for @queue_err_table_occupied.
  ///
  /// In en, this message translates to:
  /// **'That table was just taken. Pick another table.'**
  String get queue_err_table_occupied;

  /// No description provided for @queue_err_table_not_found.
  ///
  /// In en, this message translates to:
  /// **'That table wasn’t found.'**
  String get queue_err_table_not_found;

  /// No description provided for @queue_err_tab_not_linkable.
  ///
  /// In en, this message translates to:
  /// **'That tab can’t be linked. It must be open and not on a table.'**
  String get queue_err_tab_not_linkable;

  /// No description provided for @queue_err_token_conflict.
  ///
  /// In en, this message translates to:
  /// **'Another host created a token at the same moment. Try again.'**
  String get queue_err_token_conflict;

  /// No description provided for @queue_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get queue_err_generic;

  /// No description provided for @queue_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server. Check your connection.'**
  String get queue_err_network;

  /// No description provided for @queue_nav_badge_label.
  ///
  /// In en, this message translates to:
  /// **'{count} in the walk-in queue'**
  String queue_nav_badge_label(int count);

  /// No description provided for @queue_settings_title.
  ///
  /// In en, this message translates to:
  /// **'Walk-in queue'**
  String get queue_settings_title;

  /// No description provided for @queue_settings_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get queue_settings_breadcrumb;

  /// No description provided for @queue_settings_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see queue settings.'**
  String get queue_settings_no_access;

  /// No description provided for @queue_settings_save.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get queue_settings_save;

  /// No description provided for @queue_settings_saved.
  ///
  /// In en, this message translates to:
  /// **'Queue settings saved.'**
  String get queue_settings_saved;

  /// No description provided for @queue_set_section_queue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queue_set_section_queue;

  /// No description provided for @queue_set_enabled.
  ///
  /// In en, this message translates to:
  /// **'Walk-in queue'**
  String get queue_set_enabled;

  /// No description provided for @queue_set_enabled_hint.
  ///
  /// In en, this message translates to:
  /// **'Turn the whole queue on or off for this outlet.'**
  String get queue_set_enabled_hint;

  /// No description provided for @queue_set_paused.
  ///
  /// In en, this message translates to:
  /// **'Pause queue'**
  String get queue_set_paused;

  /// No description provided for @queue_set_paused_hint.
  ///
  /// In en, this message translates to:
  /// **'Stops guests joining from their phone. Hosts can still add tokens.'**
  String get queue_set_paused_hint;

  /// No description provided for @queue_set_self_join.
  ///
  /// In en, this message translates to:
  /// **'Let guests join from their phone'**
  String get queue_set_self_join;

  /// No description provided for @queue_set_self_join_hint.
  ///
  /// In en, this message translates to:
  /// **'Guests scan the QR code on the waiting-area monitor.'**
  String get queue_set_self_join_hint;

  /// No description provided for @queue_set_section_timing.
  ///
  /// In en, this message translates to:
  /// **'Timing'**
  String get queue_set_section_timing;

  /// No description provided for @queue_set_section_timing_hint.
  ///
  /// In en, this message translates to:
  /// **'Applies to new calls as soon as you save.'**
  String get queue_set_section_timing_hint;

  /// No description provided for @queue_set_grace.
  ///
  /// In en, this message translates to:
  /// **'Grace period (minutes)'**
  String get queue_set_grace;

  /// No description provided for @queue_set_grace_hint.
  ///
  /// In en, this message translates to:
  /// **'How long a called party has to reach the desk. 1 to 60.'**
  String get queue_set_grace_hint;

  /// No description provided for @queue_set_auto.
  ///
  /// In en, this message translates to:
  /// **'Auto no-show after (minutes)'**
  String get queue_set_auto;

  /// No description provided for @queue_set_auto_hint.
  ///
  /// In en, this message translates to:
  /// **'Counted from the call. 0 turns it off, otherwise at least the grace period.'**
  String get queue_set_auto_hint;

  /// No description provided for @queue_set_per_party.
  ///
  /// In en, this message translates to:
  /// **'Minutes per party'**
  String get queue_set_per_party;

  /// No description provided for @queue_set_per_party_hint.
  ///
  /// In en, this message translates to:
  /// **'Used for the wait estimate until there are enough seatings today. 1 to 60.'**
  String get queue_set_per_party_hint;

  /// No description provided for @queue_set_fill.
  ///
  /// In en, this message translates to:
  /// **'Minimum table fill'**
  String get queue_set_fill;

  /// No description provided for @queue_set_fill_hint.
  ///
  /// In en, this message translates to:
  /// **'A party must fill at least this share of a table’s seats to be suggested. 0.1 to 1.'**
  String get queue_set_fill_hint;

  /// No description provided for @queue_set_err_range.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from {min} to {max}'**
  String queue_set_err_range(int min, int max);

  /// No description provided for @queue_set_err_auto.
  ///
  /// In en, this message translates to:
  /// **'Enter 0 to turn it off, or at least the grace period'**
  String get queue_set_err_auto;

  /// No description provided for @queue_set_err_fill.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from 0.1 to 1'**
  String get queue_set_err_fill;

  /// No description provided for @queue_set_err_languages.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one language'**
  String get queue_set_err_languages;

  /// No description provided for @queue_set_section_messages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get queue_set_section_messages;

  /// No description provided for @queue_set_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp updates'**
  String get queue_set_whatsapp;

  /// No description provided for @queue_set_whatsapp_hint.
  ///
  /// In en, this message translates to:
  /// **'Send token, call and no-show messages on WhatsApp.'**
  String get queue_set_whatsapp_hint;

  /// No description provided for @queue_set_sms.
  ///
  /// In en, this message translates to:
  /// **'SMS fallback'**
  String get queue_set_sms;

  /// No description provided for @queue_set_sms_hint.
  ///
  /// In en, this message translates to:
  /// **'Send an SMS when WhatsApp fails.'**
  String get queue_set_sms_hint;

  /// No description provided for @queue_set_locale.
  ///
  /// In en, this message translates to:
  /// **'Message language'**
  String get queue_set_locale;

  /// No description provided for @queue_set_section_monitor.
  ///
  /// In en, this message translates to:
  /// **'Waiting-area monitor'**
  String get queue_set_section_monitor;

  /// No description provided for @queue_set_section_monitor_hint.
  ///
  /// In en, this message translates to:
  /// **'Languages rotate every 15 seconds.'**
  String get queue_set_section_monitor_hint;

  /// No description provided for @queue_set_languages.
  ///
  /// In en, this message translates to:
  /// **'Monitor languages'**
  String get queue_set_languages;

  /// No description provided for @queue_set_promo_1.
  ///
  /// In en, this message translates to:
  /// **'Promo line 1'**
  String get queue_set_promo_1;

  /// No description provided for @queue_set_promo_2.
  ///
  /// In en, this message translates to:
  /// **'Promo line 2'**
  String get queue_set_promo_2;

  /// No description provided for @queue_lang_en.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get queue_lang_en;

  /// No description provided for @queue_lang_ta.
  ///
  /// In en, this message translates to:
  /// **'Tamil'**
  String get queue_lang_ta;

  /// No description provided for @queue_lang_hi.
  ///
  /// In en, this message translates to:
  /// **'Hindi'**
  String get queue_lang_hi;

  /// No description provided for @crm_title.
  ///
  /// In en, this message translates to:
  /// **'Customers & bookings'**
  String get crm_title;

  /// No description provided for @crm_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get crm_breadcrumb;

  /// No description provided for @crm_tab_customers.
  ///
  /// In en, this message translates to:
  /// **'Customers'**
  String get crm_tab_customers;

  /// No description provided for @crm_tab_reservations.
  ///
  /// In en, this message translates to:
  /// **'Reservations'**
  String get crm_tab_reservations;

  /// No description provided for @crm_tab_tiers.
  ///
  /// In en, this message translates to:
  /// **'Loyalty tiers'**
  String get crm_tab_tiers;

  /// No description provided for @crm_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see customers on this device.'**
  String get crm_no_access;

  /// No description provided for @crm_reservations_placeholder_title.
  ///
  /// In en, this message translates to:
  /// **'Reservations'**
  String get crm_reservations_placeholder_title;

  /// No description provided for @crm_reservations_placeholder_message.
  ///
  /// In en, this message translates to:
  /// **'The reservations list appears here.'**
  String get crm_reservations_placeholder_message;

  /// No description provided for @crm_nav_badge_label.
  ///
  /// In en, this message translates to:
  /// **'{count} unconfirmed bookings today'**
  String crm_nav_badge_label(int count);

  /// No description provided for @crm_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get crm_close;

  /// No description provided for @crm_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get crm_cancel;

  /// No description provided for @crm_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get crm_save;

  /// No description provided for @crm_create.
  ///
  /// In en, this message translates to:
  /// **'Create customer'**
  String get crm_create;

  /// No description provided for @crm_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get crm_edit;

  /// No description provided for @crm_view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get crm_view;

  /// No description provided for @crm_details.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get crm_details;

  /// No description provided for @crm_back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get crm_back;

  /// No description provided for @crm_erased_badge.
  ///
  /// In en, this message translates to:
  /// **'Erased'**
  String get crm_erased_badge;

  /// No description provided for @crm_no_phone.
  ///
  /// In en, this message translates to:
  /// **'No phone'**
  String get crm_no_phone;

  /// No description provided for @crm_last_visit_today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get crm_last_visit_today;

  /// No description provided for @crm_last_visit_never.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get crm_last_visit_never;

  /// No description provided for @crm_search_label.
  ///
  /// In en, this message translates to:
  /// **'Search customers'**
  String get crm_search_label;

  /// No description provided for @crm_search_hint.
  ///
  /// In en, this message translates to:
  /// **'Search name or phone'**
  String get crm_search_hint;

  /// No description provided for @crm_filter_tier.
  ///
  /// In en, this message translates to:
  /// **'Tier'**
  String get crm_filter_tier;

  /// No description provided for @crm_filter_segment.
  ///
  /// In en, this message translates to:
  /// **'Segment'**
  String get crm_filter_segment;

  /// No description provided for @crm_tier_all.
  ///
  /// In en, this message translates to:
  /// **'All tiers'**
  String get crm_tier_all;

  /// No description provided for @crm_segment_all.
  ///
  /// In en, this message translates to:
  /// **'All segments'**
  String get crm_segment_all;

  /// No description provided for @crm_segment_birthday.
  ///
  /// In en, this message translates to:
  /// **'Birthday this week'**
  String get crm_segment_birthday;

  /// No description provided for @crm_segment_lapsed.
  ///
  /// In en, this message translates to:
  /// **'Not visited {days} days'**
  String crm_segment_lapsed(int days);

  /// No description provided for @crm_import_button.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get crm_import_button;

  /// No description provided for @crm_new_customer.
  ///
  /// In en, this message translates to:
  /// **'New customer'**
  String get crm_new_customer;

  /// No description provided for @crm_col_customer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get crm_col_customer;

  /// No description provided for @crm_col_tier.
  ///
  /// In en, this message translates to:
  /// **'Tier'**
  String get crm_col_tier;

  /// No description provided for @crm_col_points.
  ///
  /// In en, this message translates to:
  /// **'Points'**
  String get crm_col_points;

  /// No description provided for @crm_col_visits.
  ///
  /// In en, this message translates to:
  /// **'Visits'**
  String get crm_col_visits;

  /// No description provided for @crm_col_spend.
  ///
  /// In en, this message translates to:
  /// **'Lifetime spend'**
  String get crm_col_spend;

  /// No description provided for @crm_col_last_visit.
  ///
  /// In en, this message translates to:
  /// **'Last visit'**
  String get crm_col_last_visit;

  /// No description provided for @crm_col_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get crm_col_actions;

  /// No description provided for @crm_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No customers yet'**
  String get crm_empty_title;

  /// No description provided for @crm_empty_message.
  ///
  /// In en, this message translates to:
  /// **'Customers appear here when they book, join the queue or are added at the till.'**
  String get crm_empty_message;

  /// No description provided for @crm_empty_filtered_title.
  ///
  /// In en, this message translates to:
  /// **'No customers found'**
  String get crm_empty_filtered_title;

  /// No description provided for @crm_empty_filtered_message.
  ///
  /// In en, this message translates to:
  /// **'Try a different search or filter.'**
  String get crm_empty_filtered_message;

  /// No description provided for @crm_pager_range.
  ///
  /// In en, this message translates to:
  /// **'{first}–{last} of {total}'**
  String crm_pager_range(int first, int last, int total);

  /// No description provided for @crm_pager_prev.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get crm_pager_prev;

  /// No description provided for @crm_pager_next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get crm_pager_next;

  /// No description provided for @crm_form_new_title.
  ///
  /// In en, this message translates to:
  /// **'New customer'**
  String get crm_form_new_title;

  /// No description provided for @crm_form_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit customer'**
  String get crm_form_edit_title;

  /// No description provided for @crm_form_erased_notice.
  ///
  /// In en, this message translates to:
  /// **'This customer was erased. The profile can’t be edited.'**
  String get crm_form_erased_notice;

  /// No description provided for @crm_form_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get crm_form_name;

  /// No description provided for @crm_form_phone.
  ///
  /// In en, this message translates to:
  /// **'Mobile'**
  String get crm_form_phone;

  /// No description provided for @crm_form_phone_hint.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get crm_form_phone_hint;

  /// No description provided for @crm_form_phone_keep.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to keep {masked}'**
  String crm_form_phone_keep(String masked);

  /// No description provided for @crm_form_email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get crm_form_email;

  /// No description provided for @crm_form_birthday.
  ///
  /// In en, this message translates to:
  /// **'Birthday'**
  String get crm_form_birthday;

  /// No description provided for @crm_form_birthday_hint.
  ///
  /// In en, this message translates to:
  /// **'DD-MM, for example 22-11'**
  String get crm_form_birthday_hint;

  /// No description provided for @crm_form_tier.
  ///
  /// In en, this message translates to:
  /// **'Tier'**
  String get crm_form_tier;

  /// No description provided for @crm_form_points.
  ///
  /// In en, this message translates to:
  /// **'Points balance'**
  String get crm_form_points;

  /// No description provided for @crm_form_notes.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get crm_form_notes;

  /// No description provided for @crm_form_consent.
  ///
  /// In en, this message translates to:
  /// **'Consent'**
  String get crm_form_consent;

  /// No description provided for @crm_consent_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp offers'**
  String get crm_consent_whatsapp;

  /// No description provided for @crm_consent_sms.
  ///
  /// In en, this message translates to:
  /// **'SMS'**
  String get crm_consent_sms;

  /// No description provided for @crm_consent_email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get crm_consent_email;

  /// No description provided for @crm_consent_none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get crm_consent_none;

  /// No description provided for @crm_visit_history.
  ///
  /// In en, this message translates to:
  /// **'Visit history'**
  String get crm_visit_history;

  /// No description provided for @crm_adjust_points.
  ///
  /// In en, this message translates to:
  /// **'Adjust points'**
  String get crm_adjust_points;

  /// No description provided for @crm_erase_button.
  ///
  /// In en, this message translates to:
  /// **'Erase data'**
  String get crm_erase_button;

  /// No description provided for @crm_saved_toast.
  ///
  /// In en, this message translates to:
  /// **'Saved {name}.'**
  String crm_saved_toast(String name);

  /// No description provided for @crm_created_toast.
  ///
  /// In en, this message translates to:
  /// **'Added {name}.'**
  String crm_created_toast(String name);

  /// No description provided for @crm_err_field_required.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get crm_err_field_required;

  /// No description provided for @crm_err_field_invalid.
  ///
  /// In en, this message translates to:
  /// **'Check this value'**
  String get crm_err_field_invalid;

  /// No description provided for @crm_err_field_too_long.
  ///
  /// In en, this message translates to:
  /// **'This is too long'**
  String get crm_err_field_too_long;

  /// No description provided for @crm_adjust_title.
  ///
  /// In en, this message translates to:
  /// **'Adjust points'**
  String get crm_adjust_title;

  /// No description provided for @crm_adjust_subtitle.
  ///
  /// In en, this message translates to:
  /// **'{name} has {balance} points.'**
  String crm_adjust_subtitle(String name, String balance);

  /// No description provided for @crm_adjust_points_label.
  ///
  /// In en, this message translates to:
  /// **'Points (use − to take away)'**
  String get crm_adjust_points_label;

  /// No description provided for @crm_adjust_points_hint.
  ///
  /// In en, this message translates to:
  /// **'For example 100 or -50'**
  String get crm_adjust_points_hint;

  /// No description provided for @crm_adjust_reason_label.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get crm_adjust_reason_label;

  /// No description provided for @crm_adjust_reason_hint.
  ///
  /// In en, this message translates to:
  /// **'For example Complaint goodwill'**
  String get crm_adjust_reason_hint;

  /// No description provided for @crm_adjust_save.
  ///
  /// In en, this message translates to:
  /// **'Adjust points'**
  String get crm_adjust_save;

  /// No description provided for @crm_adjust_toast.
  ///
  /// In en, this message translates to:
  /// **'{name} now has {balance} points.'**
  String crm_adjust_toast(String name, String balance);

  /// No description provided for @crm_adjust_err_zero.
  ///
  /// In en, this message translates to:
  /// **'Enter a number of points that isn’t 0'**
  String get crm_adjust_err_zero;

  /// No description provided for @crm_adjust_err_number.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number'**
  String get crm_adjust_err_number;

  /// No description provided for @crm_adjust_err_large.
  ///
  /// In en, this message translates to:
  /// **'Use 100,000 points or fewer'**
  String get crm_adjust_err_large;

  /// No description provided for @crm_adjust_err_reason_short.
  ///
  /// In en, this message translates to:
  /// **'Give a reason of at least 3 characters'**
  String get crm_adjust_err_reason_short;

  /// No description provided for @crm_adjust_err_reason_long.
  ///
  /// In en, this message translates to:
  /// **'Keep the reason to 120 characters'**
  String get crm_adjust_err_reason_long;

  /// No description provided for @crm_adjust_err_negative.
  ///
  /// In en, this message translates to:
  /// **'That would take the balance below zero'**
  String get crm_adjust_err_negative;

  /// No description provided for @crm_erase_title.
  ///
  /// In en, this message translates to:
  /// **'Erase {name}?'**
  String crm_erase_title(String name);

  /// No description provided for @crm_erase_message.
  ///
  /// In en, this message translates to:
  /// **'This removes the phone number, email, birthday and notes. Visits and spend stay in the reports. This can’t be undone.'**
  String get crm_erase_message;

  /// No description provided for @crm_erase_type_label.
  ///
  /// In en, this message translates to:
  /// **'Type {word} to confirm'**
  String crm_erase_type_label(String word);

  /// No description provided for @crm_erase_confirm.
  ///
  /// In en, this message translates to:
  /// **'Erase'**
  String get crm_erase_confirm;

  /// No description provided for @crm_erase_toast.
  ///
  /// In en, this message translates to:
  /// **'Customer data erased.'**
  String get crm_erase_toast;

  /// No description provided for @crm_import_title.
  ///
  /// In en, this message translates to:
  /// **'Import customers'**
  String get crm_import_title;

  /// No description provided for @crm_import_hint.
  ///
  /// In en, this message translates to:
  /// **'CSV columns: name, mobile, email, birthday, whatsapp_consent, sms_consent, email_consent. Existing numbers only fill empty fields.'**
  String get crm_import_hint;

  /// No description provided for @crm_import_choose.
  ///
  /// In en, this message translates to:
  /// **'Choose CSV file'**
  String get crm_import_choose;

  /// No description provided for @crm_import_paste_hint.
  ///
  /// In en, this message translates to:
  /// **'Or paste the CSV here'**
  String get crm_import_paste_hint;

  /// No description provided for @crm_import_upload.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get crm_import_upload;

  /// No description provided for @crm_import_done_title.
  ///
  /// In en, this message translates to:
  /// **'Import finished'**
  String get crm_import_done_title;

  /// No description provided for @crm_import_summary.
  ///
  /// In en, this message translates to:
  /// **'{created} created, {updated} updated.'**
  String crm_import_summary(int created, int updated);

  /// No description provided for @crm_import_errors_title.
  ///
  /// In en, this message translates to:
  /// **'{count} rows skipped'**
  String crm_import_errors_title(int count);

  /// No description provided for @crm_import_error_row.
  ///
  /// In en, this message translates to:
  /// **'Row {row}: {message}'**
  String crm_import_error_row(int row, String message);

  /// No description provided for @crm_contact_title.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get crm_contact_title;

  /// No description provided for @crm_visits_title.
  ///
  /// In en, this message translates to:
  /// **'Recent visits'**
  String get crm_visits_title;

  /// No description provided for @crm_visits_empty.
  ///
  /// In en, this message translates to:
  /// **'No visits yet.'**
  String get crm_visits_empty;

  /// No description provided for @crm_visit_no_invoice.
  ///
  /// In en, this message translates to:
  /// **'Bill'**
  String get crm_visit_no_invoice;

  /// No description provided for @crm_visit_points.
  ///
  /// In en, this message translates to:
  /// **'+{earned} / -{redeemed} pts'**
  String crm_visit_points(int earned, int redeemed);

  /// No description provided for @crm_upcoming_title.
  ///
  /// In en, this message translates to:
  /// **'Upcoming bookings'**
  String get crm_upcoming_title;

  /// No description provided for @crm_upcoming_empty.
  ///
  /// In en, this message translates to:
  /// **'No upcoming bookings.'**
  String get crm_upcoming_empty;

  /// No description provided for @crm_party_of.
  ///
  /// In en, this message translates to:
  /// **'{count} guests'**
  String crm_party_of(int count);

  /// No description provided for @crm_ledger_title.
  ///
  /// In en, this message translates to:
  /// **'Points ledger'**
  String get crm_ledger_title;

  /// No description provided for @crm_ledger_empty.
  ///
  /// In en, this message translates to:
  /// **'No points activity yet.'**
  String get crm_ledger_empty;

  /// No description provided for @crm_ledger_earn.
  ///
  /// In en, this message translates to:
  /// **'Earned'**
  String get crm_ledger_earn;

  /// No description provided for @crm_ledger_redeem.
  ///
  /// In en, this message translates to:
  /// **'Redeemed'**
  String get crm_ledger_redeem;

  /// No description provided for @crm_ledger_adjust.
  ///
  /// In en, this message translates to:
  /// **'Adjusted'**
  String get crm_ledger_adjust;

  /// No description provided for @crm_ledger_reverse.
  ///
  /// In en, this message translates to:
  /// **'Reversed'**
  String get crm_ledger_reverse;

  /// No description provided for @crm_tiers_view_only.
  ///
  /// In en, this message translates to:
  /// **'You can see the loyalty rules but not change them.'**
  String get crm_tiers_view_only;

  /// No description provided for @crm_rules_title.
  ///
  /// In en, this message translates to:
  /// **'Earn and redeem rules'**
  String get crm_rules_title;

  /// No description provided for @crm_rule_enabled.
  ///
  /// In en, this message translates to:
  /// **'Loyalty is on'**
  String get crm_rule_enabled;

  /// No description provided for @crm_rule_earn.
  ///
  /// In en, this message translates to:
  /// **'Points per ₹100'**
  String get crm_rule_earn;

  /// No description provided for @crm_rule_earn_hint.
  ///
  /// In en, this message translates to:
  /// **'Before the tier multiplier. 0 to 100.'**
  String get crm_rule_earn_hint;

  /// No description provided for @crm_rule_point_value.
  ///
  /// In en, this message translates to:
  /// **'Value of 1 point (₹)'**
  String get crm_rule_point_value;

  /// No description provided for @crm_rule_point_value_hint.
  ///
  /// In en, this message translates to:
  /// **'0.01 to 10.'**
  String get crm_rule_point_value_hint;

  /// No description provided for @crm_rule_min_redeem.
  ///
  /// In en, this message translates to:
  /// **'Minimum points to redeem'**
  String get crm_rule_min_redeem;

  /// No description provided for @crm_rule_max_percent.
  ///
  /// In en, this message translates to:
  /// **'Most of a bill paid by points (%)'**
  String get crm_rule_max_percent;

  /// No description provided for @crm_rule_max_percent_hint.
  ///
  /// In en, this message translates to:
  /// **'1 to 100.'**
  String get crm_rule_max_percent_hint;

  /// No description provided for @crm_rule_lapsed_days.
  ///
  /// In en, this message translates to:
  /// **'Lapsed after (days)'**
  String get crm_rule_lapsed_days;

  /// No description provided for @crm_rule_lapsed_hint.
  ///
  /// In en, this message translates to:
  /// **'Used by the “Not visited” filter.'**
  String get crm_rule_lapsed_hint;

  /// No description provided for @crm_rule_liquor.
  ///
  /// In en, this message translates to:
  /// **'Earn points on liquor'**
  String get crm_rule_liquor;

  /// No description provided for @crm_rule_liquor_hint.
  ///
  /// In en, this message translates to:
  /// **'Off by default. Check the excise rules for liquor promotions first.'**
  String get crm_rule_liquor_hint;

  /// No description provided for @crm_tiers_title.
  ///
  /// In en, this message translates to:
  /// **'Tiers'**
  String get crm_tiers_title;

  /// No description provided for @crm_tiers_hint.
  ///
  /// In en, this message translates to:
  /// **'Tiers follow lifetime spend. The first tier starts at ₹0.'**
  String get crm_tiers_hint;

  /// No description provided for @crm_tier_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get crm_tier_name;

  /// No description provided for @crm_tier_from_spend.
  ///
  /// In en, this message translates to:
  /// **'From lifetime spend (₹)'**
  String get crm_tier_from_spend;

  /// No description provided for @crm_tier_multiplier.
  ///
  /// In en, this message translates to:
  /// **'Points multiplier (×)'**
  String get crm_tier_multiplier;

  /// No description provided for @crm_tier_add.
  ///
  /// In en, this message translates to:
  /// **'Add tier'**
  String get crm_tier_add;

  /// No description provided for @crm_tier_remove.
  ///
  /// In en, this message translates to:
  /// **'Remove tier'**
  String get crm_tier_remove;

  /// No description provided for @crm_tier_new_name.
  ///
  /// In en, this message translates to:
  /// **'New tier'**
  String get crm_tier_new_name;

  /// No description provided for @crm_tiers_err_empty.
  ///
  /// In en, this message translates to:
  /// **'Add at least one tier.'**
  String get crm_tiers_err_empty;

  /// No description provided for @crm_tiers_err_name.
  ///
  /// In en, this message translates to:
  /// **'Every tier needs a name.'**
  String get crm_tiers_err_name;

  /// No description provided for @crm_tiers_err_first.
  ///
  /// In en, this message translates to:
  /// **'The first tier must start at ₹0.'**
  String get crm_tiers_err_first;

  /// No description provided for @crm_tiers_err_ascending.
  ///
  /// In en, this message translates to:
  /// **'Each tier must start above the one before it.'**
  String get crm_tiers_err_ascending;

  /// No description provided for @crm_tiers_err_duplicate.
  ///
  /// In en, this message translates to:
  /// **'Two tiers share the same key.'**
  String get crm_tiers_err_duplicate;

  /// No description provided for @crm_tiers_err_multiplier.
  ///
  /// In en, this message translates to:
  /// **'The multiplier must be between 1 and 10.'**
  String get crm_tiers_err_multiplier;

  /// No description provided for @crm_tiers_saved_toast.
  ///
  /// In en, this message translates to:
  /// **'Loyalty rules saved.'**
  String get crm_tiers_saved_toast;

  /// No description provided for @crm_pos_add_customer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get crm_pos_add_customer;

  /// No description provided for @crm_pos_remove_customer.
  ///
  /// In en, this message translates to:
  /// **'Remove customer'**
  String get crm_pos_remove_customer;

  /// No description provided for @crm_pos_points.
  ///
  /// In en, this message translates to:
  /// **'{points} pts'**
  String crm_pos_points(String points);

  /// No description provided for @crm_pick_title.
  ///
  /// In en, this message translates to:
  /// **'Add a customer'**
  String get crm_pick_title;

  /// No description provided for @crm_pick_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Find a guest by mobile number or name, or add a new one.'**
  String get crm_pick_subtitle;

  /// No description provided for @crm_pick_search_label.
  ///
  /// In en, this message translates to:
  /// **'Mobile or name'**
  String get crm_pick_search_label;

  /// No description provided for @crm_pick_search_hint.
  ///
  /// In en, this message translates to:
  /// **'98765 43210 or a name'**
  String get crm_pick_search_hint;

  /// No description provided for @crm_pick_no_match.
  ///
  /// In en, this message translates to:
  /// **'No customer matches. Type the full mobile number to add a new one.'**
  String get crm_pick_no_match;

  /// No description provided for @crm_pick_no_permission.
  ///
  /// In en, this message translates to:
  /// **'No customer has this number, and you can’t add customers.'**
  String get crm_pick_no_permission;

  /// No description provided for @crm_pick_not_found.
  ///
  /// In en, this message translates to:
  /// **'No customer has this number yet. Add them now.'**
  String get crm_pick_not_found;

  /// No description provided for @crm_pick_create.
  ///
  /// In en, this message translates to:
  /// **'Add and attach'**
  String get crm_pick_create;

  /// No description provided for @crm_pay_title.
  ///
  /// In en, this message translates to:
  /// **'Loyalty and deposits'**
  String get crm_pay_title;

  /// No description provided for @crm_pay_redeem_chip.
  ///
  /// In en, this message translates to:
  /// **'Redeem points · up to {points} pts ({amount})'**
  String crm_pay_redeem_chip(String points, String amount);

  /// No description provided for @crm_pay_deposit_chip.
  ///
  /// In en, this message translates to:
  /// **'Reservation deposit {amount} available'**
  String crm_pay_deposit_chip(String amount);

  /// No description provided for @crm_pay_points_label.
  ///
  /// In en, this message translates to:
  /// **'Points to redeem (up to {max})'**
  String crm_pay_points_label(String max);

  /// No description provided for @crm_pay_points_hint.
  ///
  /// In en, this message translates to:
  /// **'Balance {balance} pts. Redeeming {value}.'**
  String crm_pay_points_hint(String balance, String value);

  /// No description provided for @crm_pay_applied_points.
  ///
  /// In en, this message translates to:
  /// **'{points} points redeemed: {amount}'**
  String crm_pay_applied_points(String points, String amount);

  /// No description provided for @crm_pay_applied_deposit.
  ///
  /// In en, this message translates to:
  /// **'Reservation deposit applied: {amount}'**
  String crm_pay_applied_deposit(String amount);

  /// No description provided for @crm_pay_deposit_note.
  ///
  /// In en, this message translates to:
  /// **'The deposit was taken at booking, so the cash drawer doesn’t open for it.'**
  String get crm_pay_deposit_note;

  /// No description provided for @crm_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get crm_err_generic;

  /// No description provided for @crm_err_network.
  ///
  /// In en, this message translates to:
  /// **'Can’t reach the server. Check the connection.'**
  String get crm_err_network;

  /// No description provided for @crm_err_customer_exists.
  ///
  /// In en, this message translates to:
  /// **'A customer with this mobile number already exists.'**
  String get crm_err_customer_exists;

  /// No description provided for @crm_err_phone_invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid mobile number.'**
  String get crm_err_phone_invalid;

  /// No description provided for @crm_err_name_required.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get crm_err_name_required;

  /// No description provided for @crm_err_customer_erased.
  ///
  /// In en, this message translates to:
  /// **'This customer was erased and can’t be changed.'**
  String get crm_err_customer_erased;

  /// No description provided for @crm_err_customer_not_found.
  ///
  /// In en, this message translates to:
  /// **'Customer not found.'**
  String get crm_err_customer_not_found;

  /// No description provided for @crm_err_negative_balance.
  ///
  /// In en, this message translates to:
  /// **'That would take the points balance below zero.'**
  String get crm_err_negative_balance;

  /// No description provided for @crm_err_confirm_required.
  ///
  /// In en, this message translates to:
  /// **'Type ERASE to confirm.'**
  String get crm_err_confirm_required;

  /// No description provided for @crm_err_csv_invalid.
  ///
  /// In en, this message translates to:
  /// **'The CSV file couldn’t be read. Check the header row.'**
  String get crm_err_csv_invalid;

  /// No description provided for @crm_err_order_closed.
  ///
  /// In en, this message translates to:
  /// **'This order is closed, so its customer can’t change.'**
  String get crm_err_order_closed;

  /// No description provided for @crm_err_loyalty_no_customer.
  ///
  /// In en, this message translates to:
  /// **'Add a customer to the order before redeeming points.'**
  String get crm_err_loyalty_no_customer;

  /// No description provided for @crm_err_loyalty_insufficient.
  ///
  /// In en, this message translates to:
  /// **'The customer doesn’t have enough points.'**
  String get crm_err_loyalty_insufficient;

  /// No description provided for @crm_err_loyalty_over_limit.
  ///
  /// In en, this message translates to:
  /// **'That is more than can be redeemed on this bill.'**
  String get crm_err_loyalty_over_limit;

  /// No description provided for @crm_err_config_invalid.
  ///
  /// In en, this message translates to:
  /// **'The loyalty rules aren’t valid. Check the tiers and numbers.'**
  String get crm_err_config_invalid;

  /// No description provided for @res_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see reservations.'**
  String get res_no_access;

  /// No description provided for @res_page_title.
  ///
  /// In en, this message translates to:
  /// **'Reservations'**
  String get res_page_title;

  /// No description provided for @res_page_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Guests & displays'**
  String get res_page_breadcrumb;

  /// No description provided for @res_title_today.
  ///
  /// In en, this message translates to:
  /// **'Today’s reservations'**
  String get res_title_today;

  /// No description provided for @res_title_day.
  ///
  /// In en, this message translates to:
  /// **'Reservations · {date}'**
  String res_title_day(String date);

  /// No description provided for @res_summary_bookings.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 booking} other{{count} bookings}}'**
  String res_summary_bookings(int count);

  /// No description provided for @res_summary_guests.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 guest} other{{count} guests}}'**
  String res_summary_guests(int count);

  /// No description provided for @res_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No reservations this day'**
  String get res_empty_title;

  /// No description provided for @res_empty_message.
  ///
  /// In en, this message translates to:
  /// **'Bookings from the host desk and the online page show here.'**
  String get res_empty_message;

  /// No description provided for @res_new.
  ///
  /// In en, this message translates to:
  /// **'New reservation'**
  String get res_new;

  /// No description provided for @res_today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get res_today;

  /// No description provided for @res_refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get res_refresh;

  /// No description provided for @res_day_prev.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get res_day_prev;

  /// No description provided for @res_day_next.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get res_day_next;

  /// No description provided for @res_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get res_close;

  /// No description provided for @res_retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get res_retry;

  /// No description provided for @res_col_time.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get res_col_time;

  /// No description provided for @res_col_guest.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get res_col_guest;

  /// No description provided for @res_col_party.
  ///
  /// In en, this message translates to:
  /// **'Party'**
  String get res_col_party;

  /// No description provided for @res_col_table.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get res_col_table;

  /// No description provided for @res_col_deposit.
  ///
  /// In en, this message translates to:
  /// **'Deposit'**
  String get res_col_deposit;

  /// No description provided for @res_col_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get res_col_status;

  /// No description provided for @res_col_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get res_col_actions;

  /// No description provided for @res_party_short.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 guest} other{{count} guests}}'**
  String res_party_short(int count);

  /// No description provided for @res_needs_tables.
  ///
  /// In en, this message translates to:
  /// **'Needs tables'**
  String get res_needs_tables;

  /// No description provided for @res_hold_over.
  ///
  /// In en, this message translates to:
  /// **'Hold over'**
  String get res_hold_over;

  /// No description provided for @res_area_any.
  ///
  /// In en, this message translates to:
  /// **'Any area'**
  String get res_area_any;

  /// No description provided for @res_status_unconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Unconfirmed'**
  String get res_status_unconfirmed;

  /// No description provided for @res_status_confirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get res_status_confirmed;

  /// No description provided for @res_status_seated.
  ///
  /// In en, this message translates to:
  /// **'Seated'**
  String get res_status_seated;

  /// No description provided for @res_status_completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get res_status_completed;

  /// No description provided for @res_status_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get res_status_cancelled;

  /// No description provided for @res_status_no_show.
  ///
  /// In en, this message translates to:
  /// **'No-show'**
  String get res_status_no_show;

  /// No description provided for @res_action_confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get res_action_confirm;

  /// No description provided for @res_action_seat.
  ///
  /// In en, this message translates to:
  /// **'Seat'**
  String get res_action_seat;

  /// No description provided for @res_action_complete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get res_action_complete;

  /// No description provided for @res_action_remind.
  ///
  /// In en, this message translates to:
  /// **'Send reminder'**
  String get res_action_remind;

  /// No description provided for @res_action_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get res_action_edit;

  /// No description provided for @res_action_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel booking'**
  String get res_action_cancel;

  /// No description provided for @res_action_no_show.
  ///
  /// In en, this message translates to:
  /// **'No-show'**
  String get res_action_no_show;

  /// No description provided for @res_deposit_none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get res_deposit_none;

  /// No description provided for @res_deposit_paid.
  ///
  /// In en, this message translates to:
  /// **'{amount} paid'**
  String res_deposit_paid(String amount);

  /// No description provided for @res_deposit_applied.
  ///
  /// In en, this message translates to:
  /// **'{amount} applied'**
  String res_deposit_applied(String amount);

  /// No description provided for @res_deposit_refunded.
  ///
  /// In en, this message translates to:
  /// **'{amount} refunded'**
  String res_deposit_refunded(String amount);

  /// No description provided for @res_deposit_forfeited.
  ///
  /// In en, this message translates to:
  /// **'{amount} kept'**
  String res_deposit_forfeited(String amount);

  /// No description provided for @res_deposit_due.
  ///
  /// In en, this message translates to:
  /// **'{amount} due'**
  String res_deposit_due(String amount);

  /// No description provided for @res_method_cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get res_method_cash;

  /// No description provided for @res_method_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get res_method_upi;

  /// No description provided for @res_method_card.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get res_method_card;

  /// No description provided for @res_wa_replied.
  ///
  /// In en, this message translates to:
  /// **'Replied “{text}”'**
  String res_wa_replied(String text);

  /// No description provided for @res_wa_message.
  ///
  /// In en, this message translates to:
  /// **'{kind} · {status}'**
  String res_wa_message(String kind, String status);

  /// No description provided for @res_wa_not_sent.
  ///
  /// In en, this message translates to:
  /// **'Not sent'**
  String get res_wa_not_sent;

  /// No description provided for @res_wa_no_consent.
  ///
  /// In en, this message translates to:
  /// **'No WhatsApp consent'**
  String get res_wa_no_consent;

  /// No description provided for @res_msg_confirmation.
  ///
  /// In en, this message translates to:
  /// **'Confirmation'**
  String get res_msg_confirmation;

  /// No description provided for @res_msg_reminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get res_msg_reminder;

  /// No description provided for @res_msg_cancellation.
  ///
  /// In en, this message translates to:
  /// **'Cancellation'**
  String get res_msg_cancellation;

  /// No description provided for @res_msg_no_show.
  ///
  /// In en, this message translates to:
  /// **'No-show notice'**
  String get res_msg_no_show;

  /// No description provided for @res_msg_ack.
  ///
  /// In en, this message translates to:
  /// **'Reply acknowledged'**
  String get res_msg_ack;

  /// No description provided for @res_msg_queued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get res_msg_queued;

  /// No description provided for @res_msg_sent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get res_msg_sent;

  /// No description provided for @res_msg_delivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get res_msg_delivered;

  /// No description provided for @res_msg_read.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get res_msg_read;

  /// No description provided for @res_msg_failed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get res_msg_failed;

  /// No description provided for @res_confirmed_toast.
  ///
  /// In en, this message translates to:
  /// **'{name} confirmed.'**
  String res_confirmed_toast(String name);

  /// No description provided for @res_seated_toast.
  ///
  /// In en, this message translates to:
  /// **'{name} seated at {tables}.'**
  String res_seated_toast(String name, String tables);

  /// No description provided for @res_completed_toast.
  ///
  /// In en, this message translates to:
  /// **'{name} marked complete.'**
  String res_completed_toast(String name);

  /// No description provided for @res_reminded_toast.
  ///
  /// In en, this message translates to:
  /// **'Reminder sent to {name}.'**
  String res_reminded_toast(String name);

  /// No description provided for @res_cancelled_toast.
  ///
  /// In en, this message translates to:
  /// **'Booking for {name} cancelled.'**
  String res_cancelled_toast(String name);

  /// No description provided for @res_no_show_toast.
  ///
  /// In en, this message translates to:
  /// **'{name} marked as no-show.'**
  String res_no_show_toast(String name);

  /// No description provided for @res_saved_toast.
  ///
  /// In en, this message translates to:
  /// **'Booking for {name} saved.'**
  String res_saved_toast(String name);

  /// No description provided for @res_cancel_title.
  ///
  /// In en, this message translates to:
  /// **'Cancel booking for {name}?'**
  String res_cancel_title(String name);

  /// No description provided for @res_cancel_message.
  ///
  /// In en, this message translates to:
  /// **'The table is released and the guest is told on WhatsApp.'**
  String get res_cancel_message;

  /// No description provided for @res_no_show_title.
  ///
  /// In en, this message translates to:
  /// **'Mark {name} as no-show?'**
  String res_no_show_title(String name);

  /// No description provided for @res_no_show_message.
  ///
  /// In en, this message translates to:
  /// **'The table is released and the booking is closed.'**
  String get res_no_show_message;

  /// No description provided for @res_close_deposit_label.
  ///
  /// In en, this message translates to:
  /// **'Deposit ({amount})'**
  String res_close_deposit_label(String amount);

  /// No description provided for @res_close_deposit_refund.
  ///
  /// In en, this message translates to:
  /// **'Refund the deposit'**
  String get res_close_deposit_refund;

  /// No description provided for @res_close_deposit_keep.
  ///
  /// In en, this message translates to:
  /// **'Keep the deposit'**
  String get res_close_deposit_keep;

  /// No description provided for @res_close_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get res_close_reason;

  /// No description provided for @res_close_back.
  ///
  /// In en, this message translates to:
  /// **'Keep booking'**
  String get res_close_back;

  /// No description provided for @res_form_title_new.
  ///
  /// In en, this message translates to:
  /// **'New reservation'**
  String get res_form_title_new;

  /// No description provided for @res_form_title_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit reservation'**
  String get res_form_title_edit;

  /// No description provided for @res_form_name.
  ///
  /// In en, this message translates to:
  /// **'Guest name'**
  String get res_form_name;

  /// No description provided for @res_form_phone.
  ///
  /// In en, this message translates to:
  /// **'Mobile'**
  String get res_form_phone;

  /// No description provided for @res_form_phone_keep.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to keep {masked}'**
  String res_form_phone_keep(String masked);

  /// No description provided for @res_form_party.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get res_form_party;

  /// No description provided for @res_form_area.
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get res_form_area;

  /// No description provided for @res_form_time.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get res_form_time;

  /// No description provided for @res_form_tables.
  ///
  /// In en, this message translates to:
  /// **'Tables'**
  String get res_form_tables;

  /// No description provided for @res_form_tables_hint.
  ///
  /// In en, this message translates to:
  /// **'Pick more than one to join tables.'**
  String get res_form_tables_hint;

  /// No description provided for @res_form_tables_none.
  ///
  /// In en, this message translates to:
  /// **'No table fits this time. Pick tables yourself, or save and assign later.'**
  String get res_form_tables_none;

  /// No description provided for @res_form_slots_hint.
  ///
  /// In en, this message translates to:
  /// **'Struck-out times are full.'**
  String get res_form_slots_hint;

  /// No description provided for @res_form_slots_need_party.
  ///
  /// In en, this message translates to:
  /// **'Enter the number of guests to see times.'**
  String get res_form_slots_need_party;

  /// No description provided for @res_form_slots_none.
  ///
  /// In en, this message translates to:
  /// **'No times on this day.'**
  String get res_form_slots_none;

  /// No description provided for @res_form_occasion.
  ///
  /// In en, this message translates to:
  /// **'Occasion (optional)'**
  String get res_form_occasion;

  /// No description provided for @res_form_notes.
  ///
  /// In en, this message translates to:
  /// **'Notes (optional)'**
  String get res_form_notes;

  /// No description provided for @res_form_consent.
  ///
  /// In en, this message translates to:
  /// **'Guest agrees to WhatsApp confirmation and reminders'**
  String get res_form_consent;

  /// No description provided for @res_form_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get res_form_status;

  /// No description provided for @res_form_create.
  ///
  /// In en, this message translates to:
  /// **'Create booking'**
  String get res_form_create;

  /// No description provided for @res_form_save.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get res_form_save;

  /// No description provided for @res_form_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get res_form_cancel;

  /// No description provided for @res_form_err_name.
  ///
  /// In en, this message translates to:
  /// **'Enter the guest’s name'**
  String get res_form_err_name;

  /// No description provided for @res_form_err_phone.
  ///
  /// In en, this message translates to:
  /// **'Enter a 10-digit mobile number'**
  String get res_form_err_phone;

  /// No description provided for @res_form_err_consent_phone.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp needs a mobile number'**
  String get res_form_err_consent_phone;

  /// No description provided for @res_form_err_party.
  ///
  /// In en, this message translates to:
  /// **'Enter 1 to 50 guests'**
  String get res_form_err_party;

  /// No description provided for @res_form_err_deposit.
  ///
  /// In en, this message translates to:
  /// **'Enter the deposit amount'**
  String get res_form_err_deposit;

  /// No description provided for @res_table_chip.
  ///
  /// In en, this message translates to:
  /// **'{name} · {seats}'**
  String res_table_chip(String name, int seats);

  /// No description provided for @res_table_chip_busy.
  ///
  /// In en, this message translates to:
  /// **'{name} · {seats} (booked)'**
  String res_table_chip_busy(String name, int seats);

  /// No description provided for @res_deposit_title.
  ///
  /// In en, this message translates to:
  /// **'Deposit'**
  String get res_deposit_title;

  /// No description provided for @res_deposit_required.
  ///
  /// In en, this message translates to:
  /// **'This party size asks for {amount}.'**
  String res_deposit_required(String amount);

  /// No description provided for @res_deposit_received.
  ///
  /// In en, this message translates to:
  /// **'Deposit received now'**
  String get res_deposit_received;

  /// No description provided for @res_deposit_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount (₹)'**
  String get res_deposit_amount;

  /// No description provided for @res_deposit_reference.
  ///
  /// In en, this message translates to:
  /// **'Reference (optional)'**
  String get res_deposit_reference;

  /// No description provided for @res_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get res_err_generic;

  /// No description provided for @res_err_network.
  ///
  /// In en, this message translates to:
  /// **'Can’t reach the server. Check the connection.'**
  String get res_err_network;

  /// No description provided for @res_err_slot_closed.
  ///
  /// In en, this message translates to:
  /// **'The venue is closed at that time.'**
  String get res_err_slot_closed;

  /// No description provided for @res_err_table_conflict.
  ///
  /// In en, this message translates to:
  /// **'{tables} is already booked at that time.'**
  String res_err_table_conflict(String tables);

  /// No description provided for @res_err_table_conflict_generic.
  ///
  /// In en, this message translates to:
  /// **'A chosen table is already booked at that time.'**
  String get res_err_table_conflict_generic;

  /// No description provided for @res_err_table_occupied.
  ///
  /// In en, this message translates to:
  /// **'{tables} is occupied right now.'**
  String res_err_table_occupied(String tables);

  /// No description provided for @res_err_table_occupied_generic.
  ///
  /// In en, this message translates to:
  /// **'A table of this booking is occupied right now.'**
  String get res_err_table_occupied_generic;

  /// No description provided for @res_err_phone_invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid 10-digit mobile number.'**
  String get res_err_phone_invalid;

  /// No description provided for @res_err_consent_required.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp needs a mobile number and the guest’s consent.'**
  String get res_err_consent_required;

  /// No description provided for @res_err_party_invalid.
  ///
  /// In en, this message translates to:
  /// **'The number of guests is not allowed.'**
  String get res_err_party_invalid;

  /// No description provided for @res_err_closed.
  ///
  /// In en, this message translates to:
  /// **'This booking is already closed.'**
  String get res_err_closed;

  /// No description provided for @res_err_not_found.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t find that booking.'**
  String get res_err_not_found;

  /// No description provided for @res_err_deposit_paid.
  ///
  /// In en, this message translates to:
  /// **'The deposit is already recorded.'**
  String get res_err_deposit_paid;

  /// No description provided for @res_err_online_off.
  ///
  /// In en, this message translates to:
  /// **'Online booking is switched off.'**
  String get res_err_online_off;

  /// No description provided for @res_err_slot_unavailable.
  ///
  /// In en, this message translates to:
  /// **'That time was just taken. Please pick another time.'**
  String get res_err_slot_unavailable;

  /// No description provided for @res_err_party_too_large.
  ///
  /// In en, this message translates to:
  /// **'That is too many guests to book online. Please call us.'**
  String get res_err_party_too_large;

  /// No description provided for @res_err_too_far_ahead.
  ///
  /// In en, this message translates to:
  /// **'That date is too far ahead to book online.'**
  String get res_err_too_far_ahead;

  /// No description provided for @res_err_booking_limit.
  ///
  /// In en, this message translates to:
  /// **'You already have the most bookings we allow online.'**
  String get res_err_booking_limit;

  /// No description provided for @res_floor_seat_reservation.
  ///
  /// In en, this message translates to:
  /// **'Seat reservation'**
  String get res_floor_seat_reservation;

  /// No description provided for @res_settings_title.
  ///
  /// In en, this message translates to:
  /// **'Reservations'**
  String get res_settings_title;

  /// No description provided for @res_settings_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get res_settings_breadcrumb;

  /// No description provided for @res_settings_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see reservation settings.'**
  String get res_settings_no_access;

  /// No description provided for @res_settings_save.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get res_settings_save;

  /// No description provided for @res_settings_saved.
  ///
  /// In en, this message translates to:
  /// **'Reservation settings saved.'**
  String get res_settings_saved;

  /// No description provided for @res_set_section_booking.
  ///
  /// In en, this message translates to:
  /// **'Booking'**
  String get res_set_section_booking;

  /// No description provided for @res_set_enabled.
  ///
  /// In en, this message translates to:
  /// **'Reservations'**
  String get res_set_enabled;

  /// No description provided for @res_set_enabled_hint.
  ///
  /// In en, this message translates to:
  /// **'Turn bookings on or off for this outlet.'**
  String get res_set_enabled_hint;

  /// No description provided for @res_set_online.
  ///
  /// In en, this message translates to:
  /// **'Online booking'**
  String get res_set_online;

  /// No description provided for @res_set_online_hint.
  ///
  /// In en, this message translates to:
  /// **'Guests can request a table on the public booking page.'**
  String get res_set_online_hint;

  /// No description provided for @res_set_section_slots.
  ///
  /// In en, this message translates to:
  /// **'Times and tables'**
  String get res_set_section_slots;

  /// No description provided for @res_set_section_slots_hint.
  ///
  /// In en, this message translates to:
  /// **'Applies to new bookings as soon as you save.'**
  String get res_set_section_slots_hint;

  /// No description provided for @res_set_slot.
  ///
  /// In en, this message translates to:
  /// **'Time slot every'**
  String get res_set_slot;

  /// No description provided for @res_set_minutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} minutes'**
  String res_set_minutes(int minutes);

  /// No description provided for @res_set_duration.
  ///
  /// In en, this message translates to:
  /// **'Booking length (minutes)'**
  String get res_set_duration;

  /// No description provided for @res_set_duration_hint.
  ///
  /// In en, this message translates to:
  /// **'How long a table is held for one booking. 30 to 360.'**
  String get res_set_duration_hint;

  /// No description provided for @res_set_hold.
  ///
  /// In en, this message translates to:
  /// **'Hold time (minutes)'**
  String get res_set_hold;

  /// No description provided for @res_set_hold_hint.
  ///
  /// In en, this message translates to:
  /// **'After this long past the booking time the host is alerted.'**
  String get res_set_hold_hint;

  /// No description provided for @res_set_auto.
  ///
  /// In en, this message translates to:
  /// **'Auto no-show after (minutes)'**
  String get res_set_auto;

  /// No description provided for @res_set_auto_hint.
  ///
  /// In en, this message translates to:
  /// **'Counted from the booking time. 0 turns it off, otherwise at least the hold time.'**
  String get res_set_auto_hint;

  /// No description provided for @res_set_reserve_before.
  ///
  /// In en, this message translates to:
  /// **'Show Reserved before (minutes)'**
  String get res_set_reserve_before;

  /// No description provided for @res_set_reserve_before_hint.
  ///
  /// In en, this message translates to:
  /// **'A free table turns Reserved this long before the booking.'**
  String get res_set_reserve_before_hint;

  /// No description provided for @res_set_protect.
  ///
  /// In en, this message translates to:
  /// **'Protect from walk-ins (minutes)'**
  String get res_set_protect;

  /// No description provided for @res_set_protect_hint.
  ///
  /// In en, this message translates to:
  /// **'The walk-in queue does not offer a table booked within this time.'**
  String get res_set_protect_hint;

  /// No description provided for @res_set_section_hours.
  ///
  /// In en, this message translates to:
  /// **'Opening hours'**
  String get res_set_section_hours;

  /// No description provided for @res_set_section_hours_hint.
  ///
  /// In en, this message translates to:
  /// **'A closing time before the opening time means after midnight.'**
  String get res_set_section_hours_hint;

  /// No description provided for @res_set_hours_closed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get res_set_hours_closed;

  /// No description provided for @res_set_hours_open.
  ///
  /// In en, this message translates to:
  /// **'Opens {time}'**
  String res_set_hours_open(String time);

  /// No description provided for @res_set_hours_close.
  ///
  /// In en, this message translates to:
  /// **'Closes {time}'**
  String res_set_hours_close(String time);

  /// No description provided for @res_set_hours_next_day.
  ///
  /// In en, this message translates to:
  /// **'next day'**
  String get res_set_hours_next_day;

  /// No description provided for @res_day_mon.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get res_day_mon;

  /// No description provided for @res_day_tue.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get res_day_tue;

  /// No description provided for @res_day_wed.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get res_day_wed;

  /// No description provided for @res_day_thu.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get res_day_thu;

  /// No description provided for @res_day_fri.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get res_day_fri;

  /// No description provided for @res_day_sat.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get res_day_sat;

  /// No description provided for @res_day_sun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get res_day_sun;

  /// No description provided for @res_set_section_online.
  ///
  /// In en, this message translates to:
  /// **'Online booking limits'**
  String get res_set_section_online;

  /// No description provided for @res_set_last_booking.
  ///
  /// In en, this message translates to:
  /// **'Last booking before closing (minutes)'**
  String get res_set_last_booking;

  /// No description provided for @res_set_last_booking_hint.
  ///
  /// In en, this message translates to:
  /// **'The last time offered is this long before closing.'**
  String get res_set_last_booking_hint;

  /// No description provided for @res_set_max_party.
  ///
  /// In en, this message translates to:
  /// **'Largest online party'**
  String get res_set_max_party;

  /// No description provided for @res_set_max_party_hint.
  ///
  /// In en, this message translates to:
  /// **'Bigger groups are asked to call. 1 to 50.'**
  String get res_set_max_party_hint;

  /// No description provided for @res_set_max_days.
  ///
  /// In en, this message translates to:
  /// **'Book up to (days ahead)'**
  String get res_set_max_days;

  /// No description provided for @res_set_max_days_hint.
  ///
  /// In en, this message translates to:
  /// **'How far ahead guests can book online. 1 to 365.'**
  String get res_set_max_days_hint;

  /// No description provided for @res_set_free_cancel.
  ///
  /// In en, this message translates to:
  /// **'Free cancellation (hours before)'**
  String get res_set_free_cancel;

  /// No description provided for @res_set_free_cancel_hint.
  ///
  /// In en, this message translates to:
  /// **'Shown to guests. For information only.'**
  String get res_set_free_cancel_hint;

  /// No description provided for @res_set_section_deposit.
  ///
  /// In en, this message translates to:
  /// **'Deposits and reminders'**
  String get res_set_section_deposit;

  /// No description provided for @res_set_deposit_from.
  ///
  /// In en, this message translates to:
  /// **'Deposit from party of'**
  String get res_set_deposit_from;

  /// No description provided for @res_set_deposit_from_hint.
  ///
  /// In en, this message translates to:
  /// **'0 means never ask for a deposit.'**
  String get res_set_deposit_from_hint;

  /// No description provided for @res_set_deposit_per.
  ///
  /// In en, this message translates to:
  /// **'Deposit per person (₹)'**
  String get res_set_deposit_per;

  /// No description provided for @res_set_deposit_per_hint.
  ///
  /// In en, this message translates to:
  /// **'Multiplied by the party size.'**
  String get res_set_deposit_per_hint;

  /// No description provided for @res_set_reminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder (hours before)'**
  String get res_set_reminder;

  /// No description provided for @res_set_reminder_hint.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp reminder to guests who agreed. 0 turns it off.'**
  String get res_set_reminder_hint;

  /// No description provided for @res_set_err_range.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from {min} to {max}'**
  String res_set_err_range(int min, int max);

  /// No description provided for @res_set_err_auto.
  ///
  /// In en, this message translates to:
  /// **'Enter 0 to turn it off, or at least the hold time'**
  String get res_set_err_auto;

  /// No description provided for @res_set_err_hours.
  ///
  /// In en, this message translates to:
  /// **'Opening and closing time can’t be the same'**
  String get res_set_err_hours;

  /// No description provided for @res_pub_title.
  ///
  /// In en, this message translates to:
  /// **'Book a table'**
  String get res_pub_title;

  /// No description provided for @res_pub_off_title.
  ///
  /// In en, this message translates to:
  /// **'Online booking is not available'**
  String get res_pub_off_title;

  /// No description provided for @res_pub_off_body.
  ///
  /// In en, this message translates to:
  /// **'Please call us to book a table. Walk-ins are welcome too.'**
  String get res_pub_off_body;

  /// No description provided for @res_pub_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get res_pub_date;

  /// No description provided for @res_pub_guests.
  ///
  /// In en, this message translates to:
  /// **'Guests'**
  String get res_pub_guests;

  /// No description provided for @res_pub_party_option.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person} other{{count} people}}'**
  String res_pub_party_option(int count);

  /// No description provided for @res_pub_no_slots.
  ///
  /// In en, this message translates to:
  /// **'No times are available on this day. Try another date.'**
  String get res_pub_no_slots;

  /// No description provided for @res_pub_slots_hint.
  ///
  /// In en, this message translates to:
  /// **'Struck-out times are full. We keep your table for a short while after your time.'**
  String get res_pub_slots_hint;

  /// No description provided for @res_pub_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get res_pub_name;

  /// No description provided for @res_pub_phone.
  ///
  /// In en, this message translates to:
  /// **'Mobile (WhatsApp)'**
  String get res_pub_phone;

  /// No description provided for @res_pub_occasion.
  ///
  /// In en, this message translates to:
  /// **'Occasion (optional)'**
  String get res_pub_occasion;

  /// No description provided for @res_pub_occ_none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get res_pub_occ_none;

  /// No description provided for @res_pub_occ_birthday.
  ///
  /// In en, this message translates to:
  /// **'Birthday'**
  String get res_pub_occ_birthday;

  /// No description provided for @res_pub_occ_anniversary.
  ///
  /// In en, this message translates to:
  /// **'Anniversary'**
  String get res_pub_occ_anniversary;

  /// No description provided for @res_pub_occ_celebration.
  ///
  /// In en, this message translates to:
  /// **'Celebration'**
  String get res_pub_occ_celebration;

  /// No description provided for @res_pub_consent.
  ///
  /// In en, this message translates to:
  /// **'Send my booking and reminders on WhatsApp'**
  String get res_pub_consent;

  /// No description provided for @res_pub_book.
  ///
  /// In en, this message translates to:
  /// **'Request booking'**
  String get res_pub_book;

  /// No description provided for @res_pub_deposit_note.
  ///
  /// In en, this message translates to:
  /// **'A deposit of {amount} is payable at the venue. It is taken off your bill.'**
  String res_pub_deposit_note(String amount);

  /// No description provided for @res_pub_free_cancel.
  ///
  /// In en, this message translates to:
  /// **'Free cancellation up to {hours, plural, =1{1 hour} other{{hours} hours}} before.'**
  String res_pub_free_cancel(int hours);

  /// No description provided for @res_pub_good_to_know.
  ///
  /// In en, this message translates to:
  /// **'Good to know'**
  String get res_pub_good_to_know;

  /// No description provided for @res_pub_group_note.
  ///
  /// In en, this message translates to:
  /// **'Groups of more than {max}: please call us for packages.'**
  String res_pub_group_note(int max);

  /// No description provided for @res_pub_fix_things.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Fix 1 thing to request your booking} other{Fix {count} things to request your booking}}'**
  String res_pub_fix_things(int count);

  /// No description provided for @res_pub_err_name.
  ///
  /// In en, this message translates to:
  /// **'Enter your name (first name is enough)'**
  String get res_pub_err_name;

  /// No description provided for @res_pub_err_phone.
  ///
  /// In en, this message translates to:
  /// **'Enter a 10-digit mobile number'**
  String get res_pub_err_phone;

  /// No description provided for @res_pub_err_slot.
  ///
  /// In en, this message translates to:
  /// **'Pick a time'**
  String get res_pub_err_slot;

  /// No description provided for @res_pub_err_consent.
  ///
  /// In en, this message translates to:
  /// **'Please agree to get your booking on WhatsApp'**
  String get res_pub_err_consent;

  /// No description provided for @res_pub_not_found_title.
  ///
  /// In en, this message translates to:
  /// **'We can’t find this booking'**
  String get res_pub_not_found_title;

  /// No description provided for @res_pub_not_found_body.
  ///
  /// In en, this message translates to:
  /// **'Check the link in your WhatsApp message.'**
  String get res_pub_not_found_body;

  /// No description provided for @res_pub_cancel_button.
  ///
  /// In en, this message translates to:
  /// **'Cancel booking'**
  String get res_pub_cancel_button;

  /// No description provided for @res_pub_cancel_title.
  ///
  /// In en, this message translates to:
  /// **'Cancel this booking?'**
  String get res_pub_cancel_title;

  /// No description provided for @res_pub_cancel_body.
  ///
  /// In en, this message translates to:
  /// **'Your table will be released.'**
  String get res_pub_cancel_body;

  /// No description provided for @res_pub_cancel_keep.
  ///
  /// In en, this message translates to:
  /// **'Keep booking'**
  String get res_pub_cancel_keep;

  /// No description provided for @res_pub_cancel_confirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel booking'**
  String get res_pub_cancel_confirm;

  /// No description provided for @res_pub_status_unconfirmed_title.
  ///
  /// In en, this message translates to:
  /// **'Request received'**
  String get res_pub_status_unconfirmed_title;

  /// No description provided for @res_pub_status_unconfirmed_body.
  ///
  /// In en, this message translates to:
  /// **'The venue will confirm your table. You can also reply CONFIRM on WhatsApp.'**
  String get res_pub_status_unconfirmed_body;

  /// No description provided for @res_pub_status_confirmed_title.
  ///
  /// In en, this message translates to:
  /// **'Your table is confirmed'**
  String get res_pub_status_confirmed_title;

  /// No description provided for @res_pub_status_confirmed_body.
  ///
  /// In en, this message translates to:
  /// **'We look forward to seeing you.'**
  String get res_pub_status_confirmed_body;

  /// No description provided for @res_pub_status_seated_title.
  ///
  /// In en, this message translates to:
  /// **'Enjoy your visit'**
  String get res_pub_status_seated_title;

  /// No description provided for @res_pub_status_seated_body.
  ///
  /// In en, this message translates to:
  /// **'You are seated.'**
  String get res_pub_status_seated_body;

  /// No description provided for @res_pub_status_completed_title.
  ///
  /// In en, this message translates to:
  /// **'Thank you for visiting'**
  String get res_pub_status_completed_title;

  /// No description provided for @res_pub_status_completed_body.
  ///
  /// In en, this message translates to:
  /// **'We hope to see you again.'**
  String get res_pub_status_completed_body;

  /// No description provided for @res_pub_status_cancelled_title.
  ///
  /// In en, this message translates to:
  /// **'Booking cancelled'**
  String get res_pub_status_cancelled_title;

  /// No description provided for @res_pub_status_cancelled_body.
  ///
  /// In en, this message translates to:
  /// **'Your table has been released. You can book again any time.'**
  String get res_pub_status_cancelled_body;

  /// No description provided for @res_pub_status_no_show_title.
  ///
  /// In en, this message translates to:
  /// **'Marked as no-show'**
  String get res_pub_status_no_show_title;

  /// No description provided for @res_pub_status_no_show_body.
  ///
  /// In en, this message translates to:
  /// **'The table was released because we did not see you. Please call us if this is a mistake.'**
  String get res_pub_status_no_show_body;

  /// No description provided for @acc_title.
  ///
  /// In en, this message translates to:
  /// **'Accounting & day close'**
  String get acc_title;

  /// No description provided for @acc_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'People & money'**
  String get acc_breadcrumb;

  /// No description provided for @acc_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see accounting on this device.'**
  String get acc_no_access;

  /// No description provided for @acc_tab_day_close.
  ///
  /// In en, this message translates to:
  /// **'Day close'**
  String get acc_tab_day_close;

  /// No description provided for @acc_tab_expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get acc_tab_expenses;

  /// No description provided for @acc_tab_ledger.
  ///
  /// In en, this message translates to:
  /// **'Ledger'**
  String get acc_tab_ledger;

  /// No description provided for @acc_tab_payables.
  ///
  /// In en, this message translates to:
  /// **'Payables'**
  String get acc_tab_payables;

  /// No description provided for @acc_tab_receivables.
  ///
  /// In en, this message translates to:
  /// **'Receivables & house accounts'**
  String get acc_tab_receivables;

  /// No description provided for @acc_tab_bank.
  ///
  /// In en, this message translates to:
  /// **'Bank reconciliation'**
  String get acc_tab_bank;

  /// No description provided for @acc_tab_chart.
  ///
  /// In en, this message translates to:
  /// **'Chart of accounts'**
  String get acc_tab_chart;

  /// No description provided for @acc_tab_pnl.
  ///
  /// In en, this message translates to:
  /// **'P&L'**
  String get acc_tab_pnl;

  /// No description provided for @acc_export.
  ///
  /// In en, this message translates to:
  /// **'Export to Tally / Xero'**
  String get acc_export;

  /// No description provided for @acc_export_title.
  ///
  /// In en, this message translates to:
  /// **'Export to Tally / Xero'**
  String get acc_export_title;

  /// No description provided for @acc_export_body.
  ///
  /// In en, this message translates to:
  /// **'The export dialog is being finished and will open here.'**
  String get acc_export_body;

  /// No description provided for @acc_xreport.
  ///
  /// In en, this message translates to:
  /// **'X-report (shift)'**
  String get acc_xreport;

  /// No description provided for @acc_record_expense.
  ///
  /// In en, this message translates to:
  /// **'Record expense'**
  String get acc_record_expense;

  /// No description provided for @acc_placeholder_title.
  ///
  /// In en, this message translates to:
  /// **'This tab is coming together'**
  String get acc_placeholder_title;

  /// No description provided for @acc_placeholder_body.
  ///
  /// In en, this message translates to:
  /// **'It will appear here once it is merged.'**
  String get acc_placeholder_body;

  /// No description provided for @acc_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get acc_cancel;

  /// No description provided for @acc_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get acc_save;

  /// No description provided for @acc_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get acc_edit;

  /// No description provided for @acc_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get acc_close;

  /// No description provided for @acc_refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get acc_refresh;

  /// No description provided for @acc_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get acc_err_generic;

  /// No description provided for @acc_err_network.
  ///
  /// In en, this message translates to:
  /// **'Can’t reach the server. Check the connection and try again.'**
  String get acc_err_network;

  /// No description provided for @acc_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You don’t have permission to do that.'**
  String get acc_err_forbidden;

  /// No description provided for @acc_err_day_locked.
  ///
  /// In en, this message translates to:
  /// **'This day is locked, so it can’t be changed.'**
  String get acc_err_day_locked;

  /// No description provided for @acc_err_reason_required.
  ///
  /// In en, this message translates to:
  /// **'Give a reason for the cash difference.'**
  String get acc_err_reason_required;

  /// No description provided for @acc_err_pin_invalid.
  ///
  /// In en, this message translates to:
  /// **'That manager PIN is not valid.'**
  String get acc_err_pin_invalid;

  /// No description provided for @acc_err_overpayment.
  ///
  /// In en, this message translates to:
  /// **'That is more than is owed on the bills.'**
  String get acc_err_overpayment;

  /// No description provided for @acc_err_allocation.
  ///
  /// In en, this message translates to:
  /// **'The amounts per bill don’t add up to the payment.'**
  String get acc_err_allocation;

  /// No description provided for @acc_err_bill_below_paid.
  ///
  /// In en, this message translates to:
  /// **'The bill can’t be less than what is already paid.'**
  String get acc_err_bill_below_paid;

  /// No description provided for @acc_err_house_limit.
  ///
  /// In en, this message translates to:
  /// **'That would take the house account over its credit limit.'**
  String get acc_err_house_limit;

  /// No description provided for @acc_method_cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get acc_method_cash;

  /// No description provided for @acc_method_card.
  ///
  /// In en, this message translates to:
  /// **'Card (EDC batch)'**
  String get acc_method_card;

  /// No description provided for @acc_method_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get acc_method_upi;

  /// No description provided for @acc_method_house.
  ///
  /// In en, this message translates to:
  /// **'House accounts'**
  String get acc_method_house;

  /// No description provided for @acc_paid_from_drawer.
  ///
  /// In en, this message translates to:
  /// **'Cash drawer'**
  String get acc_paid_from_drawer;

  /// No description provided for @acc_paid_from_petty.
  ///
  /// In en, this message translates to:
  /// **'Petty cash'**
  String get acc_paid_from_petty;

  /// No description provided for @acc_paid_from_bank.
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get acc_paid_from_bank;

  /// No description provided for @acc_mode_neft.
  ///
  /// In en, this message translates to:
  /// **'NEFT'**
  String get acc_mode_neft;

  /// No description provided for @acc_mode_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get acc_mode_upi;

  /// No description provided for @acc_mode_cheque.
  ///
  /// In en, this message translates to:
  /// **'Cheque'**
  String get acc_mode_cheque;

  /// No description provided for @acc_mode_cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get acc_mode_cash;

  /// No description provided for @acc_settle_mode_bank.
  ///
  /// In en, this message translates to:
  /// **'Bank transfer'**
  String get acc_settle_mode_bank;

  /// No description provided for @acc_settle_mode_card.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get acc_settle_mode_card;

  /// No description provided for @acc_bill_open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get acc_bill_open;

  /// No description provided for @acc_bill_partly.
  ///
  /// In en, this message translates to:
  /// **'Partly paid'**
  String get acc_bill_partly;

  /// No description provided for @acc_bill_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get acc_bill_paid;

  /// No description provided for @acc_bill_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get acc_bill_cancelled;

  /// No description provided for @acc_entry_charge.
  ///
  /// In en, this message translates to:
  /// **'Charge'**
  String get acc_entry_charge;

  /// No description provided for @acc_entry_settlement.
  ///
  /// In en, this message translates to:
  /// **'Settlement'**
  String get acc_entry_settlement;

  /// No description provided for @acc_entry_adjustment.
  ///
  /// In en, this message translates to:
  /// **'Adjustment'**
  String get acc_entry_adjustment;

  /// No description provided for @acc_reason_change.
  ///
  /// In en, this message translates to:
  /// **'Change given wrongly'**
  String get acc_reason_change;

  /// No description provided for @acc_reason_payout.
  ///
  /// In en, this message translates to:
  /// **'Unrecorded payout'**
  String get acc_reason_payout;

  /// No description provided for @acc_reason_other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get acc_reason_other;

  /// No description provided for @acc_age_current.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get acc_age_current;

  /// No description provided for @acc_age_1_30.
  ///
  /// In en, this message translates to:
  /// **'1–30 days'**
  String get acc_age_1_30;

  /// No description provided for @acc_age_31_60.
  ///
  /// In en, this message translates to:
  /// **'31–60 days'**
  String get acc_age_31_60;

  /// No description provided for @acc_age_61_90.
  ///
  /// In en, this message translates to:
  /// **'61–90 days'**
  String get acc_age_61_90;

  /// No description provided for @acc_age_90_plus.
  ///
  /// In en, this message translates to:
  /// **'90+ days'**
  String get acc_age_90_plus;

  /// No description provided for @acc_z_title.
  ///
  /// In en, this message translates to:
  /// **'Z-report · {date}'**
  String acc_z_title(String date);

  /// No description provided for @acc_z_not_closed.
  ///
  /// In en, this message translates to:
  /// **'Not closed'**
  String get acc_z_not_closed;

  /// No description provided for @acc_z_locked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get acc_z_locked;

  /// No description provided for @acc_z_col_method.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get acc_z_col_method;

  /// No description provided for @acc_z_col_expected.
  ///
  /// In en, this message translates to:
  /// **'Expected'**
  String get acc_z_col_expected;

  /// No description provided for @acc_z_col_counted.
  ///
  /// In en, this message translates to:
  /// **'Counted / settled'**
  String get acc_z_col_counted;

  /// No description provided for @acc_z_col_difference.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get acc_z_col_difference;

  /// No description provided for @acc_z_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get acc_z_total;

  /// No description provided for @acc_z_on_credit.
  ///
  /// In en, this message translates to:
  /// **'On credit'**
  String get acc_z_on_credit;

  /// No description provided for @acc_z_voids.
  ///
  /// In en, this message translates to:
  /// **'Voids {amount} ({count})'**
  String acc_z_voids(String amount, int count);

  /// No description provided for @acc_z_discounts.
  ///
  /// In en, this message translates to:
  /// **'Discounts {amount} ({count})'**
  String acc_z_discounts(String amount, int count);

  /// No description provided for @acc_z_comps.
  ///
  /// In en, this message translates to:
  /// **'Comps {amount} ({count})'**
  String acc_z_comps(String amount, int count);

  /// No description provided for @acc_z_refunds.
  ///
  /// In en, this message translates to:
  /// **'Refunds {amount} ({count})'**
  String acc_z_refunds(String amount, int count);

  /// No description provided for @acc_z_paid_ins.
  ///
  /// In en, this message translates to:
  /// **'Paid in {amount}'**
  String acc_z_paid_ins(String amount);

  /// No description provided for @acc_z_paid_outs.
  ///
  /// In en, this message translates to:
  /// **'Paid out {amount}'**
  String acc_z_paid_outs(String amount);

  /// No description provided for @acc_z_drawer_expenses.
  ///
  /// In en, this message translates to:
  /// **'Drawer expenses {amount}'**
  String acc_z_drawer_expenses(String amount);

  /// No description provided for @acc_dc_title.
  ///
  /// In en, this message translates to:
  /// **'Close the day'**
  String get acc_dc_title;

  /// No description provided for @acc_dc_intro.
  ///
  /// In en, this message translates to:
  /// **'Count the cash drawer, then lock the day. Locked days can’t be edited.'**
  String get acc_dc_intro;

  /// No description provided for @acc_dc_change_date.
  ///
  /// In en, this message translates to:
  /// **'Change date'**
  String get acc_dc_change_date;

  /// No description provided for @acc_dc_col_note.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get acc_dc_col_note;

  /// No description provided for @acc_dc_col_count.
  ///
  /// In en, this message translates to:
  /// **'Count'**
  String get acc_dc_col_count;

  /// No description provided for @acc_dc_col_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get acc_dc_col_amount;

  /// No description provided for @acc_dc_coins.
  ///
  /// In en, this message translates to:
  /// **'Coins'**
  String get acc_dc_coins;

  /// No description provided for @acc_dc_notes_semantic.
  ///
  /// In en, this message translates to:
  /// **'Number of {face} notes'**
  String acc_dc_notes_semantic(int face);

  /// No description provided for @acc_dc_coins_semantic.
  ///
  /// In en, this message translates to:
  /// **'Coins total in rupees'**
  String get acc_dc_coins_semantic;

  /// No description provided for @acc_dc_counted.
  ///
  /// In en, this message translates to:
  /// **'Counted'**
  String get acc_dc_counted;

  /// No description provided for @acc_dc_difference.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get acc_dc_difference;

  /// No description provided for @acc_dc_opening_float.
  ///
  /// In en, this message translates to:
  /// **'Opening float'**
  String get acc_dc_opening_float;

  /// No description provided for @acc_dc_carried.
  ///
  /// In en, this message translates to:
  /// **'{amount} carried forward'**
  String acc_dc_carried(String amount);

  /// No description provided for @acc_dc_reason_label.
  ///
  /// In en, this message translates to:
  /// **'Reason for {amount} difference'**
  String acc_dc_reason_label(String amount);

  /// No description provided for @acc_dc_reason_optional.
  ///
  /// In en, this message translates to:
  /// **'A reason is optional within {amount}.'**
  String acc_dc_reason_optional(String amount);

  /// No description provided for @acc_dc_note_required.
  ///
  /// In en, this message translates to:
  /// **'Note (required for Other)'**
  String get acc_dc_note_required;

  /// No description provided for @acc_dc_note_optional.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get acc_dc_note_optional;

  /// No description provided for @acc_dc_next_float.
  ///
  /// In en, this message translates to:
  /// **'Opening float for the next day (₹)'**
  String get acc_dc_next_float;

  /// No description provided for @acc_dc_pin.
  ///
  /// In en, this message translates to:
  /// **'Manager PIN'**
  String get acc_dc_pin;

  /// No description provided for @acc_dc_pin_hint.
  ///
  /// In en, this message translates to:
  /// **'Required to lock'**
  String get acc_dc_pin_hint;

  /// No description provided for @acc_dc_need_reason.
  ///
  /// In en, this message translates to:
  /// **'Choose a reason for the difference to lock the day.'**
  String get acc_dc_need_reason;

  /// No description provided for @acc_dc_need_note.
  ///
  /// In en, this message translates to:
  /// **'Add a note to explain the difference.'**
  String get acc_dc_need_note;

  /// No description provided for @acc_dc_need_pin.
  ///
  /// In en, this message translates to:
  /// **'Enter the manager PIN to lock the day.'**
  String get acc_dc_need_pin;

  /// No description provided for @acc_dc_view_only.
  ///
  /// In en, this message translates to:
  /// **'You can view the Z-report but not lock the day.'**
  String get acc_dc_view_only;

  /// No description provided for @acc_dc_save_count.
  ///
  /// In en, this message translates to:
  /// **'Save count'**
  String get acc_dc_save_count;

  /// No description provided for @acc_dc_lock.
  ///
  /// In en, this message translates to:
  /// **'Lock day & print Z'**
  String get acc_dc_lock;

  /// No description provided for @acc_dc_count_saved.
  ///
  /// In en, this message translates to:
  /// **'Count saved on this device.'**
  String get acc_dc_count_saved;

  /// No description provided for @acc_dc_locked_title.
  ///
  /// In en, this message translates to:
  /// **'Day locked'**
  String get acc_dc_locked_title;

  /// No description provided for @acc_dc_locked_body.
  ///
  /// In en, this message translates to:
  /// **'This day is locked and can’t be edited. An admin can unlock it with a reason.'**
  String get acc_dc_locked_body;

  /// No description provided for @acc_lock_confirm_title.
  ///
  /// In en, this message translates to:
  /// **'Lock {date}?'**
  String acc_lock_confirm_title(String date);

  /// No description provided for @acc_lock_confirm_body.
  ///
  /// In en, this message translates to:
  /// **'Sales, payments, expenses and cash movements for this day can’t be changed after locking. The Z-report prints.'**
  String get acc_lock_confirm_body;

  /// No description provided for @acc_lock_confirm_action.
  ///
  /// In en, this message translates to:
  /// **'Lock day'**
  String get acc_lock_confirm_action;

  /// No description provided for @acc_lock_done.
  ///
  /// In en, this message translates to:
  /// **'Day locked. The Z-report is printing.'**
  String get acc_lock_done;

  /// No description provided for @acc_exp_list_title.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get acc_exp_list_title;

  /// No description provided for @acc_exp_week_title.
  ///
  /// In en, this message translates to:
  /// **'Expenses this week'**
  String get acc_exp_week_title;

  /// No description provided for @acc_exp_search.
  ///
  /// In en, this message translates to:
  /// **'Search expenses'**
  String get acc_exp_search;

  /// No description provided for @acc_exp_range.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get acc_exp_range;

  /// No description provided for @acc_exp_range_week.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get acc_exp_range_week;

  /// No description provided for @acc_exp_range_last_week.
  ///
  /// In en, this message translates to:
  /// **'Last week'**
  String get acc_exp_range_last_week;

  /// No description provided for @acc_exp_range_month.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get acc_exp_range_month;

  /// No description provided for @acc_exp_all_categories.
  ///
  /// In en, this message translates to:
  /// **'All categories'**
  String get acc_exp_all_categories;

  /// No description provided for @acc_exp_col_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get acc_exp_col_date;

  /// No description provided for @acc_exp_col_category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get acc_exp_col_category;

  /// No description provided for @acc_exp_col_paid_to.
  ///
  /// In en, this message translates to:
  /// **'Paid to'**
  String get acc_exp_col_paid_to;

  /// No description provided for @acc_exp_col_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get acc_exp_col_amount;

  /// No description provided for @acc_exp_col_paid_from.
  ///
  /// In en, this message translates to:
  /// **'Paid from'**
  String get acc_exp_col_paid_from;

  /// No description provided for @acc_exp_col_receipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get acc_exp_col_receipt;

  /// No description provided for @acc_exp_col_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get acc_exp_col_actions;

  /// No description provided for @acc_exp_attached.
  ///
  /// In en, this message translates to:
  /// **'Attached'**
  String get acc_exp_attached;

  /// No description provided for @acc_exp_missing.
  ///
  /// In en, this message translates to:
  /// **'Missing'**
  String get acc_exp_missing;

  /// No description provided for @acc_exp_total.
  ///
  /// In en, this message translates to:
  /// **'Total {amount}'**
  String acc_exp_total(String amount);

  /// No description provided for @acc_exp_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No expenses in this period'**
  String get acc_exp_empty_title;

  /// No description provided for @acc_exp_empty_body.
  ///
  /// In en, this message translates to:
  /// **'Use Record expense to add one.'**
  String get acc_exp_empty_body;

  /// No description provided for @acc_exp_delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get acc_exp_delete;

  /// No description provided for @acc_exp_delete_title.
  ///
  /// In en, this message translates to:
  /// **'Delete this expense?'**
  String get acc_exp_delete_title;

  /// No description provided for @acc_exp_delete_body.
  ///
  /// In en, this message translates to:
  /// **'{name} for {amount} will be removed and its journal reversed.'**
  String acc_exp_delete_body(String name, String amount);

  /// No description provided for @acc_exp_deleted.
  ///
  /// In en, this message translates to:
  /// **'Expense deleted.'**
  String get acc_exp_deleted;

  /// No description provided for @acc_exp_saved.
  ///
  /// In en, this message translates to:
  /// **'Expense saved.'**
  String get acc_exp_saved;

  /// No description provided for @acc_exp_title.
  ///
  /// In en, this message translates to:
  /// **'Record expense'**
  String get acc_exp_title;

  /// No description provided for @acc_exp_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit expense'**
  String get acc_exp_edit_title;

  /// No description provided for @acc_exp_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Each expense posts to the ledger.'**
  String get acc_exp_subtitle;

  /// No description provided for @acc_exp_record.
  ///
  /// In en, this message translates to:
  /// **'Record expense'**
  String get acc_exp_record;

  /// No description provided for @acc_exp_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get acc_exp_date;

  /// No description provided for @acc_exp_category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get acc_exp_category;

  /// No description provided for @acc_exp_paid_to.
  ///
  /// In en, this message translates to:
  /// **'Paid to'**
  String get acc_exp_paid_to;

  /// No description provided for @acc_exp_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount incl. GST (₹)'**
  String get acc_exp_amount;

  /// No description provided for @acc_exp_gst.
  ///
  /// In en, this message translates to:
  /// **'GST included (₹, optional)'**
  String get acc_exp_gst;

  /// No description provided for @acc_exp_net.
  ///
  /// In en, this message translates to:
  /// **'Net of GST {amount}'**
  String acc_exp_net(String amount);

  /// No description provided for @acc_exp_paid_from.
  ///
  /// In en, this message translates to:
  /// **'Paid from'**
  String get acc_exp_paid_from;

  /// No description provided for @acc_exp_reference.
  ///
  /// In en, this message translates to:
  /// **'Reference (optional)'**
  String get acc_exp_reference;

  /// No description provided for @acc_exp_notes.
  ///
  /// In en, this message translates to:
  /// **'Notes (optional)'**
  String get acc_exp_notes;

  /// No description provided for @acc_exp_receipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get acc_exp_receipt;

  /// No description provided for @acc_exp_attach.
  ///
  /// In en, this message translates to:
  /// **'Attach receipt photo or PDF'**
  String get acc_exp_attach;

  /// No description provided for @acc_exp_replace.
  ///
  /// In en, this message translates to:
  /// **'Replace receipt'**
  String get acc_exp_replace;

  /// No description provided for @acc_exp_remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get acc_exp_remove;

  /// No description provided for @acc_exp_receipt_none.
  ///
  /// In en, this message translates to:
  /// **'No receipt yet. The expense shows as Missing in the list.'**
  String get acc_exp_receipt_none;

  /// No description provided for @acc_exp_receipt_attached.
  ///
  /// In en, this message translates to:
  /// **'Receipt attached.'**
  String get acc_exp_receipt_attached;

  /// No description provided for @acc_exp_receipt_named.
  ///
  /// In en, this message translates to:
  /// **'Attached: {name}'**
  String acc_exp_receipt_named(String name);

  /// No description provided for @acc_exp_err_required.
  ///
  /// In en, this message translates to:
  /// **'This is required.'**
  String get acc_exp_err_required;

  /// No description provided for @acc_exp_err_amount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount above zero, such as 1800.'**
  String get acc_exp_err_amount;

  /// No description provided for @acc_exp_err_gst.
  ///
  /// In en, this message translates to:
  /// **'GST can’t be more than the amount.'**
  String get acc_exp_err_gst;

  /// No description provided for @acc_ap_ageing_title.
  ///
  /// In en, this message translates to:
  /// **'Payables ageing'**
  String get acc_ap_ageing_title;

  /// No description provided for @acc_ap_outstanding.
  ///
  /// In en, this message translates to:
  /// **'Outstanding {amount}'**
  String acc_ap_outstanding(String amount);

  /// No description provided for @acc_ap_bills_title.
  ///
  /// In en, this message translates to:
  /// **'Vendor bills'**
  String get acc_ap_bills_title;

  /// No description provided for @acc_ap_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get acc_ap_status;

  /// No description provided for @acc_ap_status_all.
  ///
  /// In en, this message translates to:
  /// **'All bills'**
  String get acc_ap_status_all;

  /// No description provided for @acc_ap_pay_bills.
  ///
  /// In en, this message translates to:
  /// **'Pay bills'**
  String get acc_ap_pay_bills;

  /// No description provided for @acc_ap_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No bills yet'**
  String get acc_ap_empty_title;

  /// No description provided for @acc_ap_empty_body.
  ///
  /// In en, this message translates to:
  /// **'A posted goods receipt creates a bill here.'**
  String get acc_ap_empty_body;

  /// No description provided for @acc_bill_col_number.
  ///
  /// In en, this message translates to:
  /// **'Bill'**
  String get acc_bill_col_number;

  /// No description provided for @acc_bill_col_vendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get acc_bill_col_vendor;

  /// No description provided for @acc_bill_col_date.
  ///
  /// In en, this message translates to:
  /// **'Bill date'**
  String get acc_bill_col_date;

  /// No description provided for @acc_bill_col_due.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get acc_bill_col_due;

  /// No description provided for @acc_bill_col_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get acc_bill_col_total;

  /// No description provided for @acc_bill_col_outstanding.
  ///
  /// In en, this message translates to:
  /// **'Outstanding'**
  String get acc_bill_col_outstanding;

  /// No description provided for @acc_bill_col_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get acc_bill_col_status;

  /// No description provided for @acc_bill_col_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get acc_bill_col_actions;

  /// No description provided for @acc_bill_view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get acc_bill_view;

  /// No description provided for @acc_bill_due_today.
  ///
  /// In en, this message translates to:
  /// **'Due today'**
  String get acc_bill_due_today;

  /// No description provided for @acc_bill_due_in.
  ///
  /// In en, this message translates to:
  /// **'Due in {days, plural, =1{1 day} other{{days} days}}'**
  String acc_bill_due_in(int days);

  /// No description provided for @acc_bill_overdue.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day overdue} other{{days} days overdue}}'**
  String acc_bill_overdue(int days);

  /// No description provided for @acc_bill_card_due.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String acc_bill_card_due(String date);

  /// No description provided for @acc_bill_title.
  ///
  /// In en, this message translates to:
  /// **'Vendor bill'**
  String get acc_bill_title;

  /// No description provided for @acc_bill_dialog_title.
  ///
  /// In en, this message translates to:
  /// **'Bill {number}'**
  String acc_bill_dialog_title(String number);

  /// No description provided for @acc_bill_grn.
  ///
  /// In en, this message translates to:
  /// **'From {grn}'**
  String acc_bill_grn(String grn);

  /// No description provided for @acc_bill_invoice_no.
  ///
  /// In en, this message translates to:
  /// **'Vendor invoice no.'**
  String get acc_bill_invoice_no;

  /// No description provided for @acc_bill_date.
  ///
  /// In en, this message translates to:
  /// **'Bill date'**
  String get acc_bill_date;

  /// No description provided for @acc_bill_due_date.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get acc_bill_due_date;

  /// No description provided for @acc_bill_taxable.
  ///
  /// In en, this message translates to:
  /// **'Taxable value'**
  String get acc_bill_taxable;

  /// No description provided for @acc_bill_gst.
  ///
  /// In en, this message translates to:
  /// **'GST'**
  String get acc_bill_gst;

  /// No description provided for @acc_bill_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get acc_bill_total;

  /// No description provided for @acc_bill_debit_notes.
  ///
  /// In en, this message translates to:
  /// **'Debit notes'**
  String get acc_bill_debit_notes;

  /// No description provided for @acc_bill_outstanding.
  ///
  /// In en, this message translates to:
  /// **'Outstanding'**
  String get acc_bill_outstanding;

  /// No description provided for @acc_bill_debit_notes_title.
  ///
  /// In en, this message translates to:
  /// **'Debit notes'**
  String get acc_bill_debit_notes_title;

  /// No description provided for @acc_bill_payments_title.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get acc_bill_payments_title;

  /// No description provided for @acc_bill_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit amounts'**
  String get acc_bill_edit;

  /// No description provided for @acc_bill_edit_hint.
  ///
  /// In en, this message translates to:
  /// **'Enter the GST and amounts from the paper invoice. The ledger entry is reversed and posted again.'**
  String get acc_bill_edit_hint;

  /// No description provided for @acc_bill_pay.
  ///
  /// In en, this message translates to:
  /// **'Pay this bill'**
  String get acc_bill_pay;

  /// No description provided for @acc_bill_saved.
  ///
  /// In en, this message translates to:
  /// **'Bill updated.'**
  String get acc_bill_saved;

  /// No description provided for @acc_bill_err_amount.
  ///
  /// In en, this message translates to:
  /// **'Enter a taxable value above zero.'**
  String get acc_bill_err_amount;

  /// No description provided for @acc_bill_err_gst.
  ///
  /// In en, this message translates to:
  /// **'Enter GST as zero or more.'**
  String get acc_bill_err_gst;

  /// No description provided for @acc_bill_err_due.
  ///
  /// In en, this message translates to:
  /// **'The due date can’t be before the bill date.'**
  String get acc_bill_err_due;

  /// No description provided for @acc_pay_title.
  ///
  /// In en, this message translates to:
  /// **'Pay bills'**
  String get acc_pay_title;

  /// No description provided for @acc_pay_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Spread one payment over a vendor’s open bills.'**
  String get acc_pay_subtitle;

  /// No description provided for @acc_pay_vendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor'**
  String get acc_pay_vendor;

  /// No description provided for @acc_pay_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount to pay (₹)'**
  String get acc_pay_amount;

  /// No description provided for @acc_pay_amount_hint.
  ///
  /// In en, this message translates to:
  /// **'Fills the oldest due bills first. You can change each bill below.'**
  String get acc_pay_amount_hint;

  /// No description provided for @acc_pay_allocations.
  ///
  /// In en, this message translates to:
  /// **'Allocation per bill'**
  String get acc_pay_allocations;

  /// No description provided for @acc_pay_row_due.
  ///
  /// In en, this message translates to:
  /// **'Due {date} · owes {amount}'**
  String acc_pay_row_due(String date, String amount);

  /// No description provided for @acc_pay_row_overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue since {date} · owes {amount}'**
  String acc_pay_row_overdue(String date, String amount);

  /// No description provided for @acc_pay_alloc_semantic.
  ///
  /// In en, this message translates to:
  /// **'Amount to pay against {number}'**
  String acc_pay_alloc_semantic(String number);

  /// No description provided for @acc_pay_from.
  ///
  /// In en, this message translates to:
  /// **'Paid from'**
  String get acc_pay_from;

  /// No description provided for @acc_pay_mode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get acc_pay_mode;

  /// No description provided for @acc_pay_reference.
  ///
  /// In en, this message translates to:
  /// **'Reference (NEFT ref, cheque no.)'**
  String get acc_pay_reference;

  /// No description provided for @acc_pay_date.
  ///
  /// In en, this message translates to:
  /// **'Payment date'**
  String get acc_pay_date;

  /// No description provided for @acc_pay_submit.
  ///
  /// In en, this message translates to:
  /// **'Pay {amount}'**
  String acc_pay_submit(String amount);

  /// No description provided for @acc_pay_err_amount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount to pay.'**
  String get acc_pay_err_amount;

  /// No description provided for @acc_pay_err_over.
  ///
  /// In en, this message translates to:
  /// **'That is more than the {amount} owed to this vendor.'**
  String acc_pay_err_over(String amount);

  /// No description provided for @acc_pay_none_title.
  ///
  /// In en, this message translates to:
  /// **'Nothing to pay'**
  String get acc_pay_none_title;

  /// No description provided for @acc_pay_none_body.
  ///
  /// In en, this message translates to:
  /// **'There are no open bills.'**
  String get acc_pay_none_body;

  /// No description provided for @acc_pay_done.
  ///
  /// In en, this message translates to:
  /// **'Payment recorded.'**
  String get acc_pay_done;

  /// No description provided for @acc_ar_title.
  ///
  /// In en, this message translates to:
  /// **'House accounts'**
  String get acc_ar_title;

  /// No description provided for @acc_ar_add.
  ///
  /// In en, this message translates to:
  /// **'Add house account'**
  String get acc_ar_add;

  /// No description provided for @acc_ar_total.
  ///
  /// In en, this message translates to:
  /// **'Receivable {amount}'**
  String acc_ar_total(String amount);

  /// No description provided for @acc_ar_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No house accounts yet'**
  String get acc_ar_empty_title;

  /// No description provided for @acc_ar_empty_body.
  ///
  /// In en, this message translates to:
  /// **'Give a customer a house account so they can charge a bill to it.'**
  String get acc_ar_empty_body;

  /// No description provided for @acc_ar_col_customer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get acc_ar_col_customer;

  /// No description provided for @acc_ar_col_limit.
  ///
  /// In en, this message translates to:
  /// **'Limit'**
  String get acc_ar_col_limit;

  /// No description provided for @acc_ar_col_balance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get acc_ar_col_balance;

  /// No description provided for @acc_ar_col_oldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest unpaid'**
  String get acc_ar_col_oldest;

  /// No description provided for @acc_ar_col_ageing.
  ///
  /// In en, this message translates to:
  /// **'Ageing'**
  String get acc_ar_col_ageing;

  /// No description provided for @acc_ar_col_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get acc_ar_col_status;

  /// No description provided for @acc_ar_col_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get acc_ar_col_actions;

  /// No description provided for @acc_ar_active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get acc_ar_active;

  /// No description provided for @acc_ar_disabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get acc_ar_disabled;

  /// No description provided for @acc_ar_over_limit.
  ///
  /// In en, this message translates to:
  /// **'Over limit'**
  String get acc_ar_over_limit;

  /// No description provided for @acc_ar_no_limit.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get acc_ar_no_limit;

  /// No description provided for @acc_ar_available.
  ///
  /// In en, this message translates to:
  /// **'{amount} available'**
  String acc_ar_available(String amount);

  /// No description provided for @acc_ar_over_by.
  ///
  /// In en, this message translates to:
  /// **'{amount} over'**
  String acc_ar_over_by(String amount);

  /// No description provided for @acc_ar_card_limit.
  ///
  /// In en, this message translates to:
  /// **'Limit {limit} · {headroom}'**
  String acc_ar_card_limit(String limit, String headroom);

  /// No description provided for @acc_ar_statement.
  ///
  /// In en, this message translates to:
  /// **'Statement'**
  String get acc_ar_statement;

  /// No description provided for @acc_ar_settle.
  ///
  /// In en, this message translates to:
  /// **'Settle'**
  String get acc_ar_settle;

  /// No description provided for @acc_ar_limit.
  ///
  /// In en, this message translates to:
  /// **'Limit'**
  String get acc_ar_limit;

  /// No description provided for @acc_stmt_title.
  ///
  /// In en, this message translates to:
  /// **'Statement · {name}'**
  String acc_stmt_title(String name);

  /// No description provided for @acc_stmt_col_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get acc_stmt_col_date;

  /// No description provided for @acc_stmt_col_entry.
  ///
  /// In en, this message translates to:
  /// **'Entry'**
  String get acc_stmt_col_entry;

  /// No description provided for @acc_stmt_col_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get acc_stmt_col_amount;

  /// No description provided for @acc_stmt_col_balance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get acc_stmt_col_balance;

  /// No description provided for @acc_stmt_closing.
  ///
  /// In en, this message translates to:
  /// **'Balance due'**
  String get acc_stmt_closing;

  /// No description provided for @acc_stmt_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No entries'**
  String get acc_stmt_empty_title;

  /// No description provided for @acc_stmt_empty_body.
  ///
  /// In en, this message translates to:
  /// **'Charges and settlements appear here.'**
  String get acc_stmt_empty_body;

  /// No description provided for @acc_settle_title.
  ///
  /// In en, this message translates to:
  /// **'Record settlement'**
  String get acc_settle_title;

  /// No description provided for @acc_settle_subtitle.
  ///
  /// In en, this message translates to:
  /// **'{name} · balance {amount}'**
  String acc_settle_subtitle(String name, String amount);

  /// No description provided for @acc_settle_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount received (₹)'**
  String get acc_settle_amount;

  /// No description provided for @acc_settle_mode.
  ///
  /// In en, this message translates to:
  /// **'Received by'**
  String get acc_settle_mode;

  /// No description provided for @acc_settle_reference.
  ///
  /// In en, this message translates to:
  /// **'Reference (optional)'**
  String get acc_settle_reference;

  /// No description provided for @acc_settle_date.
  ///
  /// In en, this message translates to:
  /// **'Date received'**
  String get acc_settle_date;

  /// No description provided for @acc_settle_record.
  ///
  /// In en, this message translates to:
  /// **'Record settlement'**
  String get acc_settle_record;

  /// No description provided for @acc_settle_done.
  ///
  /// In en, this message translates to:
  /// **'Settlement recorded.'**
  String get acc_settle_done;

  /// No description provided for @acc_settle_err_amount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount above zero.'**
  String get acc_settle_err_amount;

  /// No description provided for @acc_settle_err_exceeds.
  ///
  /// In en, this message translates to:
  /// **'That is more than the balance of {amount}.'**
  String acc_settle_err_exceeds(String amount);

  /// No description provided for @acc_limit_title.
  ///
  /// In en, this message translates to:
  /// **'House account'**
  String get acc_limit_title;

  /// No description provided for @acc_limit_enabled.
  ///
  /// In en, this message translates to:
  /// **'House account enabled'**
  String get acc_limit_enabled;

  /// No description provided for @acc_limit_enabled_hint.
  ///
  /// In en, this message translates to:
  /// **'The customer can charge a bill to their account.'**
  String get acc_limit_enabled_hint;

  /// No description provided for @acc_limit_amount.
  ///
  /// In en, this message translates to:
  /// **'Credit limit (₹)'**
  String get acc_limit_amount;

  /// No description provided for @acc_limit_amount_hint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for no limit.'**
  String get acc_limit_amount_hint;

  /// No description provided for @acc_limit_err.
  ///
  /// In en, this message translates to:
  /// **'Enter a limit above zero, or leave it empty.'**
  String get acc_limit_err;

  /// No description provided for @acc_limit_saved.
  ///
  /// In en, this message translates to:
  /// **'House account saved.'**
  String get acc_limit_saved;

  /// No description provided for @acc_pick_title.
  ///
  /// In en, this message translates to:
  /// **'Add house account'**
  String get acc_pick_title;

  /// No description provided for @acc_pick_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Find the customer by name or phone digits.'**
  String get acc_pick_subtitle;

  /// No description provided for @acc_pick_search.
  ///
  /// In en, this message translates to:
  /// **'Search customers'**
  String get acc_pick_search;

  /// No description provided for @acc_pick_go.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get acc_pick_go;

  /// No description provided for @acc_pick_none.
  ///
  /// In en, this message translates to:
  /// **'No customer found.'**
  String get acc_pick_none;

  /// No description provided for @acc_x_title.
  ///
  /// In en, this message translates to:
  /// **'X-report (shift)'**
  String get acc_x_title;

  /// No description provided for @acc_x_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Live totals so far. Nothing is saved.'**
  String get acc_x_subtitle;

  /// No description provided for @acc_x_date.
  ///
  /// In en, this message translates to:
  /// **'Business date {date}'**
  String acc_x_date(String date);

  /// No description provided for @acc_x_orders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get acc_x_orders;

  /// No description provided for @acc_x_orders_value.
  ///
  /// In en, this message translates to:
  /// **'{paid} paid · {open} open'**
  String acc_x_orders_value(int paid, int open);

  /// No description provided for @acc_x_gross.
  ///
  /// In en, this message translates to:
  /// **'Gross sales'**
  String get acc_x_gross;

  /// No description provided for @acc_x_discounts.
  ///
  /// In en, this message translates to:
  /// **'Discounts'**
  String get acc_x_discounts;

  /// No description provided for @acc_x_net.
  ///
  /// In en, this message translates to:
  /// **'Net sales'**
  String get acc_x_net;

  /// No description provided for @acc_x_tips.
  ///
  /// In en, this message translates to:
  /// **'Tips'**
  String get acc_x_tips;

  /// No description provided for @acc_x_by_payment.
  ///
  /// In en, this message translates to:
  /// **'By payment method'**
  String get acc_x_by_payment;

  /// No description provided for @acc_x_payment_row.
  ///
  /// In en, this message translates to:
  /// **'{method} ({count})'**
  String acc_x_payment_row(String method, int count);

  /// No description provided for @acc_x_cash_expected.
  ///
  /// In en, this message translates to:
  /// **'Expected cash in drawer'**
  String get acc_x_cash_expected;

  /// No description provided for @acc_x_voids.
  ///
  /// In en, this message translates to:
  /// **'Voids ({count})'**
  String acc_x_voids(int count);

  /// No description provided for @acc_x_refunds.
  ///
  /// In en, this message translates to:
  /// **'Refunds ({count})'**
  String acc_x_refunds(int count);

  /// No description provided for @acc_pos_cash_in_out.
  ///
  /// In en, this message translates to:
  /// **'Cash in / out'**
  String get acc_pos_cash_in_out;

  /// No description provided for @acc_cash_title.
  ///
  /// In en, this message translates to:
  /// **'Cash in / out'**
  String get acc_cash_title;

  /// No description provided for @acc_cash_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Money into or out of the drawer outside sales.'**
  String get acc_cash_subtitle;

  /// No description provided for @acc_cash_in.
  ///
  /// In en, this message translates to:
  /// **'Paid in'**
  String get acc_cash_in;

  /// No description provided for @acc_cash_out.
  ///
  /// In en, this message translates to:
  /// **'Paid out'**
  String get acc_cash_out;

  /// No description provided for @acc_cash_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount (₹)'**
  String get acc_cash_amount;

  /// No description provided for @acc_cash_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get acc_cash_reason;

  /// No description provided for @acc_cash_reason_hint_in.
  ///
  /// In en, this message translates to:
  /// **'Reservation deposit · guest name'**
  String get acc_cash_reason_hint_in;

  /// No description provided for @acc_cash_reason_hint_out.
  ///
  /// In en, this message translates to:
  /// **'Courier, petty payout'**
  String get acc_cash_reason_hint_out;

  /// No description provided for @acc_cash_deposit_chip.
  ///
  /// In en, this message translates to:
  /// **'Reservation deposit'**
  String get acc_cash_deposit_chip;

  /// No description provided for @acc_cash_deposit_hint.
  ///
  /// In en, this message translates to:
  /// **'Books the cash as a customer deposit until it is used on the bill.'**
  String get acc_cash_deposit_hint;

  /// No description provided for @acc_cash_record.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get acc_cash_record;

  /// No description provided for @acc_cash_recorded.
  ///
  /// In en, this message translates to:
  /// **'Cash movement recorded.'**
  String get acc_cash_recorded;

  /// No description provided for @acc_cash_err_amount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount above zero.'**
  String get acc_cash_err_amount;

  /// No description provided for @acc_cash_err_reason.
  ///
  /// In en, this message translates to:
  /// **'Give a reason of at least 3 characters.'**
  String get acc_cash_err_reason;

  /// No description provided for @acc_pay_house_title.
  ///
  /// In en, this message translates to:
  /// **'House account'**
  String get acc_pay_house_title;

  /// No description provided for @acc_pay_house_chip.
  ///
  /// In en, this message translates to:
  /// **'House account · {balance} of {limit}'**
  String acc_pay_house_chip(String balance, String limit);

  /// No description provided for @acc_pay_house_chip_nolimit.
  ///
  /// In en, this message translates to:
  /// **'House account · balance {balance}'**
  String acc_pay_house_chip_nolimit(String balance);

  /// No description provided for @acc_pay_house_over.
  ///
  /// In en, this message translates to:
  /// **'Over the credit limit. The account must be settled first.'**
  String get acc_pay_house_over;

  /// No description provided for @acc_pay_house_amount.
  ///
  /// In en, this message translates to:
  /// **'Charge to house account (₹)'**
  String get acc_pay_house_amount;

  /// No description provided for @acc_pay_house_hint.
  ///
  /// In en, this message translates to:
  /// **'Up to {amount} can be charged.'**
  String acc_pay_house_hint(String amount);

  /// No description provided for @acc_pay_house_hint_nolimit.
  ///
  /// In en, this message translates to:
  /// **'No credit limit is set.'**
  String get acc_pay_house_hint_nolimit;

  /// No description provided for @acc_pay_house_applied.
  ///
  /// In en, this message translates to:
  /// **'Charged to house account: {amount}'**
  String acc_pay_house_applied(String amount);

  /// No description provided for @acc_warn_unbalanced.
  ///
  /// In en, this message translates to:
  /// **'Day locked, but the ledger entry was posted to suspense because it did not balance. Ask an accountant to review it.'**
  String get acc_warn_unbalanced;

  /// No description provided for @acc_l_apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get acc_l_apply;

  /// No description provided for @acc_l_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get acc_l_cancel;

  /// No description provided for @acc_l_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get acc_l_save;

  /// No description provided for @acc_l_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get acc_l_close;

  /// No description provided for @acc_l_prev.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get acc_l_prev;

  /// No description provided for @acc_l_next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get acc_l_next;

  /// No description provided for @acc_l_from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get acc_l_from;

  /// No description provided for @acc_l_to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get acc_l_to;

  /// No description provided for @acc_l_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get acc_l_total;

  /// No description provided for @acc_l_date_hint.
  ///
  /// In en, this message translates to:
  /// **'YYYY-MM-DD'**
  String get acc_l_date_hint;

  /// No description provided for @acc_l_date_invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a date as YYYY-MM-DD'**
  String get acc_l_date_invalid;

  /// No description provided for @acc_l_range_order.
  ///
  /// In en, this message translates to:
  /// **'The start date is after the end date'**
  String get acc_l_range_order;

  /// No description provided for @acc_l_pick_date.
  ///
  /// In en, this message translates to:
  /// **'Pick a date'**
  String get acc_l_pick_date;

  /// No description provided for @acc_l_page_of.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {pages}'**
  String acc_l_page_of(int page, int pages);

  /// No description provided for @acc_l_col_account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get acc_l_col_account;

  /// No description provided for @acc_l_col_balance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get acc_l_col_balance;

  /// No description provided for @acc_l_col_credit.
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get acc_l_col_credit;

  /// No description provided for @acc_l_col_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get acc_l_col_date;

  /// No description provided for @acc_l_col_debit.
  ///
  /// In en, this message translates to:
  /// **'Debit'**
  String get acc_l_col_debit;

  /// No description provided for @acc_l_col_journal.
  ///
  /// In en, this message translates to:
  /// **'Journal'**
  String get acc_l_col_journal;

  /// No description provided for @acc_l_col_narration.
  ///
  /// In en, this message translates to:
  /// **'Narration'**
  String get acc_l_col_narration;

  /// No description provided for @acc_l_col_party.
  ///
  /// In en, this message translates to:
  /// **'Party'**
  String get acc_l_col_party;

  /// No description provided for @acc_l_card_balance.
  ///
  /// In en, this message translates to:
  /// **'Balance {amount}'**
  String acc_l_card_balance(String amount);

  /// No description provided for @acc_l_card_credit.
  ///
  /// In en, this message translates to:
  /// **'Credit {amount}'**
  String acc_l_card_credit(String amount);

  /// No description provided for @acc_l_card_debit.
  ///
  /// In en, this message translates to:
  /// **'Debit {amount}'**
  String acc_l_card_debit(String amount);

  /// No description provided for @acc_l_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get acc_l_err_generic;

  /// No description provided for @acc_l_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server. Check your connection.'**
  String get acc_l_err_network;

  /// No description provided for @acc_l_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You don’t have permission to do that'**
  String get acc_l_err_forbidden;

  /// No description provided for @acc_l_err_unbalanced.
  ///
  /// In en, this message translates to:
  /// **'Debits and credits must be equal'**
  String get acc_l_err_unbalanced;

  /// No description provided for @acc_l_err_day_locked.
  ///
  /// In en, this message translates to:
  /// **'That day is locked, so it can’t be changed'**
  String get acc_l_err_day_locked;

  /// No description provided for @acc_l_err_code_exists.
  ///
  /// In en, this message translates to:
  /// **'That account code is already used'**
  String get acc_l_err_code_exists;

  /// No description provided for @acc_l_err_system_account.
  ///
  /// In en, this message translates to:
  /// **'System accounts keep their type and can’t be deleted'**
  String get acc_l_err_system_account;

  /// No description provided for @acc_l_err_has_postings.
  ///
  /// In en, this message translates to:
  /// **'An account with postings can’t change type'**
  String get acc_l_err_has_postings;

  /// No description provided for @acc_l_err_has_balance.
  ///
  /// In en, this message translates to:
  /// **'An account with a balance can’t be switched off'**
  String get acc_l_err_has_balance;

  /// No description provided for @acc_l_err_match_mismatch.
  ///
  /// In en, this message translates to:
  /// **'The selected lines don’t add up to the bank amount'**
  String get acc_l_err_match_mismatch;

  /// No description provided for @acc_l_err_csv_unrecognised.
  ///
  /// In en, this message translates to:
  /// **'That file isn’t a bank statement CSV we recognise'**
  String get acc_l_err_csv_unrecognised;

  /// No description provided for @acc_l_err_already_reversed.
  ///
  /// In en, this message translates to:
  /// **'This journal can’t be reversed again'**
  String get acc_l_err_already_reversed;

  /// No description provided for @acc_l_type_asset.
  ///
  /// In en, this message translates to:
  /// **'Assets'**
  String get acc_l_type_asset;

  /// No description provided for @acc_l_type_liability.
  ///
  /// In en, this message translates to:
  /// **'Liabilities'**
  String get acc_l_type_liability;

  /// No description provided for @acc_l_type_equity.
  ///
  /// In en, this message translates to:
  /// **'Equity'**
  String get acc_l_type_equity;

  /// No description provided for @acc_l_type_income.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get acc_l_type_income;

  /// No description provided for @acc_l_type_expense.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get acc_l_type_expense;

  /// No description provided for @acc_l_src_manual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get acc_l_src_manual;

  /// No description provided for @acc_l_src_day_close.
  ///
  /// In en, this message translates to:
  /// **'Day close'**
  String get acc_l_src_day_close;

  /// No description provided for @acc_l_src_cogs.
  ///
  /// In en, this message translates to:
  /// **'Cost of goods'**
  String get acc_l_src_cogs;

  /// No description provided for @acc_l_src_wastage.
  ///
  /// In en, this message translates to:
  /// **'Wastage'**
  String get acc_l_src_wastage;

  /// No description provided for @acc_l_src_bill.
  ///
  /// In en, this message translates to:
  /// **'Vendor bill'**
  String get acc_l_src_bill;

  /// No description provided for @acc_l_src_debit_note.
  ///
  /// In en, this message translates to:
  /// **'Debit note'**
  String get acc_l_src_debit_note;

  /// No description provided for @acc_l_src_vendor_payment.
  ///
  /// In en, this message translates to:
  /// **'Vendor payment'**
  String get acc_l_src_vendor_payment;

  /// No description provided for @acc_l_src_expense.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get acc_l_src_expense;

  /// No description provided for @acc_l_src_cash_movement.
  ///
  /// In en, this message translates to:
  /// **'Cash in/out'**
  String get acc_l_src_cash_movement;

  /// No description provided for @acc_l_src_house_settlement.
  ///
  /// In en, this message translates to:
  /// **'House account settlement'**
  String get acc_l_src_house_settlement;

  /// No description provided for @acc_l_src_bank_match.
  ///
  /// In en, this message translates to:
  /// **'Bank settlement'**
  String get acc_l_src_bank_match;

  /// No description provided for @acc_l_src_opening.
  ///
  /// In en, this message translates to:
  /// **'Opening balances'**
  String get acc_l_src_opening;

  /// No description provided for @acc_l_ledger_account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get acc_l_ledger_account;

  /// No description provided for @acc_l_ledger_party.
  ///
  /// In en, this message translates to:
  /// **'Party (vendor or customer ID)'**
  String get acc_l_ledger_party;

  /// No description provided for @acc_l_ledger_new_journal.
  ///
  /// In en, this message translates to:
  /// **'New journal'**
  String get acc_l_ledger_new_journal;

  /// No description provided for @acc_l_ledger_opening.
  ///
  /// In en, this message translates to:
  /// **'Opening balance'**
  String get acc_l_ledger_opening;

  /// No description provided for @acc_l_ledger_closing.
  ///
  /// In en, this message translates to:
  /// **'Closing balance'**
  String get acc_l_ledger_closing;

  /// No description provided for @acc_l_ledger_empty.
  ///
  /// In en, this message translates to:
  /// **'No postings in this period'**
  String get acc_l_ledger_empty;

  /// No description provided for @acc_l_ledger_no_accounts.
  ///
  /// In en, this message translates to:
  /// **'No accounts yet'**
  String get acc_l_ledger_no_accounts;

  /// No description provided for @acc_l_jr_reverse.
  ///
  /// In en, this message translates to:
  /// **'Reverse'**
  String get acc_l_jr_reverse;

  /// No description provided for @acc_l_jr_reverse_title.
  ///
  /// In en, this message translates to:
  /// **'Reverse {number}'**
  String acc_l_jr_reverse_title(String number);

  /// No description provided for @acc_l_jr_reverse_hint.
  ///
  /// In en, this message translates to:
  /// **'This posts a new journal with debits and credits swapped. The original stays on the books.'**
  String get acc_l_jr_reverse_hint;

  /// No description provided for @acc_l_jr_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get acc_l_jr_reason;

  /// No description provided for @acc_l_jr_reason_short.
  ///
  /// In en, this message translates to:
  /// **'Enter a reason (at least 3 characters)'**
  String get acc_l_jr_reason_short;

  /// No description provided for @acc_l_jr_reversal_of.
  ///
  /// In en, this message translates to:
  /// **'Reversal of {number}'**
  String acc_l_jr_reversal_of(String number);

  /// No description provided for @acc_l_jr_reversed.
  ///
  /// In en, this message translates to:
  /// **'This journal has been reversed'**
  String get acc_l_jr_reversed;

  /// No description provided for @acc_l_jr_reversed_toast.
  ///
  /// In en, this message translates to:
  /// **'{number} reversed'**
  String acc_l_jr_reversed_toast(String number);

  /// No description provided for @acc_l_mj_title.
  ///
  /// In en, this message translates to:
  /// **'New manual journal'**
  String get acc_l_mj_title;

  /// No description provided for @acc_l_mj_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get acc_l_mj_date;

  /// No description provided for @acc_l_mj_narration.
  ///
  /// In en, this message translates to:
  /// **'Narration'**
  String get acc_l_mj_narration;

  /// No description provided for @acc_l_mj_post.
  ///
  /// In en, this message translates to:
  /// **'Post journal'**
  String get acc_l_mj_post;

  /// No description provided for @acc_l_mj_add_line.
  ///
  /// In en, this message translates to:
  /// **'Add line'**
  String get acc_l_mj_add_line;

  /// No description provided for @acc_l_mj_remove_line.
  ///
  /// In en, this message translates to:
  /// **'Remove line'**
  String get acc_l_mj_remove_line;

  /// No description provided for @acc_l_mj_line_account.
  ///
  /// In en, this message translates to:
  /// **'Line {n} account'**
  String acc_l_mj_line_account(int n);

  /// No description provided for @acc_l_mj_total_debit.
  ///
  /// In en, this message translates to:
  /// **'Total debit {amount}'**
  String acc_l_mj_total_debit(String amount);

  /// No description provided for @acc_l_mj_total_credit.
  ///
  /// In en, this message translates to:
  /// **'Total credit {amount}'**
  String acc_l_mj_total_credit(String amount);

  /// No description provided for @acc_l_mj_balanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get acc_l_mj_balanced;

  /// No description provided for @acc_l_mj_out_by.
  ///
  /// In en, this message translates to:
  /// **'Out by {amount}'**
  String acc_l_mj_out_by(String amount);

  /// No description provided for @acc_l_mj_posted.
  ///
  /// In en, this message translates to:
  /// **'Journal {number} posted'**
  String acc_l_mj_posted(String number);

  /// No description provided for @acc_l_coa_empty.
  ///
  /// In en, this message translates to:
  /// **'No accounts yet'**
  String get acc_l_coa_empty;

  /// No description provided for @acc_l_coa_system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get acc_l_coa_system;

  /// No description provided for @acc_l_coa_inactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get acc_l_coa_inactive;

  /// No description provided for @acc_l_coa_add_sub.
  ///
  /// In en, this message translates to:
  /// **'Add sub-account'**
  String get acc_l_coa_add_sub;

  /// No description provided for @acc_l_coa_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit account'**
  String get acc_l_coa_edit;

  /// No description provided for @acc_l_coa_expand.
  ///
  /// In en, this message translates to:
  /// **'Expand'**
  String get acc_l_coa_expand;

  /// No description provided for @acc_l_coa_collapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get acc_l_coa_collapse;

  /// No description provided for @acc_l_coa_add_title.
  ///
  /// In en, this message translates to:
  /// **'Add sub-account under {parent}'**
  String acc_l_coa_add_title(String parent);

  /// No description provided for @acc_l_coa_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit account {code}'**
  String acc_l_coa_edit_title(String code);

  /// No description provided for @acc_l_coa_code.
  ///
  /// In en, this message translates to:
  /// **'Account code'**
  String get acc_l_coa_code;

  /// No description provided for @acc_l_coa_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get acc_l_coa_name;

  /// No description provided for @acc_l_coa_tally_name.
  ///
  /// In en, this message translates to:
  /// **'Tally ledger name'**
  String get acc_l_coa_tally_name;

  /// No description provided for @acc_l_coa_tally_hint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to use the account name'**
  String get acc_l_coa_tally_hint;

  /// No description provided for @acc_l_coa_tally_line.
  ///
  /// In en, this message translates to:
  /// **'Tally: {name}'**
  String acc_l_coa_tally_line(String name);

  /// No description provided for @acc_l_coa_type.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get acc_l_coa_type;

  /// No description provided for @acc_l_coa_type_line.
  ///
  /// In en, this message translates to:
  /// **'Type: {type}'**
  String acc_l_coa_type_line(String type);

  /// No description provided for @acc_l_coa_system_note.
  ///
  /// In en, this message translates to:
  /// **'This is a system account. You can rename it, but its type is fixed and it can’t be deleted.'**
  String get acc_l_coa_system_note;

  /// No description provided for @acc_l_coa_active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get acc_l_coa_active;

  /// No description provided for @acc_l_coa_has_balance_note.
  ///
  /// In en, this message translates to:
  /// **'An account with a balance can’t be switched off.'**
  String get acc_l_coa_has_balance_note;

  /// No description provided for @acc_l_coa_code_required.
  ///
  /// In en, this message translates to:
  /// **'Enter a code without spaces'**
  String get acc_l_coa_code_required;

  /// No description provided for @acc_l_coa_name_required.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get acc_l_coa_name_required;

  /// No description provided for @acc_l_coa_added.
  ///
  /// In en, this message translates to:
  /// **'Added {name}'**
  String acc_l_coa_added(String name);

  /// No description provided for @acc_l_coa_saved.
  ///
  /// In en, this message translates to:
  /// **'Saved {name}'**
  String acc_l_coa_saved(String name);

  /// No description provided for @acc_l_pl_view_pl.
  ///
  /// In en, this message translates to:
  /// **'Profit & loss'**
  String get acc_l_pl_view_pl;

  /// No description provided for @acc_l_pl_view_trial.
  ///
  /// In en, this message translates to:
  /// **'Trial balance'**
  String get acc_l_pl_view_trial;

  /// No description provided for @acc_l_pl_this_month.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get acc_l_pl_this_month;

  /// No description provided for @acc_l_pl_last_month.
  ///
  /// In en, this message translates to:
  /// **'Last month'**
  String get acc_l_pl_last_month;

  /// No description provided for @acc_l_pl_fy_to_date.
  ///
  /// In en, this message translates to:
  /// **'Financial year to date'**
  String get acc_l_pl_fy_to_date;

  /// No description provided for @acc_l_pl_custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get acc_l_pl_custom;

  /// No description provided for @acc_l_pl_period.
  ///
  /// In en, this message translates to:
  /// **'{from} to {to}'**
  String acc_l_pl_period(String from, String to);

  /// No description provided for @acc_l_pl_compare.
  ///
  /// In en, this message translates to:
  /// **'Compared with {from} to {to}'**
  String acc_l_pl_compare(String from, String to);

  /// No description provided for @acc_l_pl_this_period.
  ///
  /// In en, this message translates to:
  /// **'This period'**
  String get acc_l_pl_this_period;

  /// No description provided for @acc_l_pl_previous.
  ///
  /// In en, this message translates to:
  /// **'Previous period'**
  String get acc_l_pl_previous;

  /// No description provided for @acc_l_pl_income.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get acc_l_pl_income;

  /// No description provided for @acc_l_pl_total_income.
  ///
  /// In en, this message translates to:
  /// **'Total income'**
  String get acc_l_pl_total_income;

  /// No description provided for @acc_l_pl_cogs.
  ///
  /// In en, this message translates to:
  /// **'Cost of goods sold'**
  String get acc_l_pl_cogs;

  /// No description provided for @acc_l_pl_total_cogs.
  ///
  /// In en, this message translates to:
  /// **'Total cost of goods sold'**
  String get acc_l_pl_total_cogs;

  /// No description provided for @acc_l_pl_gross_profit.
  ///
  /// In en, this message translates to:
  /// **'Gross profit'**
  String get acc_l_pl_gross_profit;

  /// No description provided for @acc_l_pl_margin.
  ///
  /// In en, this message translates to:
  /// **'Gross margin {pct}%'**
  String acc_l_pl_margin(String pct);

  /// No description provided for @acc_l_pl_margin_previous.
  ///
  /// In en, this message translates to:
  /// **'Previous {pct}%'**
  String acc_l_pl_margin_previous(String pct);

  /// No description provided for @acc_l_pl_expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses by category'**
  String get acc_l_pl_expenses;

  /// No description provided for @acc_l_pl_total_expenses.
  ///
  /// In en, this message translates to:
  /// **'Total expenses'**
  String get acc_l_pl_total_expenses;

  /// No description provided for @acc_l_pl_net_profit.
  ///
  /// In en, this message translates to:
  /// **'Net profit'**
  String get acc_l_pl_net_profit;

  /// No description provided for @acc_l_pl_as_of.
  ///
  /// In en, this message translates to:
  /// **'As of'**
  String get acc_l_pl_as_of;

  /// No description provided for @acc_l_tb_as_of.
  ///
  /// In en, this message translates to:
  /// **'Trial balance as of {date}'**
  String acc_l_tb_as_of(String date);

  /// No description provided for @acc_l_tb_balanced.
  ///
  /// In en, this message translates to:
  /// **'Debits equal credits'**
  String get acc_l_tb_balanced;

  /// No description provided for @acc_l_tb_out_by.
  ///
  /// In en, this message translates to:
  /// **'Out of balance by {amount}'**
  String acc_l_tb_out_by(String amount);

  /// No description provided for @acc_l_bank_import.
  ///
  /// In en, this message translates to:
  /// **'Import bank CSV'**
  String get acc_l_bank_import;

  /// No description provided for @acc_l_bank_import_hint.
  ///
  /// In en, this message translates to:
  /// **'Import your bank statement as a CSV file. Lines are matched to the ledger automatically.'**
  String get acc_l_bank_import_hint;

  /// No description provided for @acc_l_bank_import_result.
  ///
  /// In en, this message translates to:
  /// **'Imported {imported} lines, skipped {duplicates} duplicates.'**
  String acc_l_bank_import_result(int imported, int duplicates);

  /// No description provided for @acc_l_bank_import_errors.
  ///
  /// In en, this message translates to:
  /// **'Rejected rows: {errors}.'**
  String acc_l_bank_import_errors(String errors);

  /// No description provided for @acc_l_bank_filter.
  ///
  /// In en, this message translates to:
  /// **'{label} ({count})'**
  String acc_l_bank_filter(String label, int count);

  /// No description provided for @acc_l_bank_unmatched.
  ///
  /// In en, this message translates to:
  /// **'Unmatched'**
  String get acc_l_bank_unmatched;

  /// No description provided for @acc_l_bank_matched.
  ///
  /// In en, this message translates to:
  /// **'Matched'**
  String get acc_l_bank_matched;

  /// No description provided for @acc_l_bank_ignored.
  ///
  /// In en, this message translates to:
  /// **'Ignored'**
  String get acc_l_bank_ignored;

  /// No description provided for @acc_l_bank_all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get acc_l_bank_all;

  /// No description provided for @acc_l_bank_none.
  ///
  /// In en, this message translates to:
  /// **'No bank lines yet. Import a statement to start.'**
  String get acc_l_bank_none;

  /// No description provided for @acc_l_bank_none_filter.
  ///
  /// In en, this message translates to:
  /// **'No lines here'**
  String get acc_l_bank_none_filter;

  /// No description provided for @acc_l_bank_ref.
  ///
  /// In en, this message translates to:
  /// **'Ref {ref}'**
  String acc_l_bank_ref(String ref);

  /// No description provided for @acc_l_bank_money_in.
  ///
  /// In en, this message translates to:
  /// **'In {amount}'**
  String acc_l_bank_money_in(String amount);

  /// No description provided for @acc_l_bank_money_out.
  ///
  /// In en, this message translates to:
  /// **'Out {amount}'**
  String acc_l_bank_money_out(String amount);

  /// No description provided for @acc_l_bank_suggested.
  ///
  /// In en, this message translates to:
  /// **'Suggested: {narration} ({score}% match)'**
  String acc_l_bank_suggested(String narration, int score);

  /// No description provided for @acc_l_bank_fee_line.
  ///
  /// In en, this message translates to:
  /// **'Settlement fee {fee} goes to Bank charges'**
  String acc_l_bank_fee_line(String fee);

  /// No description provided for @acc_l_bank_matched_to.
  ///
  /// In en, this message translates to:
  /// **'Matched to {summary}'**
  String acc_l_bank_matched_to(String summary);

  /// No description provided for @acc_l_bank_match.
  ///
  /// In en, this message translates to:
  /// **'Match'**
  String get acc_l_bank_match;

  /// No description provided for @acc_l_bank_unmatch.
  ///
  /// In en, this message translates to:
  /// **'Unmatch'**
  String get acc_l_bank_unmatch;

  /// No description provided for @acc_l_bank_ignore.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get acc_l_bank_ignore;

  /// No description provided for @acc_l_bank_create_expense.
  ///
  /// In en, this message translates to:
  /// **'Create expense'**
  String get acc_l_bank_create_expense;

  /// No description provided for @acc_l_bank_matched_toast.
  ///
  /// In en, this message translates to:
  /// **'Matched'**
  String get acc_l_bank_matched_toast;

  /// No description provided for @acc_l_bank_unmatched_toast.
  ///
  /// In en, this message translates to:
  /// **'Unmatched'**
  String get acc_l_bank_unmatched_toast;

  /// No description provided for @acc_l_bank_ignored_toast.
  ///
  /// In en, this message translates to:
  /// **'Ignored'**
  String get acc_l_bank_ignored_toast;

  /// No description provided for @acc_l_bank_expense_toast.
  ///
  /// In en, this message translates to:
  /// **'Expense created and matched'**
  String get acc_l_bank_expense_toast;

  /// No description provided for @acc_l_match_title.
  ///
  /// In en, this message translates to:
  /// **'Match bank line'**
  String get acc_l_match_title;

  /// No description provided for @acc_l_match_bank_amount.
  ///
  /// In en, this message translates to:
  /// **'Bank amount: {amount}'**
  String acc_l_match_bank_amount(String amount);

  /// No description provided for @acc_l_match_pick.
  ///
  /// In en, this message translates to:
  /// **'Pick the ledger lines this bank line settles. Several lines must add up to the bank amount.'**
  String get acc_l_match_pick;

  /// No description provided for @acc_l_match_none.
  ///
  /// In en, this message translates to:
  /// **'No ledger lines to match near this date'**
  String get acc_l_match_none;

  /// No description provided for @acc_l_match_score.
  ///
  /// In en, this message translates to:
  /// **'{score}% match'**
  String acc_l_match_score(int score);

  /// No description provided for @acc_l_match_selected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get acc_l_match_selected;

  /// No description provided for @acc_l_match_received.
  ///
  /// In en, this message translates to:
  /// **'Received in bank'**
  String get acc_l_match_received;

  /// No description provided for @acc_l_match_fee_label.
  ///
  /// In en, this message translates to:
  /// **'Settlement fee'**
  String get acc_l_match_fee_label;

  /// No description provided for @acc_l_match_select.
  ///
  /// In en, this message translates to:
  /// **'Select at least one line'**
  String get acc_l_match_select;

  /// No description provided for @acc_l_match_exact.
  ///
  /// In en, this message translates to:
  /// **'Amounts match'**
  String get acc_l_match_exact;

  /// No description provided for @acc_l_match_fee.
  ///
  /// In en, this message translates to:
  /// **'Settlement fee {fee} posts to Bank charges'**
  String acc_l_match_fee(String fee);

  /// No description provided for @acc_l_match_off_by.
  ///
  /// In en, this message translates to:
  /// **'Off by {amount}'**
  String acc_l_match_off_by(String amount);

  /// No description provided for @acc_l_expense_title.
  ///
  /// In en, this message translates to:
  /// **'Create expense from bank line'**
  String get acc_l_expense_title;

  /// No description provided for @acc_l_expense_category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get acc_l_expense_category;

  /// No description provided for @acc_l_expense_paid_to.
  ///
  /// In en, this message translates to:
  /// **'Paid to'**
  String get acc_l_expense_paid_to;

  /// No description provided for @acc_l_expense_paid_to_required.
  ///
  /// In en, this message translates to:
  /// **'Enter who was paid'**
  String get acc_l_expense_paid_to_required;

  /// No description provided for @acc_l_expense_create.
  ///
  /// In en, this message translates to:
  /// **'Create expense'**
  String get acc_l_expense_create;

  /// No description provided for @acc_l_expense_summary.
  ///
  /// In en, this message translates to:
  /// **'{amount} paid on {date}. This books an expense paid from Bank and matches the line.'**
  String acc_l_expense_summary(String amount, String date);

  /// No description provided for @acc_l_export_title.
  ///
  /// In en, this message translates to:
  /// **'Export to Tally / Xero'**
  String get acc_l_export_title;

  /// No description provided for @acc_l_export_format.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get acc_l_export_format;

  /// No description provided for @acc_l_export_tally.
  ///
  /// In en, this message translates to:
  /// **'Tally XML'**
  String get acc_l_export_tally;

  /// No description provided for @acc_l_export_csv.
  ///
  /// In en, this message translates to:
  /// **'CSV journal'**
  String get acc_l_export_csv;

  /// No description provided for @acc_l_export_tally_hint.
  ///
  /// In en, this message translates to:
  /// **'Sales, Purchase, Payment, Receipt and Journal vouchers for import into Tally Prime.'**
  String get acc_l_export_tally_hint;

  /// No description provided for @acc_l_export_csv_hint.
  ///
  /// In en, this message translates to:
  /// **'One row per journal line, for Xero, Zoho or a spreadsheet.'**
  String get acc_l_export_csv_hint;

  /// No description provided for @acc_l_export_run.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get acc_l_export_run;

  /// No description provided for @acc_l_export_saved.
  ///
  /// In en, this message translates to:
  /// **'Exported {file}'**
  String acc_l_export_saved(String file);

  /// No description provided for @acc_l_set_title.
  ///
  /// In en, this message translates to:
  /// **'Accounting settings'**
  String get acc_l_set_title;

  /// No description provided for @acc_l_set_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get acc_l_set_breadcrumb;

  /// No description provided for @acc_l_set_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see accounting settings'**
  String get acc_l_set_no_access;

  /// No description provided for @acc_l_set_saved.
  ///
  /// In en, this message translates to:
  /// **'Accounting settings saved'**
  String get acc_l_set_saved;

  /// No description provided for @acc_l_set_rev_title.
  ///
  /// In en, this message translates to:
  /// **'Revenue accounts'**
  String get acc_l_set_rev_title;

  /// No description provided for @acc_l_set_rev_hint.
  ///
  /// In en, this message translates to:
  /// **'Which income account each tax class posts its sales to.'**
  String get acc_l_set_rev_hint;

  /// No description provided for @acc_l_set_rev_class.
  ///
  /// In en, this message translates to:
  /// **'Revenue account for {name}'**
  String acc_l_set_rev_class(String name);

  /// No description provided for @acc_l_set_rev_default.
  ///
  /// In en, this message translates to:
  /// **'Default (Other sales)'**
  String get acc_l_set_rev_default;

  /// No description provided for @acc_l_set_rev_none.
  ///
  /// In en, this message translates to:
  /// **'No tax classes yet. Add them under Tax settings.'**
  String get acc_l_set_rev_none;

  /// No description provided for @acc_l_set_cat_title.
  ///
  /// In en, this message translates to:
  /// **'Expense categories'**
  String get acc_l_set_cat_title;

  /// No description provided for @acc_l_set_cat_hint.
  ///
  /// In en, this message translates to:
  /// **'Each category posts its expenses to a ledger account. Existing expenses keep their category.'**
  String get acc_l_set_cat_hint;

  /// No description provided for @acc_l_set_cat_name.
  ///
  /// In en, this message translates to:
  /// **'Category name'**
  String get acc_l_set_cat_name;

  /// No description provided for @acc_l_set_cat_account.
  ///
  /// In en, this message translates to:
  /// **'Ledger account'**
  String get acc_l_set_cat_account;

  /// No description provided for @acc_l_set_cat_add.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get acc_l_set_cat_add;

  /// No description provided for @acc_l_set_cat_remove.
  ///
  /// In en, this message translates to:
  /// **'Remove category'**
  String get acc_l_set_cat_remove;

  /// No description provided for @acc_l_set_general_title.
  ///
  /// In en, this message translates to:
  /// **'Payables, cash and year'**
  String get acc_l_set_general_title;

  /// No description provided for @acc_l_set_fy.
  ///
  /// In en, this message translates to:
  /// **'Financial year starts in'**
  String get acc_l_set_fy;

  /// No description provided for @acc_l_set_terms.
  ///
  /// In en, this message translates to:
  /// **'Default payment terms (days)'**
  String get acc_l_set_terms;

  /// No description provided for @acc_l_set_terms_hint.
  ///
  /// In en, this message translates to:
  /// **'Used for vendor bills when the vendor has no terms.'**
  String get acc_l_set_terms_hint;

  /// No description provided for @acc_l_set_tolerance.
  ///
  /// In en, this message translates to:
  /// **'Cash difference tolerance (₹)'**
  String get acc_l_set_tolerance;

  /// No description provided for @acc_l_set_tolerance_hint.
  ///
  /// In en, this message translates to:
  /// **'A reason is needed at day close when the difference is more than this.'**
  String get acc_l_set_tolerance_hint;

  /// No description provided for @acc_l_set_lock_pin.
  ///
  /// In en, this message translates to:
  /// **'Day lock needs a manager PIN'**
  String get acc_l_set_lock_pin;

  /// No description provided for @acc_l_set_lock_pin_hint.
  ///
  /// In en, this message translates to:
  /// **'Ask for a PIN when locking a day.'**
  String get acc_l_set_lock_pin_hint;

  /// No description provided for @acc_l_set_tally_title.
  ///
  /// In en, this message translates to:
  /// **'Tally export'**
  String get acc_l_set_tally_title;

  /// No description provided for @acc_l_set_tally_hint.
  ///
  /// In en, this message translates to:
  /// **'Names used in the Tally XML.'**
  String get acc_l_set_tally_hint;

  /// No description provided for @acc_l_set_tally_company.
  ///
  /// In en, this message translates to:
  /// **'Company name'**
  String get acc_l_set_tally_company;

  /// No description provided for @acc_l_set_tally_company_hint.
  ///
  /// In en, this message translates to:
  /// **'Optional. Leave empty to import into the open company.'**
  String get acc_l_set_tally_company_hint;

  /// No description provided for @acc_l_set_tally_sales.
  ///
  /// In en, this message translates to:
  /// **'Sales voucher type'**
  String get acc_l_set_tally_sales;

  /// No description provided for @acc_l_set_tally_purchase.
  ///
  /// In en, this message translates to:
  /// **'Purchase voucher type'**
  String get acc_l_set_tally_purchase;

  /// No description provided for @acc_l_set_err_range.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from {min} to {max}'**
  String acc_l_set_err_range(int min, int max);

  /// No description provided for @acc_l_set_err_tolerance.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount of 0 or more'**
  String get acc_l_set_err_tolerance;

  /// No description provided for @acc_l_set_err_required.
  ///
  /// In en, this message translates to:
  /// **'This is required'**
  String get acc_l_set_err_required;

  /// No description provided for @acc_l_set_err_cat_name.
  ///
  /// In en, this message translates to:
  /// **'Enter a category name'**
  String get acc_l_set_err_cat_name;

  /// No description provided for @acc_l_set_err_cat_duplicate.
  ///
  /// In en, this message translates to:
  /// **'Two categories can’t share a name'**
  String get acc_l_set_err_cat_duplicate;

  /// No description provided for @acc_l_set_err_cat_account.
  ///
  /// In en, this message translates to:
  /// **'Pick a ledger account'**
  String get acc_l_set_err_cat_account;

  /// No description provided for @acc_l_month_1.
  ///
  /// In en, this message translates to:
  /// **'January'**
  String get acc_l_month_1;

  /// No description provided for @acc_l_month_2.
  ///
  /// In en, this message translates to:
  /// **'February'**
  String get acc_l_month_2;

  /// No description provided for @acc_l_month_3.
  ///
  /// In en, this message translates to:
  /// **'March'**
  String get acc_l_month_3;

  /// No description provided for @acc_l_month_4.
  ///
  /// In en, this message translates to:
  /// **'April'**
  String get acc_l_month_4;

  /// No description provided for @acc_l_month_5.
  ///
  /// In en, this message translates to:
  /// **'May'**
  String get acc_l_month_5;

  /// No description provided for @acc_l_month_6.
  ///
  /// In en, this message translates to:
  /// **'June'**
  String get acc_l_month_6;

  /// No description provided for @acc_l_month_7.
  ///
  /// In en, this message translates to:
  /// **'July'**
  String get acc_l_month_7;

  /// No description provided for @acc_l_month_8.
  ///
  /// In en, this message translates to:
  /// **'August'**
  String get acc_l_month_8;

  /// No description provided for @acc_l_month_9.
  ///
  /// In en, this message translates to:
  /// **'September'**
  String get acc_l_month_9;

  /// No description provided for @acc_l_month_10.
  ///
  /// In en, this message translates to:
  /// **'October'**
  String get acc_l_month_10;

  /// No description provided for @acc_l_month_11.
  ///
  /// In en, this message translates to:
  /// **'November'**
  String get acc_l_month_11;

  /// No description provided for @acc_l_month_12.
  ///
  /// In en, this message translates to:
  /// **'December'**
  String get acc_l_month_12;

  /// No description provided for @hr_title.
  ///
  /// In en, this message translates to:
  /// **'Staff & shifts'**
  String get hr_title;

  /// No description provided for @hr_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'People & money'**
  String get hr_breadcrumb;

  /// No description provided for @hr_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see staff and shifts on this device.'**
  String get hr_no_access;

  /// No description provided for @hr_tab_roster.
  ///
  /// In en, this message translates to:
  /// **'Roster'**
  String get hr_tab_roster;

  /// No description provided for @hr_tab_attendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get hr_tab_attendance;

  /// No description provided for @hr_tab_leave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get hr_tab_leave;

  /// No description provided for @hr_tab_templates.
  ///
  /// In en, this message translates to:
  /// **'Shift templates'**
  String get hr_tab_templates;

  /// No description provided for @hr_tab_tips.
  ///
  /// In en, this message translates to:
  /// **'Tips & service charge'**
  String get hr_tab_tips;

  /// No description provided for @hr_tab_payroll.
  ///
  /// In en, this message translates to:
  /// **'Payroll export'**
  String get hr_tab_payroll;

  /// No description provided for @hr_copy_last_week.
  ///
  /// In en, this message translates to:
  /// **'Copy last week'**
  String get hr_copy_last_week;

  /// No description provided for @hr_publish_roster.
  ///
  /// In en, this message translates to:
  /// **'Publish roster'**
  String get hr_publish_roster;

  /// No description provided for @hr_add_shift.
  ///
  /// In en, this message translates to:
  /// **'Add shift'**
  String get hr_add_shift;

  /// No description provided for @hr_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get hr_cancel;

  /// No description provided for @hr_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get hr_save;

  /// No description provided for @hr_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get hr_close;

  /// No description provided for @hr_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get hr_edit;

  /// No description provided for @hr_apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get hr_apply;

  /// No description provided for @hr_remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get hr_remove;

  /// No description provided for @hr_active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get hr_active;

  /// No description provided for @hr_inactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get hr_inactive;

  /// No description provided for @hr_activate.
  ///
  /// In en, this message translates to:
  /// **'Activate'**
  String get hr_activate;

  /// No description provided for @hr_deactivate.
  ///
  /// In en, this message translates to:
  /// **'Deactivate'**
  String get hr_deactivate;

  /// No description provided for @hr_from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get hr_from;

  /// No description provided for @hr_to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get hr_to;

  /// No description provided for @hr_off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get hr_off;

  /// No description provided for @hr_col_staff.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get hr_col_staff;

  /// No description provided for @hr_col_hours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get hr_col_hours;

  /// No description provided for @hr_col_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get hr_col_actions;

  /// No description provided for @hr_col_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get hr_col_status;

  /// No description provided for @hr_minutes_short.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String hr_minutes_short(int minutes);

  /// No description provided for @hr_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get hr_err_generic;

  /// No description provided for @hr_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server. Check your connection.'**
  String get hr_err_network;

  /// No description provided for @hr_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You don’t have permission to do that.'**
  String get hr_err_forbidden;

  /// No description provided for @hr_err_shift_overlap.
  ///
  /// In en, this message translates to:
  /// **'This overlaps another shift for the same person.'**
  String get hr_err_shift_overlap;

  /// No description provided for @hr_err_on_leave.
  ///
  /// In en, this message translates to:
  /// **'This person is on approved leave that day.'**
  String get hr_err_on_leave;

  /// No description provided for @hr_err_over_weekly_hours.
  ///
  /// In en, this message translates to:
  /// **'This takes the person over their weekly hours limit.'**
  String get hr_err_over_weekly_hours;

  /// No description provided for @hr_err_tip_unallocated.
  ///
  /// In en, this message translates to:
  /// **'Nobody has worked hours this week, so the pool can’t be split yet. Check Attendance first.'**
  String get hr_err_tip_unallocated;

  /// No description provided for @hr_err_tip_locked.
  ///
  /// In en, this message translates to:
  /// **'This week is already locked and can’t be changed.'**
  String get hr_err_tip_locked;

  /// No description provided for @hr_err_payroll_blocked.
  ///
  /// In en, this message translates to:
  /// **'Payroll can’t be exported while clock-outs are missing. Fix them in Attendance first.'**
  String get hr_err_payroll_blocked;

  /// No description provided for @hr_err_staff_exists.
  ///
  /// In en, this message translates to:
  /// **'This user already has a staff profile at this outlet.'**
  String get hr_err_staff_exists;

  /// No description provided for @hr_err_reason_required.
  ///
  /// In en, this message translates to:
  /// **'Enter a reason'**
  String get hr_err_reason_required;

  /// No description provided for @hr_err_insufficient_balance.
  ///
  /// In en, this message translates to:
  /// **'There isn’t enough leave balance for this.'**
  String get hr_err_insufficient_balance;

  /// No description provided for @hr_err_leave_overlap.
  ///
  /// In en, this message translates to:
  /// **'This overlaps other leave for the same person.'**
  String get hr_err_leave_overlap;

  /// No description provided for @hr_err_config_invalid.
  ///
  /// In en, this message translates to:
  /// **'These HR settings aren’t valid. Check the fields and try again.'**
  String get hr_err_config_invalid;

  /// No description provided for @hr_err_date_invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a date as YYYY-MM-DD'**
  String get hr_err_date_invalid;

  /// No description provided for @hr_err_range_order.
  ///
  /// In en, this message translates to:
  /// **'The start date is after the end date'**
  String get hr_err_range_order;

  /// No description provided for @hr_err_number.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid number'**
  String get hr_err_number;

  /// No description provided for @hr_err_required.
  ///
  /// In en, this message translates to:
  /// **'This is required'**
  String get hr_err_required;

  /// No description provided for @hr_roster_week.
  ///
  /// In en, this message translates to:
  /// **'Week of {range}'**
  String hr_roster_week(String range);

  /// No description provided for @hr_week_prev.
  ///
  /// In en, this message translates to:
  /// **'Previous week'**
  String get hr_week_prev;

  /// No description provided for @hr_week_next.
  ///
  /// In en, this message translates to:
  /// **'Next week'**
  String get hr_week_next;

  /// No description provided for @hr_week_this.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get hr_week_this;

  /// No description provided for @hr_roster_draft.
  ///
  /// In en, this message translates to:
  /// **'Draft changes'**
  String get hr_roster_draft;

  /// No description provided for @hr_roster_published.
  ///
  /// In en, this message translates to:
  /// **'Published'**
  String get hr_roster_published;

  /// No description provided for @hr_roster_empty_badge.
  ///
  /// In en, this message translates to:
  /// **'No shifts yet'**
  String get hr_roster_empty_badge;

  /// No description provided for @hr_roster_labour.
  ///
  /// In en, this message translates to:
  /// **'Labour cost {percent}% of sales'**
  String hr_roster_labour(String percent);

  /// No description provided for @hr_roster_labour_none.
  ///
  /// In en, this message translates to:
  /// **'Labour cost: no sales forecast yet'**
  String get hr_roster_labour_none;

  /// No description provided for @hr_roster_uncosted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 staff member without an hourly cost is left out.} other{{count} staff without an hourly cost are left out.}}'**
  String hr_roster_uncosted(int count);

  /// No description provided for @hr_roster_no_staff.
  ///
  /// In en, this message translates to:
  /// **'No staff profiles yet'**
  String get hr_roster_no_staff;

  /// No description provided for @hr_roster_no_staff_hint.
  ///
  /// In en, this message translates to:
  /// **'Add staff profiles under Shift templates, then build the week here.'**
  String get hr_roster_no_staff_hint;

  /// No description provided for @hr_roster_hours_short.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String hr_roster_hours_short(String hours);

  /// No description provided for @hr_shift_add_title.
  ///
  /// In en, this message translates to:
  /// **'Add shift'**
  String get hr_shift_add_title;

  /// No description provided for @hr_shift_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit shift'**
  String get hr_shift_edit_title;

  /// No description provided for @hr_shift_staff.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get hr_shift_staff;

  /// No description provided for @hr_shift_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get hr_shift_date;

  /// No description provided for @hr_shift_template.
  ///
  /// In en, this message translates to:
  /// **'Shift'**
  String get hr_shift_template;

  /// No description provided for @hr_shift_custom.
  ///
  /// In en, this message translates to:
  /// **'Custom times'**
  String get hr_shift_custom;

  /// No description provided for @hr_shift_station.
  ///
  /// In en, this message translates to:
  /// **'Station'**
  String get hr_shift_station;

  /// No description provided for @hr_shift_no_station.
  ///
  /// In en, this message translates to:
  /// **'No station'**
  String get hr_shift_no_station;

  /// No description provided for @hr_shift_start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get hr_shift_start;

  /// No description provided for @hr_shift_end.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get hr_shift_end;

  /// No description provided for @hr_shift_break.
  ///
  /// In en, this message translates to:
  /// **'Break'**
  String get hr_shift_break;

  /// No description provided for @hr_shift_break_minutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String hr_shift_break_minutes(int minutes);

  /// No description provided for @hr_shift_overtime.
  ///
  /// In en, this message translates to:
  /// **'Overtime after'**
  String get hr_shift_overtime;

  /// No description provided for @hr_shift_overtime_hours.
  ///
  /// In en, this message translates to:
  /// **'{hours} hours'**
  String hr_shift_overtime_hours(int hours);

  /// No description provided for @hr_shift_overtime_hint.
  ///
  /// In en, this message translates to:
  /// **'Set in HR settings'**
  String get hr_shift_overtime_hint;

  /// No description provided for @hr_shift_note.
  ///
  /// In en, this message translates to:
  /// **'Note for staff'**
  String get hr_shift_note;

  /// No description provided for @hr_shift_note_hint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Match night, extra cover'**
  String get hr_shift_note_hint;

  /// No description provided for @hr_shift_delete.
  ///
  /// In en, this message translates to:
  /// **'Delete shift'**
  String get hr_shift_delete;

  /// No description provided for @hr_shift_delete_title.
  ///
  /// In en, this message translates to:
  /// **'Delete this shift?'**
  String get hr_shift_delete_title;

  /// No description provided for @hr_shift_delete_message.
  ///
  /// In en, this message translates to:
  /// **'Delete the shift of {name} on {date}?'**
  String hr_shift_delete_message(String name, String date);

  /// No description provided for @hr_shift_delete_confirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get hr_shift_delete_confirm;

  /// No description provided for @hr_shift_deleted.
  ///
  /// In en, this message translates to:
  /// **'Shift deleted'**
  String get hr_shift_deleted;

  /// No description provided for @hr_shift_saved.
  ///
  /// In en, this message translates to:
  /// **'Shift saved'**
  String get hr_shift_saved;

  /// No description provided for @hr_shift_save_anyway.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get hr_shift_save_anyway;

  /// No description provided for @hr_shift_err_staff.
  ///
  /// In en, this message translates to:
  /// **'Pick a staff member'**
  String get hr_shift_err_staff;

  /// No description provided for @hr_shift_err_time.
  ///
  /// In en, this message translates to:
  /// **'Enter a time as HH:mm'**
  String get hr_shift_err_time;

  /// No description provided for @hr_shift_footer.
  ///
  /// In en, this message translates to:
  /// **'Staff get the published roster on WhatsApp and in the app.'**
  String get hr_shift_footer;

  /// No description provided for @hr_copy_title.
  ///
  /// In en, this message translates to:
  /// **'Copy last week'**
  String get hr_copy_title;

  /// No description provided for @hr_copy_created.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No shifts were copied.} =1{1 shift copied as a draft.} other{{count} shifts copied as drafts.}}'**
  String hr_copy_created(int count);

  /// No description provided for @hr_copy_skipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shift was skipped:} other{{count} shifts were skipped:}}'**
  String hr_copy_skipped(int count);

  /// No description provided for @hr_copy_skip_on_leave.
  ///
  /// In en, this message translates to:
  /// **'on approved leave'**
  String get hr_copy_skip_on_leave;

  /// No description provided for @hr_copy_skip_inactive.
  ///
  /// In en, this message translates to:
  /// **'no longer active'**
  String get hr_copy_skip_inactive;

  /// No description provided for @hr_publish_title.
  ///
  /// In en, this message translates to:
  /// **'Publish the week of {week}?'**
  String hr_publish_title(String week);

  /// No description provided for @hr_publish_confirm.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get hr_publish_confirm;

  /// No description provided for @hr_publish_notified.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person gets their week on WhatsApp and in the app: {names}.} other{{count} people get their week on WhatsApp and in the app: {names}.}}'**
  String hr_publish_notified(int count, String names);

  /// No description provided for @hr_publish_nobody.
  ///
  /// In en, this message translates to:
  /// **'Nobody gets a WhatsApp message. Staff see the roster in the app.'**
  String get hr_publish_nobody;

  /// No description provided for @hr_publish_app_only.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person has no WhatsApp consent or number and sees the roster in the app only.} other{{count} people have no WhatsApp consent or number and see the roster in the app only.}}'**
  String hr_publish_app_only(int count);

  /// No description provided for @hr_publish_done.
  ///
  /// In en, this message translates to:
  /// **'Published {published} shifts · {notified} notified'**
  String hr_publish_done(int published, int notified);

  /// No description provided for @hr_att_today_title.
  ///
  /// In en, this message translates to:
  /// **'Today’s attendance'**
  String get hr_att_today_title;

  /// No description provided for @hr_att_today_hint.
  ///
  /// In en, this message translates to:
  /// **'Clock-in by PIN on the POS'**
  String get hr_att_today_hint;

  /// No description provided for @hr_att_today_empty.
  ///
  /// In en, this message translates to:
  /// **'Nobody is rostered today.'**
  String get hr_att_today_empty;

  /// No description provided for @hr_att_col_scheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get hr_att_col_scheduled;

  /// No description provided for @hr_att_col_in.
  ///
  /// In en, this message translates to:
  /// **'Clocked in'**
  String get hr_att_col_in;

  /// No description provided for @hr_att_col_out.
  ///
  /// In en, this message translates to:
  /// **'Clocked out'**
  String get hr_att_col_out;

  /// No description provided for @hr_att_col_break.
  ///
  /// In en, this message translates to:
  /// **'Break'**
  String get hr_att_col_break;

  /// No description provided for @hr_att_col_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get hr_att_col_status;

  /// No description provided for @hr_att_col_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get hr_att_col_date;

  /// No description provided for @hr_att_col_worked.
  ///
  /// In en, this message translates to:
  /// **'Worked'**
  String get hr_att_col_worked;

  /// No description provided for @hr_att_col_overtime.
  ///
  /// In en, this message translates to:
  /// **'Overtime'**
  String get hr_att_col_overtime;

  /// No description provided for @hr_att_col_flags.
  ///
  /// In en, this message translates to:
  /// **'Flags'**
  String get hr_att_col_flags;

  /// No description provided for @hr_staff_col_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get hr_staff_col_name;

  /// No description provided for @hr_att_scheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get hr_att_scheduled;

  /// No description provided for @hr_att_on_shift.
  ///
  /// In en, this message translates to:
  /// **'On shift'**
  String get hr_att_on_shift;

  /// No description provided for @hr_att_on_break.
  ///
  /// In en, this message translates to:
  /// **'On break'**
  String get hr_att_on_break;

  /// No description provided for @hr_att_late.
  ///
  /// In en, this message translates to:
  /// **'Late {minutes} min'**
  String hr_att_late(int minutes);

  /// No description provided for @hr_att_absent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get hr_att_absent;

  /// No description provided for @hr_att_done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get hr_att_done;

  /// No description provided for @hr_att_missing_out.
  ///
  /// In en, this message translates to:
  /// **'Missing clock-out'**
  String get hr_att_missing_out;

  /// No description provided for @hr_att_on_leave.
  ///
  /// In en, this message translates to:
  /// **'On leave'**
  String get hr_att_on_leave;

  /// No description provided for @hr_att_mark_leave.
  ///
  /// In en, this message translates to:
  /// **'Mark leave'**
  String get hr_att_mark_leave;

  /// No description provided for @hr_att_find_cover.
  ///
  /// In en, this message translates to:
  /// **'Find cover'**
  String get hr_att_find_cover;

  /// No description provided for @hr_att_range_title.
  ///
  /// In en, this message translates to:
  /// **'Attendance by date'**
  String get hr_att_range_title;

  /// No description provided for @hr_att_range_empty.
  ///
  /// In en, this message translates to:
  /// **'No attendance in this range.'**
  String get hr_att_range_empty;

  /// No description provided for @hr_att_staff_filter.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get hr_att_staff_filter;

  /// No description provided for @hr_att_everyone.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get hr_att_everyone;

  /// No description provided for @hr_flag_missing_out.
  ///
  /// In en, this message translates to:
  /// **'Missing clock-out'**
  String get hr_flag_missing_out;

  /// No description provided for @hr_flag_late.
  ///
  /// In en, this message translates to:
  /// **'Late'**
  String get hr_flag_late;

  /// No description provided for @hr_flag_absent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get hr_flag_absent;

  /// No description provided for @hr_flag_edited.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get hr_flag_edited;

  /// No description provided for @hr_events_title.
  ///
  /// In en, this message translates to:
  /// **'{name} · {date}'**
  String hr_events_title(String name, String date);

  /// No description provided for @hr_events_add.
  ///
  /// In en, this message translates to:
  /// **'Add event'**
  String get hr_events_add;

  /// No description provided for @hr_events_empty.
  ///
  /// In en, this message translates to:
  /// **'No clock events this day.'**
  String get hr_events_empty;

  /// No description provided for @hr_event_in.
  ///
  /// In en, this message translates to:
  /// **'Clock in'**
  String get hr_event_in;

  /// No description provided for @hr_event_break_start.
  ///
  /// In en, this message translates to:
  /// **'Break start'**
  String get hr_event_break_start;

  /// No description provided for @hr_event_break_end.
  ///
  /// In en, this message translates to:
  /// **'Break end'**
  String get hr_event_break_end;

  /// No description provided for @hr_event_out.
  ///
  /// In en, this message translates to:
  /// **'Clock out'**
  String get hr_event_out;

  /// No description provided for @hr_event_voided.
  ///
  /// In en, this message translates to:
  /// **'Replaced'**
  String get hr_event_voided;

  /// No description provided for @hr_event_type.
  ///
  /// In en, this message translates to:
  /// **'Event'**
  String get hr_event_type;

  /// No description provided for @hr_event_time.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get hr_event_time;

  /// No description provided for @hr_event_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get hr_event_reason;

  /// No description provided for @hr_event_add_title.
  ///
  /// In en, this message translates to:
  /// **'Add clock event'**
  String get hr_event_add_title;

  /// No description provided for @hr_event_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit clock event'**
  String get hr_event_edit_title;

  /// No description provided for @hr_event_saved.
  ///
  /// In en, this message translates to:
  /// **'Saved. The change is kept in the audit trail.'**
  String get hr_event_saved;

  /// No description provided for @hr_markleave_title.
  ///
  /// In en, this message translates to:
  /// **'Mark {name} on leave'**
  String hr_markleave_title(String name);

  /// No description provided for @hr_markleave_confirm.
  ///
  /// In en, this message translates to:
  /// **'Mark on leave'**
  String get hr_markleave_confirm;

  /// No description provided for @hr_markleave_done.
  ///
  /// In en, this message translates to:
  /// **'{name} marked on leave'**
  String hr_markleave_done(String name);

  /// No description provided for @hr_cover_title.
  ///
  /// In en, this message translates to:
  /// **'Cover for {name}'**
  String hr_cover_title(String name);

  /// No description provided for @hr_cover_none.
  ///
  /// In en, this message translates to:
  /// **'No one is free: same role, not rostered, not on leave and under the hours limit.'**
  String get hr_cover_none;

  /// No description provided for @hr_cover_hours.
  ///
  /// In en, this message translates to:
  /// **'{hours} h this week'**
  String hr_cover_hours(String hours);

  /// No description provided for @hr_cover_assign.
  ///
  /// In en, this message translates to:
  /// **'Assign'**
  String get hr_cover_assign;

  /// No description provided for @hr_cover_assigned.
  ///
  /// In en, this message translates to:
  /// **'{name} now covers the {time} shift'**
  String hr_cover_assigned(String name, String time);

  /// No description provided for @hr_leave_title.
  ///
  /// In en, this message translates to:
  /// **'Leave requests'**
  String get hr_leave_title;

  /// No description provided for @hr_leave_title_waiting.
  ///
  /// In en, this message translates to:
  /// **'Leave requests · {count} waiting'**
  String hr_leave_title_waiting(int count);

  /// No description provided for @hr_leave_policy.
  ///
  /// In en, this message translates to:
  /// **'Leave policy'**
  String get hr_leave_policy;

  /// No description provided for @hr_leave_filter_pending.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get hr_leave_filter_pending;

  /// No description provided for @hr_leave_filter_approved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get hr_leave_filter_approved;

  /// No description provided for @hr_leave_filter_declined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get hr_leave_filter_declined;

  /// No description provided for @hr_leave_filter_all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get hr_leave_filter_all;

  /// No description provided for @hr_leave_empty.
  ///
  /// In en, this message translates to:
  /// **'No leave requests here.'**
  String get hr_leave_empty;

  /// No description provided for @hr_leave_col_type.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get hr_leave_col_type;

  /// No description provided for @hr_leave_col_dates.
  ///
  /// In en, this message translates to:
  /// **'Dates'**
  String get hr_leave_col_dates;

  /// No description provided for @hr_leave_col_days.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get hr_leave_col_days;

  /// No description provided for @hr_leave_col_balance.
  ///
  /// In en, this message translates to:
  /// **'Balance after'**
  String get hr_leave_col_balance;

  /// No description provided for @hr_leave_col_clash.
  ///
  /// In en, this message translates to:
  /// **'Clash'**
  String get hr_leave_col_clash;

  /// No description provided for @hr_leave_clash_left.
  ///
  /// In en, this message translates to:
  /// **'{remaining} {role} left'**
  String hr_leave_clash_left(int remaining, String role);

  /// No description provided for @hr_leave_cover_found.
  ///
  /// In en, this message translates to:
  /// **'Cover found: {names}'**
  String hr_leave_cover_found(String names);

  /// No description provided for @hr_leave_no_clash.
  ///
  /// In en, this message translates to:
  /// **'No clash'**
  String get hr_leave_no_clash;

  /// No description provided for @hr_leave_approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get hr_leave_approve;

  /// No description provided for @hr_leave_decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get hr_leave_decline;

  /// No description provided for @hr_leave_approved.
  ///
  /// In en, this message translates to:
  /// **'Leave approved for {name}'**
  String hr_leave_approved(String name);

  /// No description provided for @hr_leave_declined.
  ///
  /// In en, this message translates to:
  /// **'Leave declined for {name}'**
  String hr_leave_declined(String name);

  /// No description provided for @hr_leave_cancelled_shifts.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shift was cancelled. Find cover for it?} other{{count} shifts were cancelled. Find cover for them?}}'**
  String hr_leave_cancelled_shifts(int count);

  /// No description provided for @hr_bal_title.
  ///
  /// In en, this message translates to:
  /// **'Leave balances'**
  String get hr_bal_title;

  /// No description provided for @hr_bal_empty.
  ///
  /// In en, this message translates to:
  /// **'No leave balances yet.'**
  String get hr_bal_empty;

  /// No description provided for @hr_bal_cell.
  ///
  /// In en, this message translates to:
  /// **'{available} of {total}'**
  String hr_bal_cell(String available, String total);

  /// No description provided for @hr_bal_adjust.
  ///
  /// In en, this message translates to:
  /// **'Adjust'**
  String get hr_bal_adjust;

  /// No description provided for @hr_bal_adjust_title.
  ///
  /// In en, this message translates to:
  /// **'Adjust balance · {name}'**
  String hr_bal_adjust_title(String name);

  /// No description provided for @hr_bal_adjust_amount.
  ///
  /// In en, this message translates to:
  /// **'Manual adjustment (days)'**
  String get hr_bal_adjust_amount;

  /// No description provided for @hr_bal_adjust_hint.
  ///
  /// In en, this message translates to:
  /// **'Use a minus to take days away. This replaces the earlier adjustment.'**
  String get hr_bal_adjust_hint;

  /// No description provided for @hr_bal_saved.
  ///
  /// In en, this message translates to:
  /// **'Balance updated for {name}'**
  String hr_bal_saved(String name);

  /// No description provided for @hr_swap_title.
  ///
  /// In en, this message translates to:
  /// **'Shift swaps'**
  String get hr_swap_title;

  /// No description provided for @hr_swap_empty.
  ///
  /// In en, this message translates to:
  /// **'No swaps waiting.'**
  String get hr_swap_empty;

  /// No description provided for @hr_swap_line.
  ///
  /// In en, this message translates to:
  /// **'{from} offers {shift} to {to}'**
  String hr_swap_line(String from, String shift, String to);

  /// No description provided for @hr_swap_accepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted by the colleague, waiting for you'**
  String get hr_swap_accepted;

  /// No description provided for @hr_swap_offered.
  ///
  /// In en, this message translates to:
  /// **'Offered, waiting for the colleague'**
  String get hr_swap_offered;

  /// No description provided for @hr_swap_approved.
  ///
  /// In en, this message translates to:
  /// **'Swap approved. The roster is updated.'**
  String get hr_swap_approved;

  /// No description provided for @hr_swap_declined.
  ///
  /// In en, this message translates to:
  /// **'Swap declined'**
  String get hr_swap_declined;

  /// No description provided for @hr_tpl_title.
  ///
  /// In en, this message translates to:
  /// **'Shift templates'**
  String get hr_tpl_title;

  /// No description provided for @hr_tpl_add.
  ///
  /// In en, this message translates to:
  /// **'Add template'**
  String get hr_tpl_add;

  /// No description provided for @hr_tpl_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit template'**
  String get hr_tpl_edit;

  /// No description provided for @hr_tpl_empty.
  ///
  /// In en, this message translates to:
  /// **'No shift templates yet.'**
  String get hr_tpl_empty;

  /// No description provided for @hr_tpl_col_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get hr_tpl_col_name;

  /// No description provided for @hr_tpl_col_times.
  ///
  /// In en, this message translates to:
  /// **'Times'**
  String get hr_tpl_col_times;

  /// No description provided for @hr_tpl_col_break.
  ///
  /// In en, this message translates to:
  /// **'Break (min)'**
  String get hr_tpl_col_break;

  /// No description provided for @hr_tpl_col_colour.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get hr_tpl_col_colour;

  /// No description provided for @hr_tpl_next_day.
  ///
  /// In en, this message translates to:
  /// **'(next day)'**
  String get hr_tpl_next_day;

  /// No description provided for @hr_tpl_overnight_hint.
  ///
  /// In en, this message translates to:
  /// **'The shift ends the next day and belongs to its start date.'**
  String get hr_tpl_overnight_hint;

  /// No description provided for @hr_tpl_saved.
  ///
  /// In en, this message translates to:
  /// **'Template saved'**
  String get hr_tpl_saved;

  /// No description provided for @hr_station_title.
  ///
  /// In en, this message translates to:
  /// **'Stations'**
  String get hr_station_title;

  /// No description provided for @hr_station_empty.
  ///
  /// In en, this message translates to:
  /// **'No stations yet.'**
  String get hr_station_empty;

  /// No description provided for @hr_station_new.
  ///
  /// In en, this message translates to:
  /// **'New station'**
  String get hr_station_new;

  /// No description provided for @hr_station_add.
  ///
  /// In en, this message translates to:
  /// **'Add station'**
  String get hr_station_add;

  /// No description provided for @hr_staff_title.
  ///
  /// In en, this message translates to:
  /// **'Staff profiles'**
  String get hr_staff_title;

  /// No description provided for @hr_staff_add.
  ///
  /// In en, this message translates to:
  /// **'Add staff profile'**
  String get hr_staff_add;

  /// No description provided for @hr_staff_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit staff profile'**
  String get hr_staff_edit;

  /// No description provided for @hr_staff_empty.
  ///
  /// In en, this message translates to:
  /// **'No staff profiles yet.'**
  String get hr_staff_empty;

  /// No description provided for @hr_staff_user.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get hr_staff_user;

  /// No description provided for @hr_staff_col_role.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get hr_staff_col_role;

  /// No description provided for @hr_staff_col_station.
  ///
  /// In en, this message translates to:
  /// **'Default station'**
  String get hr_staff_col_station;

  /// No description provided for @hr_staff_col_cost.
  ///
  /// In en, this message translates to:
  /// **'Hourly cost (₹)'**
  String get hr_staff_col_cost;

  /// No description provided for @hr_staff_cost_hint.
  ///
  /// In en, this message translates to:
  /// **'Only for the labour cost estimate, not salary.'**
  String get hr_staff_cost_hint;

  /// No description provided for @hr_staff_col_max.
  ///
  /// In en, this message translates to:
  /// **'Max hours a week'**
  String get hr_staff_col_max;

  /// No description provided for @hr_staff_col_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get hr_staff_col_whatsapp;

  /// No description provided for @hr_staff_designation.
  ///
  /// In en, this message translates to:
  /// **'Designation'**
  String get hr_staff_designation;

  /// No description provided for @hr_staff_joined.
  ///
  /// In en, this message translates to:
  /// **'Joined on'**
  String get hr_staff_joined;

  /// No description provided for @hr_staff_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp consent'**
  String get hr_staff_whatsapp;

  /// No description provided for @hr_staff_whatsapp_hint.
  ///
  /// In en, this message translates to:
  /// **'Send this person their published roster on WhatsApp.'**
  String get hr_staff_whatsapp_hint;

  /// No description provided for @hr_staff_consent_yes.
  ///
  /// In en, this message translates to:
  /// **'Consent given'**
  String get hr_staff_consent_yes;

  /// No description provided for @hr_staff_consent_no.
  ///
  /// In en, this message translates to:
  /// **'No consent'**
  String get hr_staff_consent_no;

  /// No description provided for @hr_staff_saved.
  ///
  /// In en, this message translates to:
  /// **'Staff profile saved'**
  String get hr_staff_saved;

  /// No description provided for @hr_tips_week.
  ///
  /// In en, this message translates to:
  /// **'Week of {week}'**
  String hr_tips_week(String week);

  /// No description provided for @hr_tips_title.
  ///
  /// In en, this message translates to:
  /// **'Tips & service charge · {week}'**
  String hr_tips_title(String week);

  /// No description provided for @hr_tips_status_draft.
  ///
  /// In en, this message translates to:
  /// **'Not paid out yet'**
  String get hr_tips_status_draft;

  /// No description provided for @hr_tips_status_locked.
  ///
  /// In en, this message translates to:
  /// **'Locked and added to payroll'**
  String get hr_tips_status_locked;

  /// No description provided for @hr_tips_pool.
  ///
  /// In en, this message translates to:
  /// **'Pool this week'**
  String get hr_tips_pool;

  /// No description provided for @hr_tips_tips.
  ///
  /// In en, this message translates to:
  /// **'Tips'**
  String get hr_tips_tips;

  /// No description provided for @hr_tips_service.
  ///
  /// In en, this message translates to:
  /// **'Service charge'**
  String get hr_tips_service;

  /// No description provided for @hr_tips_house.
  ///
  /// In en, this message translates to:
  /// **'House keeps'**
  String get hr_tips_house;

  /// No description provided for @hr_tips_split_by.
  ///
  /// In en, this message translates to:
  /// **'Split by'**
  String get hr_tips_split_by;

  /// No description provided for @hr_tips_method_points.
  ///
  /// In en, this message translates to:
  /// **'Hours worked × role points'**
  String get hr_tips_method_points;

  /// No description provided for @hr_tips_method_equal.
  ///
  /// In en, this message translates to:
  /// **'Equal shares'**
  String get hr_tips_method_equal;

  /// No description provided for @hr_tips_method_hours.
  ///
  /// In en, this message translates to:
  /// **'Hours only'**
  String get hr_tips_method_hours;

  /// No description provided for @hr_tips_empty.
  ///
  /// In en, this message translates to:
  /// **'No worked hours this week yet.'**
  String get hr_tips_empty;

  /// No description provided for @hr_tips_col_points.
  ///
  /// In en, this message translates to:
  /// **'Role points'**
  String get hr_tips_col_points;

  /// No description provided for @hr_tips_col_share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get hr_tips_col_share;

  /// No description provided for @hr_tips_col_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get hr_tips_col_amount;

  /// No description provided for @hr_tips_col_adjust.
  ///
  /// In en, this message translates to:
  /// **'Adjustment'**
  String get hr_tips_col_adjust;

  /// No description provided for @hr_tips_adjust.
  ///
  /// In en, this message translates to:
  /// **'Adjust'**
  String get hr_tips_adjust;

  /// No description provided for @hr_tips_adjust_title.
  ///
  /// In en, this message translates to:
  /// **'Adjust · {name}'**
  String hr_tips_adjust_title(String name);

  /// No description provided for @hr_tips_adjust_amount.
  ///
  /// In en, this message translates to:
  /// **'Adjustment (₹)'**
  String get hr_tips_adjust_amount;

  /// No description provided for @hr_tips_adjust_hint.
  ///
  /// In en, this message translates to:
  /// **'Use a minus to take money away. A reason is kept with the line.'**
  String get hr_tips_adjust_hint;

  /// No description provided for @hr_tips_adjusted.
  ///
  /// In en, this message translates to:
  /// **'Adjustment saved for {name}'**
  String hr_tips_adjusted(String name);

  /// No description provided for @hr_tips_lock.
  ///
  /// In en, this message translates to:
  /// **'Lock & add to payroll'**
  String get hr_tips_lock;

  /// No description provided for @hr_tips_lock_title.
  ///
  /// In en, this message translates to:
  /// **'Lock {week} and add to payroll?'**
  String hr_tips_lock_title(String week);

  /// No description provided for @hr_tips_lock_message.
  ///
  /// In en, this message translates to:
  /// **'This adds payout lines for {amount} to payroll and posts the journal. The week can’t be changed after that.'**
  String hr_tips_lock_message(String amount);

  /// No description provided for @hr_tips_locked_toast.
  ///
  /// In en, this message translates to:
  /// **'Locked and added to payroll'**
  String get hr_tips_locked_toast;

  /// No description provided for @hr_tips_locked_note.
  ///
  /// In en, this message translates to:
  /// **'This week is locked. Its payout lines went to payroll.'**
  String get hr_tips_locked_note;

  /// No description provided for @hr_pay_title.
  ///
  /// In en, this message translates to:
  /// **'Payroll export · {period}'**
  String hr_pay_title(String period);

  /// No description provided for @hr_pay_format.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get hr_pay_format;

  /// No description provided for @hr_pay_format_xlsx.
  ///
  /// In en, this message translates to:
  /// **'Excel (generic)'**
  String get hr_pay_format_xlsx;

  /// No description provided for @hr_pay_format_tally.
  ///
  /// In en, this message translates to:
  /// **'Tally payroll'**
  String get hr_pay_format_tally;

  /// No description provided for @hr_pay_format_zoho.
  ///
  /// In en, this message translates to:
  /// **'Zoho Payroll'**
  String get hr_pay_format_zoho;

  /// No description provided for @hr_pay_outlets.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get hr_pay_outlets;

  /// No description provided for @hr_pay_staff.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get hr_pay_staff;

  /// No description provided for @hr_pay_hours.
  ///
  /// In en, this message translates to:
  /// **'Hours · overtime'**
  String get hr_pay_hours;

  /// No description provided for @hr_pay_tips.
  ///
  /// In en, this message translates to:
  /// **'Tips & service to pay'**
  String get hr_pay_tips;

  /// No description provided for @hr_pay_blocked.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 staff member has a missing clock-out ({names}). Fix it in Attendance before exporting.} other{{count} staff have missing clock-outs ({names}). Fix them in Attendance before exporting.}}'**
  String hr_pay_blocked(int count, String names);

  /// No description provided for @hr_pay_fix.
  ///
  /// In en, this message translates to:
  /// **'Fix attendance'**
  String get hr_pay_fix;

  /// No description provided for @hr_pay_export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get hr_pay_export;

  /// No description provided for @hr_pay_saved.
  ///
  /// In en, this message translates to:
  /// **'Exported {filename}'**
  String hr_pay_saved(String filename);

  /// No description provided for @hr_pay_boundary.
  ///
  /// In en, this message translates to:
  /// **'Bank account and salary details stay in your payroll software. This app sends hours, overtime and tips only.'**
  String get hr_pay_boundary;

  /// No description provided for @hr_set_title.
  ///
  /// In en, this message translates to:
  /// **'HR settings'**
  String get hr_set_title;

  /// No description provided for @hr_set_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get hr_set_breadcrumb;

  /// No description provided for @hr_set_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see HR settings on this device.'**
  String get hr_set_no_access;

  /// No description provided for @hr_set_view_only.
  ///
  /// In en, this message translates to:
  /// **'You can view these settings but not change them.'**
  String get hr_set_view_only;

  /// No description provided for @hr_set_saved.
  ///
  /// In en, this message translates to:
  /// **'HR settings saved'**
  String get hr_set_saved;

  /// No description provided for @hr_set_err_fix.
  ///
  /// In en, this message translates to:
  /// **'Fix the highlighted fields first.'**
  String get hr_set_err_fix;

  /// No description provided for @hr_set_roles_title.
  ///
  /// In en, this message translates to:
  /// **'Roles'**
  String get hr_set_roles_title;

  /// No description provided for @hr_set_roles_hint.
  ///
  /// In en, this message translates to:
  /// **'Points weigh the tips split. The minimum is how many people of that role must work each day before leave raises a clash.'**
  String get hr_set_roles_hint;

  /// No description provided for @hr_set_role_name.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get hr_set_role_name;

  /// No description provided for @hr_set_role_points.
  ///
  /// In en, this message translates to:
  /// **'Role points'**
  String get hr_set_role_points;

  /// No description provided for @hr_set_role_min.
  ///
  /// In en, this message translates to:
  /// **'Minimum per day'**
  String get hr_set_role_min;

  /// No description provided for @hr_set_role_add.
  ///
  /// In en, this message translates to:
  /// **'Add role'**
  String get hr_set_role_add;

  /// No description provided for @hr_set_leave_title.
  ///
  /// In en, this message translates to:
  /// **'Leave types'**
  String get hr_set_leave_title;

  /// No description provided for @hr_set_leave_name.
  ///
  /// In en, this message translates to:
  /// **'Leave type'**
  String get hr_set_leave_name;

  /// No description provided for @hr_set_leave_days.
  ///
  /// In en, this message translates to:
  /// **'Days a year'**
  String get hr_set_leave_days;

  /// No description provided for @hr_set_leave_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get hr_set_leave_paid;

  /// No description provided for @hr_set_leave_add.
  ///
  /// In en, this message translates to:
  /// **'Add leave type'**
  String get hr_set_leave_add;

  /// No description provided for @hr_set_year_start.
  ///
  /// In en, this message translates to:
  /// **'Leave year starts in'**
  String get hr_set_year_start;

  /// No description provided for @hr_set_att_title.
  ///
  /// In en, this message translates to:
  /// **'Attendance and overtime'**
  String get hr_set_att_title;

  /// No description provided for @hr_set_late.
  ///
  /// In en, this message translates to:
  /// **'Late after (min)'**
  String get hr_set_late;

  /// No description provided for @hr_set_late_hint.
  ///
  /// In en, this message translates to:
  /// **'A clock-in after this is shown as late.'**
  String get hr_set_late_hint;

  /// No description provided for @hr_set_absent.
  ///
  /// In en, this message translates to:
  /// **'Absent after (min)'**
  String get hr_set_absent;

  /// No description provided for @hr_set_absent_hint.
  ///
  /// In en, this message translates to:
  /// **'No clock-in by then raises an absent alert.'**
  String get hr_set_absent_hint;

  /// No description provided for @hr_set_daily_ot.
  ///
  /// In en, this message translates to:
  /// **'Daily overtime after (hours)'**
  String get hr_set_daily_ot;

  /// No description provided for @hr_set_daily_ot_hint.
  ///
  /// In en, this message translates to:
  /// **'Worked time beyond this in a day is overtime.'**
  String get hr_set_daily_ot_hint;

  /// No description provided for @hr_set_weekly_ot.
  ///
  /// In en, this message translates to:
  /// **'Weekly overtime after (hours)'**
  String get hr_set_weekly_ot;

  /// No description provided for @hr_set_weekly_ot_hint.
  ///
  /// In en, this message translates to:
  /// **'Counted as the greater of daily and weekly, never both.'**
  String get hr_set_weekly_ot_hint;

  /// No description provided for @hr_set_tips_title.
  ///
  /// In en, this message translates to:
  /// **'Tips and service charge'**
  String get hr_set_tips_title;

  /// No description provided for @hr_set_house.
  ///
  /// In en, this message translates to:
  /// **'House keeps (% of service charge)'**
  String get hr_set_house;

  /// No description provided for @hr_set_house_hint.
  ///
  /// In en, this message translates to:
  /// **'The rest of the service charge joins the tips pool.'**
  String get hr_set_house_hint;

  /// No description provided for @hr_set_cash_tips.
  ///
  /// In en, this message translates to:
  /// **'Include cash tips'**
  String get hr_set_cash_tips;

  /// No description provided for @hr_set_cash_tips_hint.
  ///
  /// In en, this message translates to:
  /// **'Cash tips recorded on payments join the pool.'**
  String get hr_set_cash_tips_hint;

  /// No description provided for @hr_set_publish_title.
  ///
  /// In en, this message translates to:
  /// **'Publishing'**
  String get hr_set_publish_title;

  /// No description provided for @hr_set_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'Send the roster on WhatsApp'**
  String get hr_set_whatsapp;

  /// No description provided for @hr_set_whatsapp_hint.
  ///
  /// In en, this message translates to:
  /// **'Only people with WhatsApp consent and a number get a message.'**
  String get hr_set_whatsapp_hint;

  /// No description provided for @hr_err_tip_empty.
  ///
  /// In en, this message translates to:
  /// **'There is nothing in the pool this week to pay out.'**
  String get hr_err_tip_empty;

  /// No description provided for @hr_err_adjustment_too_low.
  ///
  /// In en, this message translates to:
  /// **'This adjustment would take the person’s amount below zero.'**
  String get hr_err_adjustment_too_low;

  /// No description provided for @hr_err_pin_ambiguous.
  ///
  /// In en, this message translates to:
  /// **'More than one person has this PIN. Ask them to clock in from their own sign-in.'**
  String get hr_err_pin_ambiguous;

  /// No description provided for @hr_me_title.
  ///
  /// In en, this message translates to:
  /// **'My shifts'**
  String get hr_me_title;

  /// No description provided for @hr_me_greeting.
  ///
  /// In en, this message translates to:
  /// **'Hi {name}'**
  String hr_me_greeting(String name);

  /// No description provided for @hr_me_today_at.
  ///
  /// In en, this message translates to:
  /// **'Today · {station}'**
  String hr_me_today_at(String station);

  /// No description provided for @hr_me_today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get hr_me_today;

  /// No description provided for @hr_me_no_shift_today.
  ///
  /// In en, this message translates to:
  /// **'No shift today'**
  String get hr_me_no_shift_today;

  /// No description provided for @hr_me_off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get hr_me_off;

  /// No description provided for @hr_me_status_scheduled.
  ///
  /// In en, this message translates to:
  /// **'Not clocked in yet'**
  String get hr_me_status_scheduled;

  /// No description provided for @hr_me_status_clocked_in.
  ///
  /// In en, this message translates to:
  /// **'Clocked in {time} · on time'**
  String hr_me_status_clocked_in(String time);

  /// No description provided for @hr_me_status_clocked_in_late.
  ///
  /// In en, this message translates to:
  /// **'Clocked in {time} · late {minutes} min'**
  String hr_me_status_clocked_in_late(String time, int minutes);

  /// No description provided for @hr_me_status_on_break.
  ///
  /// In en, this message translates to:
  /// **'On break'**
  String get hr_me_status_on_break;

  /// No description provided for @hr_me_status_waiting_late.
  ///
  /// In en, this message translates to:
  /// **'Late {minutes} min · not clocked in'**
  String hr_me_status_waiting_late(int minutes);

  /// No description provided for @hr_me_status_absent.
  ///
  /// In en, this message translates to:
  /// **'Marked absent'**
  String get hr_me_status_absent;

  /// No description provided for @hr_me_status_done.
  ///
  /// In en, this message translates to:
  /// **'Shift done · clocked out'**
  String get hr_me_status_done;

  /// No description provided for @hr_me_status_missing_out.
  ///
  /// In en, this message translates to:
  /// **'Clock-out missing'**
  String get hr_me_status_missing_out;

  /// No description provided for @hr_me_status_on_leave.
  ///
  /// In en, this message translates to:
  /// **'On leave'**
  String get hr_me_status_on_leave;

  /// No description provided for @hr_me_clock_button.
  ///
  /// In en, this message translates to:
  /// **'Clock in / out'**
  String get hr_me_clock_button;

  /// No description provided for @hr_me_upcoming.
  ///
  /// In en, this message translates to:
  /// **'Next shifts'**
  String get hr_me_upcoming;

  /// No description provided for @hr_me_upcoming_empty.
  ///
  /// In en, this message translates to:
  /// **'No shifts in the next two weeks'**
  String get hr_me_upcoming_empty;

  /// No description provided for @hr_me_day_shift.
  ///
  /// In en, this message translates to:
  /// **'{day} · {shift}'**
  String hr_me_day_shift(String day, String shift);

  /// No description provided for @hr_me_wd_1.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get hr_me_wd_1;

  /// No description provided for @hr_me_wd_2.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get hr_me_wd_2;

  /// No description provided for @hr_me_wd_3.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get hr_me_wd_3;

  /// No description provided for @hr_me_wd_4.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get hr_me_wd_4;

  /// No description provided for @hr_me_wd_5.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get hr_me_wd_5;

  /// No description provided for @hr_me_wd_6.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get hr_me_wd_6;

  /// No description provided for @hr_me_wd_7.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get hr_me_wd_7;

  /// No description provided for @hr_me_swap_requested.
  ///
  /// In en, this message translates to:
  /// **'Swap requested'**
  String get hr_me_swap_requested;

  /// No description provided for @hr_me_swap_accepted.
  ///
  /// In en, this message translates to:
  /// **'Swap accepted · manager to approve'**
  String get hr_me_swap_accepted;

  /// No description provided for @hr_me_time_range.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String hr_me_time_range(String start, String end);

  /// No description provided for @hr_me_tips_title.
  ///
  /// In en, this message translates to:
  /// **'Tips this week'**
  String get hr_me_tips_title;

  /// No description provided for @hr_me_tips_note.
  ///
  /// In en, this message translates to:
  /// **'Added to payroll once the week is locked'**
  String get hr_me_tips_note;

  /// No description provided for @hr_me_leave_title.
  ///
  /// In en, this message translates to:
  /// **'Leave balance'**
  String get hr_me_leave_title;

  /// No description provided for @hr_me_days_one.
  ///
  /// In en, this message translates to:
  /// **'1 day'**
  String get hr_me_days_one;

  /// No description provided for @hr_me_days_other.
  ///
  /// In en, this message translates to:
  /// **'{days} days'**
  String hr_me_days_other(String days);

  /// No description provided for @hr_me_leave_row.
  ///
  /// In en, this message translates to:
  /// **'{type} · {days}'**
  String hr_me_leave_row(String type, String days);

  /// No description provided for @hr_me_leave_pending_title.
  ///
  /// In en, this message translates to:
  /// **'Pending requests'**
  String get hr_me_leave_pending_title;

  /// No description provided for @hr_me_leave_pending_row.
  ///
  /// In en, this message translates to:
  /// **'{type} · {from} to {to} · {days}'**
  String hr_me_leave_pending_row(
      String type, String from, String to, String days);

  /// No description provided for @hr_me_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get hr_me_cancel;

  /// No description provided for @hr_me_cancelled_toast.
  ///
  /// In en, this message translates to:
  /// **'Leave request cancelled'**
  String get hr_me_cancelled_toast;

  /// No description provided for @hr_me_request_leave.
  ///
  /// In en, this message translates to:
  /// **'Request leave'**
  String get hr_me_request_leave;

  /// No description provided for @hr_me_swap_shift.
  ///
  /// In en, this message translates to:
  /// **'Swap a shift'**
  String get hr_me_swap_shift;

  /// No description provided for @hr_me_incoming_title.
  ///
  /// In en, this message translates to:
  /// **'Swap offers for you'**
  String get hr_me_incoming_title;

  /// No description provided for @hr_me_incoming_row.
  ///
  /// In en, this message translates to:
  /// **'{name} offers {shift}'**
  String hr_me_incoming_row(String name, String shift);

  /// No description provided for @hr_me_incoming_note.
  ///
  /// In en, this message translates to:
  /// **'“{note}”'**
  String hr_me_incoming_note(String note);

  /// No description provided for @hr_me_accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get hr_me_accept;

  /// No description provided for @hr_me_decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get hr_me_decline;

  /// No description provided for @hr_me_accepted_toast.
  ///
  /// In en, this message translates to:
  /// **'Accepted. Your manager approves the swap next.'**
  String get hr_me_accepted_toast;

  /// No description provided for @hr_me_declined_toast.
  ///
  /// In en, this message translates to:
  /// **'Offer declined'**
  String get hr_me_declined_toast;

  /// No description provided for @hr_me_no_profile_title.
  ///
  /// In en, this message translates to:
  /// **'No staff profile'**
  String get hr_me_no_profile_title;

  /// No description provided for @hr_me_no_profile_body.
  ///
  /// In en, this message translates to:
  /// **'You aren\'t set up as staff at this outlet. Ask your manager to add you.'**
  String get hr_me_no_profile_body;

  /// No description provided for @hr_me_load_error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your shifts'**
  String get hr_me_load_error;

  /// No description provided for @hr_me_leave_sheet_title.
  ///
  /// In en, this message translates to:
  /// **'Request leave'**
  String get hr_me_leave_sheet_title;

  /// No description provided for @hr_me_leave_type.
  ///
  /// In en, this message translates to:
  /// **'Leave type'**
  String get hr_me_leave_type;

  /// No description provided for @hr_me_leave_from.
  ///
  /// In en, this message translates to:
  /// **'First day (YYYY-MM-DD)'**
  String get hr_me_leave_from;

  /// No description provided for @hr_me_leave_to.
  ///
  /// In en, this message translates to:
  /// **'Last day (YYYY-MM-DD)'**
  String get hr_me_leave_to;

  /// No description provided for @hr_me_leave_to_hint.
  ///
  /// In en, this message translates to:
  /// **'Same day if empty'**
  String get hr_me_leave_to_hint;

  /// No description provided for @hr_me_leave_pick_date.
  ///
  /// In en, this message translates to:
  /// **'Pick a date'**
  String get hr_me_leave_pick_date;

  /// No description provided for @hr_me_leave_half.
  ///
  /// In en, this message translates to:
  /// **'Half day'**
  String get hr_me_leave_half;

  /// No description provided for @hr_me_leave_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get hr_me_leave_reason;

  /// No description provided for @hr_me_leave_balance_line.
  ///
  /// In en, this message translates to:
  /// **'Balance: {days}'**
  String hr_me_leave_balance_line(String days);

  /// No description provided for @hr_me_leave_calc.
  ///
  /// In en, this message translates to:
  /// **'This request: {request} · {left} left'**
  String hr_me_leave_calc(String request, String left);

  /// No description provided for @hr_me_leave_send.
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get hr_me_leave_send;

  /// No description provided for @hr_me_leave_sent.
  ///
  /// In en, this message translates to:
  /// **'Leave request sent'**
  String get hr_me_leave_sent;

  /// No description provided for @hr_me_leave_err_type.
  ///
  /// In en, this message translates to:
  /// **'Pick a leave type'**
  String get hr_me_leave_err_type;

  /// No description provided for @hr_me_leave_err_from.
  ///
  /// In en, this message translates to:
  /// **'Enter the first day'**
  String get hr_me_leave_err_from;

  /// No description provided for @hr_me_leave_err_date.
  ///
  /// In en, this message translates to:
  /// **'Use a real date like 2026-11-30'**
  String get hr_me_leave_err_date;

  /// No description provided for @hr_me_leave_err_range.
  ///
  /// In en, this message translates to:
  /// **'The last day is before the first day'**
  String get hr_me_leave_err_range;

  /// No description provided for @hr_me_leave_err_half.
  ///
  /// In en, this message translates to:
  /// **'A half day is a single day'**
  String get hr_me_leave_err_half;

  /// No description provided for @hr_me_leave_err_balance.
  ///
  /// In en, this message translates to:
  /// **'Not enough balance. You have {days}.'**
  String hr_me_leave_err_balance(String days);

  /// No description provided for @hr_me_err_insufficient.
  ///
  /// In en, this message translates to:
  /// **'Not enough leave balance for this request.'**
  String get hr_me_err_insufficient;

  /// No description provided for @hr_me_err_overlap.
  ///
  /// In en, this message translates to:
  /// **'You already have leave on some of these days.'**
  String get hr_me_err_overlap;

  /// No description provided for @hr_me_swap_sheet_title.
  ///
  /// In en, this message translates to:
  /// **'Swap a shift'**
  String get hr_me_swap_sheet_title;

  /// No description provided for @hr_me_swap_pick_shift.
  ///
  /// In en, this message translates to:
  /// **'Which shift?'**
  String get hr_me_swap_pick_shift;

  /// No description provided for @hr_me_swap_pick_colleague.
  ///
  /// In en, this message translates to:
  /// **'Offer it to'**
  String get hr_me_swap_pick_colleague;

  /// No description provided for @hr_me_swap_note.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get hr_me_swap_note;

  /// No description provided for @hr_me_swap_send.
  ///
  /// In en, this message translates to:
  /// **'Send offer'**
  String get hr_me_swap_send;

  /// No description provided for @hr_me_swap_sent.
  ///
  /// In en, this message translates to:
  /// **'Offer sent to {name}'**
  String hr_me_swap_sent(String name);

  /// No description provided for @hr_me_swap_no_shifts.
  ///
  /// In en, this message translates to:
  /// **'You have no upcoming shifts to swap'**
  String get hr_me_swap_no_shifts;

  /// No description provided for @hr_me_swap_err_shift.
  ///
  /// In en, this message translates to:
  /// **'Choose a shift'**
  String get hr_me_swap_err_shift;

  /// No description provided for @hr_me_swap_err_colleague.
  ///
  /// In en, this message translates to:
  /// **'Choose a colleague'**
  String get hr_me_swap_err_colleague;

  /// No description provided for @hr_me_clock_title.
  ///
  /// In en, this message translates to:
  /// **'Clock in / out'**
  String get hr_me_clock_title;

  /// No description provided for @hr_me_clock_for_me.
  ///
  /// In en, this message translates to:
  /// **'For me'**
  String get hr_me_clock_for_me;

  /// No description provided for @hr_me_clock_for_other.
  ///
  /// In en, this message translates to:
  /// **'Someone else (PIN)'**
  String get hr_me_clock_for_other;

  /// No description provided for @hr_me_clock_state_notin.
  ///
  /// In en, this message translates to:
  /// **'You\'re not clocked in'**
  String get hr_me_clock_state_notin;

  /// No description provided for @hr_me_clock_state_in.
  ///
  /// In en, this message translates to:
  /// **'Clocked in since {time}'**
  String hr_me_clock_state_in(String time);

  /// No description provided for @hr_me_clock_state_break.
  ///
  /// In en, this message translates to:
  /// **'You are on a break'**
  String get hr_me_clock_state_break;

  /// No description provided for @hr_me_clock_pin_prompt.
  ///
  /// In en, this message translates to:
  /// **'Choose what to do, then enter the 4-digit PIN'**
  String get hr_me_clock_pin_prompt;

  /// No description provided for @hr_me_clock_pick_first.
  ///
  /// In en, this message translates to:
  /// **'Choose an action first'**
  String get hr_me_clock_pick_first;

  /// No description provided for @hr_me_clock_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get hr_me_clock_close;

  /// No description provided for @hr_me_action_in.
  ///
  /// In en, this message translates to:
  /// **'Clock in'**
  String get hr_me_action_in;

  /// No description provided for @hr_me_action_break_start.
  ///
  /// In en, this message translates to:
  /// **'Start break'**
  String get hr_me_action_break_start;

  /// No description provided for @hr_me_action_break_end.
  ///
  /// In en, this message translates to:
  /// **'End break'**
  String get hr_me_action_break_end;

  /// No description provided for @hr_me_action_out.
  ///
  /// In en, this message translates to:
  /// **'Clock out'**
  String get hr_me_action_out;

  /// No description provided for @hr_me_toast_in_ok.
  ///
  /// In en, this message translates to:
  /// **'{name} clocked in · On time'**
  String hr_me_toast_in_ok(String name);

  /// No description provided for @hr_me_toast_in_late.
  ///
  /// In en, this message translates to:
  /// **'{name} clocked in · Late {minutes} min'**
  String hr_me_toast_in_late(String name, int minutes);

  /// No description provided for @hr_me_toast_break_start.
  ///
  /// In en, this message translates to:
  /// **'{name} is on a break'**
  String hr_me_toast_break_start(String name);

  /// No description provided for @hr_me_toast_break_end.
  ///
  /// In en, this message translates to:
  /// **'{name} is back from the break'**
  String hr_me_toast_break_end(String name);

  /// No description provided for @hr_me_toast_out.
  ///
  /// In en, this message translates to:
  /// **'{name} clocked out · Worked {worked}'**
  String hr_me_toast_out(String name, String worked);

  /// No description provided for @hr_me_worked_hm.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} m'**
  String hr_me_worked_hm(int hours, int minutes);

  /// No description provided for @hr_me_worked_m.
  ///
  /// In en, this message translates to:
  /// **'{minutes} m'**
  String hr_me_worked_m(int minutes);

  /// No description provided for @hr_me_err_sequence.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t possible right now. The order is clock in, breaks, clock out.'**
  String get hr_me_err_sequence;

  /// No description provided for @hr_me_err_pin_invalid.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN.'**
  String get hr_me_err_pin_invalid;

  /// No description provided for @hr_me_err_pin_attempts.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Wrong PIN. 1 attempt left.} other{Wrong PIN. {count} attempts left.}}'**
  String hr_me_err_pin_attempts(int count);

  /// No description provided for @hr_me_err_pin_locked.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong PINs. Try again in {minutes} min.'**
  String hr_me_err_pin_locked(int minutes);

  /// No description provided for @hr_me_err_pin_locked_plain.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong PINs. Try again later.'**
  String get hr_me_err_pin_locked_plain;

  /// No description provided for @hr_me_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check your connection.'**
  String get hr_me_err_network;

  /// No description provided for @hr_me_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You can\'t do that.'**
  String get hr_me_err_forbidden;

  /// No description provided for @hr_me_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get hr_me_err_generic;

  /// No description provided for @hr_me_clock_ambiguous.
  ///
  /// In en, this message translates to:
  /// **'This PIN belongs to more than one person — pick your name'**
  String get hr_me_clock_ambiguous;

  /// No description provided for @hr_me_clock_ambiguous_back.
  ///
  /// In en, this message translates to:
  /// **'Use a different PIN'**
  String get hr_me_clock_ambiguous_back;

  /// No description provided for @mo_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get mo_cancel;

  /// No description provided for @mo_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get mo_save;

  /// No description provided for @mo_outlets_title.
  ///
  /// In en, this message translates to:
  /// **'Outlets'**
  String get mo_outlets_title;

  /// No description provided for @mo_outlets_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get mo_outlets_breadcrumb;

  /// No description provided for @mo_outlets_new.
  ///
  /// In en, this message translates to:
  /// **'New outlet'**
  String get mo_outlets_new;

  /// No description provided for @mo_outlets_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get mo_outlets_edit;

  /// No description provided for @mo_outlets_empty_title.
  ///
  /// In en, this message translates to:
  /// **'No outlets yet'**
  String get mo_outlets_empty_title;

  /// No description provided for @mo_outlets_empty_message.
  ///
  /// In en, this message translates to:
  /// **'Add your first outlet to assign staff and devices to it.'**
  String get mo_outlets_empty_message;

  /// No description provided for @mo_outlets_created.
  ///
  /// In en, this message translates to:
  /// **'{name} created.'**
  String mo_outlets_created(String name);

  /// No description provided for @mo_outlets_saved.
  ///
  /// In en, this message translates to:
  /// **'Outlet saved.'**
  String get mo_outlets_saved;

  /// No description provided for @mo_outlet_kind_outlet.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get mo_outlet_kind_outlet;

  /// No description provided for @mo_outlet_kind_ck.
  ///
  /// In en, this message translates to:
  /// **'Central kitchen'**
  String get mo_outlet_kind_ck;

  /// No description provided for @mo_outlet_company.
  ///
  /// In en, this message translates to:
  /// **'Company-owned'**
  String get mo_outlet_company;

  /// No description provided for @mo_outlet_franchise.
  ///
  /// In en, this message translates to:
  /// **'Franchise'**
  String get mo_outlet_franchise;

  /// No description provided for @mo_outlet_inactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get mo_outlet_inactive;

  /// No description provided for @mo_outlet_no_gstin.
  ///
  /// In en, this message translates to:
  /// **'No GSTIN'**
  String get mo_outlet_no_gstin;

  /// No description provided for @mo_outlet_gstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN {gstin} · state {state}'**
  String mo_outlet_gstin(String gstin, String state);

  /// No description provided for @mo_outlet_invoice_prefix.
  ///
  /// In en, this message translates to:
  /// **'Invoice prefix {prefix}'**
  String mo_outlet_invoice_prefix(String prefix);

  /// No description provided for @mo_outlet_counts.
  ///
  /// In en, this message translates to:
  /// **'{users} users · {tables} tables · {devices} devices'**
  String mo_outlet_counts(int users, int tables, int devices);

  /// No description provided for @mo_fr_terms_title.
  ///
  /// In en, this message translates to:
  /// **'Franchise terms'**
  String get mo_fr_terms_title;

  /// No description provided for @mo_fr_terms.
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get mo_fr_terms;

  /// No description provided for @mo_fr_terms_value.
  ///
  /// In en, this message translates to:
  /// **'Royalty {royalty}% · marketing {marketing}% · supply markup {markup}%'**
  String mo_fr_terms_value(String royalty, String marketing, String markup);

  /// No description provided for @mo_fr_since.
  ///
  /// In en, this message translates to:
  /// **'Since {date}'**
  String mo_fr_since(String date);

  /// No description provided for @mo_fr_franchisee.
  ///
  /// In en, this message translates to:
  /// **'Franchisee (legal name)'**
  String get mo_fr_franchisee;

  /// No description provided for @mo_fr_contact.
  ///
  /// In en, this message translates to:
  /// **'Contact person'**
  String get mo_fr_contact;

  /// No description provided for @mo_fr_phone.
  ///
  /// In en, this message translates to:
  /// **'Contact phone'**
  String get mo_fr_phone;

  /// No description provided for @mo_fr_email.
  ///
  /// In en, this message translates to:
  /// **'Contact email'**
  String get mo_fr_email;

  /// No description provided for @mo_fr_start.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get mo_fr_start;

  /// No description provided for @mo_fr_royalty.
  ///
  /// In en, this message translates to:
  /// **'Royalty (% of net sales)'**
  String get mo_fr_royalty;

  /// No description provided for @mo_fr_marketing.
  ///
  /// In en, this message translates to:
  /// **'Marketing fee (% of net sales)'**
  String get mo_fr_marketing;

  /// No description provided for @mo_fr_markup.
  ///
  /// In en, this message translates to:
  /// **'Supply markup (%)'**
  String get mo_fr_markup;

  /// No description provided for @mo_fr_markup_help.
  ///
  /// In en, this message translates to:
  /// **'Added to cost when this outlet is supplied from the central kitchen.'**
  String get mo_fr_markup_help;

  /// No description provided for @mo_form_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get mo_form_name;

  /// No description provided for @mo_form_code.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get mo_form_code;

  /// No description provided for @mo_form_code_help.
  ///
  /// In en, this message translates to:
  /// **'Short code shown on bills, for example ROOF'**
  String get mo_form_code_help;

  /// No description provided for @mo_form_prefix.
  ///
  /// In en, this message translates to:
  /// **'Invoice prefix'**
  String get mo_form_prefix;

  /// No description provided for @mo_form_prefix_help.
  ///
  /// In en, this message translates to:
  /// **'Capital letters and digits, up to 8. Each prefix has its own bill series.'**
  String get mo_form_prefix_help;

  /// No description provided for @mo_form_address.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get mo_form_address;

  /// No description provided for @mo_form_timezone.
  ///
  /// In en, this message translates to:
  /// **'Timezone'**
  String get mo_form_timezone;

  /// No description provided for @mo_form_legal_name.
  ///
  /// In en, this message translates to:
  /// **'Legal name'**
  String get mo_form_legal_name;

  /// No description provided for @mo_form_legal_help.
  ///
  /// In en, this message translates to:
  /// **'Printed on invoices. Leave empty to use the business name.'**
  String get mo_form_legal_help;

  /// No description provided for @mo_form_gstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get mo_form_gstin;

  /// No description provided for @mo_form_state_code.
  ///
  /// In en, this message translates to:
  /// **'GST state code'**
  String get mo_form_state_code;

  /// No description provided for @mo_form_state_help.
  ///
  /// In en, this message translates to:
  /// **'Two digits, for example 33. Taken from the GSTIN when empty.'**
  String get mo_form_state_help;

  /// No description provided for @mo_form_phone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get mo_form_phone;

  /// No description provided for @mo_form_kind.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get mo_form_kind;

  /// No description provided for @mo_form_kind_outlet_help.
  ///
  /// In en, this message translates to:
  /// **'Sells to guests.'**
  String get mo_form_kind_outlet_help;

  /// No description provided for @mo_form_kind_ck_help.
  ///
  /// In en, this message translates to:
  /// **'Produces and supplies other outlets. It does not sell over the POS.'**
  String get mo_form_kind_ck_help;

  /// No description provided for @mo_form_ownership.
  ///
  /// In en, this message translates to:
  /// **'Ownership'**
  String get mo_form_ownership;

  /// No description provided for @mo_form_own_company_help.
  ///
  /// In en, this message translates to:
  /// **'Owned by the company. Its sales and books are part of the company\'s.'**
  String get mo_form_own_company_help;

  /// No description provided for @mo_form_own_franchise_help.
  ///
  /// In en, this message translates to:
  /// **'Run by a franchisee under an agreement. It keeps its own books and cannot open head office.'**
  String get mo_form_own_franchise_help;

  /// No description provided for @mo_form_active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get mo_form_active;

  /// No description provided for @mo_form_active_help.
  ///
  /// In en, this message translates to:
  /// **'Inactive outlets stop taking orders.'**
  String get mo_form_active_help;

  /// No description provided for @mo_form_err_name.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get mo_form_err_name;

  /// No description provided for @mo_form_err_code.
  ///
  /// In en, this message translates to:
  /// **'2 to 10 letters, digits or dashes'**
  String get mo_form_err_code;

  /// No description provided for @mo_form_err_prefix.
  ///
  /// In en, this message translates to:
  /// **'1 to 8 capital letters or digits'**
  String get mo_form_err_prefix;

  /// No description provided for @mo_form_err_gstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN must be 15 characters, for example 33AAAAA0000A1Z5'**
  String get mo_form_err_gstin;

  /// No description provided for @mo_form_err_state.
  ///
  /// In en, this message translates to:
  /// **'Two digits'**
  String get mo_form_err_state;

  /// No description provided for @mo_form_err_franchisee.
  ///
  /// In en, this message translates to:
  /// **'Enter the franchisee\'s name'**
  String get mo_form_err_franchisee;

  /// No description provided for @mo_form_err_percent.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid percentage'**
  String get mo_form_err_percent;

  /// No description provided for @mo_form_err_date.
  ///
  /// In en, this message translates to:
  /// **'Use the date format YYYY-MM-DD'**
  String get mo_form_err_date;

  /// No description provided for @mo_wiz_title.
  ///
  /// In en, this message translates to:
  /// **'New outlet'**
  String get mo_wiz_title;

  /// No description provided for @mo_wiz_step_of.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}: {label}'**
  String mo_wiz_step_of(int step, int total, String label);

  /// No description provided for @mo_wiz_step_details.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get mo_wiz_step_details;

  /// No description provided for @mo_wiz_step_type.
  ///
  /// In en, this message translates to:
  /// **'Type and ownership'**
  String get mo_wiz_step_type;

  /// No description provided for @mo_wiz_step_franchise.
  ///
  /// In en, this message translates to:
  /// **'Franchise terms'**
  String get mo_wiz_step_franchise;

  /// No description provided for @mo_wiz_step_copy.
  ///
  /// In en, this message translates to:
  /// **'Copy setup'**
  String get mo_wiz_step_copy;

  /// No description provided for @mo_wiz_step_review.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get mo_wiz_step_review;

  /// No description provided for @mo_wiz_back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get mo_wiz_back;

  /// No description provided for @mo_wiz_next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get mo_wiz_next;

  /// No description provided for @mo_wiz_create.
  ///
  /// In en, this message translates to:
  /// **'Create outlet'**
  String get mo_wiz_create;

  /// No description provided for @mo_wiz_copy_intro.
  ///
  /// In en, this message translates to:
  /// **'Start from an existing outlet\'s setup. Devices, users, stock, orders and journals are never copied.'**
  String get mo_wiz_copy_intro;

  /// No description provided for @mo_wiz_copy_from.
  ///
  /// In en, this message translates to:
  /// **'Copy setup from'**
  String get mo_wiz_copy_from;

  /// No description provided for @mo_wiz_copy_none.
  ///
  /// In en, this message translates to:
  /// **'Don\'t copy anything'**
  String get mo_wiz_copy_none;

  /// No description provided for @mo_wiz_copy_never.
  ///
  /// In en, this message translates to:
  /// **'Choose what to copy. You can change everything afterwards.'**
  String get mo_wiz_copy_never;

  /// No description provided for @mo_wiz_review_copy.
  ///
  /// In en, this message translates to:
  /// **'From {outlet}: {count} parts'**
  String mo_wiz_review_copy(String outlet, int count);

  /// No description provided for @mo_wiz_copied.
  ///
  /// In en, this message translates to:
  /// **'Copied: {parts}'**
  String mo_wiz_copied(String parts);

  /// No description provided for @mo_part_settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get mo_part_settings;

  /// No description provided for @mo_part_tax.
  ///
  /// In en, this message translates to:
  /// **'Tax'**
  String get mo_part_tax;

  /// No description provided for @mo_part_floor.
  ///
  /// In en, this message translates to:
  /// **'Floor (areas and tables)'**
  String get mo_part_floor;

  /// No description provided for @mo_part_printers.
  ///
  /// In en, this message translates to:
  /// **'Printers and routing'**
  String get mo_part_printers;

  /// No description provided for @mo_part_stock_locations.
  ///
  /// In en, this message translates to:
  /// **'Stock locations'**
  String get mo_part_stock_locations;

  /// No description provided for @mo_part_menu.
  ///
  /// In en, this message translates to:
  /// **'Menu prices and availability'**
  String get mo_part_menu;

  /// No description provided for @mo_part_price_rules.
  ///
  /// In en, this message translates to:
  /// **'Price rules'**
  String get mo_part_price_rules;

  /// No description provided for @mo_part_hr_config.
  ///
  /// In en, this message translates to:
  /// **'HR settings'**
  String get mo_part_hr_config;

  /// No description provided for @mo_part_stations.
  ///
  /// In en, this message translates to:
  /// **'Stations'**
  String get mo_part_stations;

  /// No description provided for @mo_part_shift_templates.
  ///
  /// In en, this message translates to:
  /// **'Shift templates'**
  String get mo_part_shift_templates;

  /// No description provided for @mo_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String mo_edit_title(String name);

  /// No description provided for @mo_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get mo_err_generic;

  /// No description provided for @mo_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check your connection.'**
  String get mo_err_network;

  /// No description provided for @mo_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You can\'t do that.'**
  String get mo_err_forbidden;

  /// No description provided for @mo_err_franchise_scope.
  ///
  /// In en, this message translates to:
  /// **'Signed in at a franchise outlet, you can only work on that outlet.'**
  String get mo_err_franchise_scope;

  /// No description provided for @mo_err_outlet_scope.
  ///
  /// In en, this message translates to:
  /// **'You can\'t see one of these outlets.'**
  String get mo_err_outlet_scope;

  /// No description provided for @mo_err_ownership_locked.
  ///
  /// In en, this message translates to:
  /// **'Ownership can\'t change once the outlet has journal entries.'**
  String get mo_err_ownership_locked;

  /// No description provided for @mo_err_prefix_taken.
  ///
  /// In en, this message translates to:
  /// **'Another outlet already uses this invoice prefix.'**
  String get mo_err_prefix_taken;

  /// No description provided for @mo_err_gstin_invalid.
  ///
  /// In en, this message translates to:
  /// **'That GSTIN isn\'t valid.'**
  String get mo_err_gstin_invalid;

  /// No description provided for @mo_err_franchise_terms.
  ///
  /// In en, this message translates to:
  /// **'Franchise terms are required for a franchise outlet.'**
  String get mo_err_franchise_terms;

  /// No description provided for @mo_err_approval_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You can\'t decide this request at that outlet.'**
  String get mo_err_approval_forbidden;

  /// No description provided for @mo_err_approval_not_pending.
  ///
  /// In en, this message translates to:
  /// **'This request has already been decided.'**
  String get mo_err_approval_not_pending;

  /// No description provided for @mo_err_approval_not_found.
  ///
  /// In en, this message translates to:
  /// **'This request no longer exists.'**
  String get mo_err_approval_not_found;

  /// No description provided for @mo_wiz_copied_floor.
  ///
  /// In en, this message translates to:
  /// **'{areas} areas, {tables} tables'**
  String mo_wiz_copied_floor(int areas, int tables);

  /// No description provided for @mo_err_bad_input.
  ///
  /// In en, this message translates to:
  /// **'Check the dates, percentages and state code, then try again.'**
  String get mo_err_bad_input;

  /// No description provided for @mo_op_tab.
  ///
  /// In en, this message translates to:
  /// **'Outlet prices'**
  String get mo_op_tab;

  /// No description provided for @mo_op_title.
  ///
  /// In en, this message translates to:
  /// **'Outlet prices'**
  String get mo_op_title;

  /// No description provided for @mo_op_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get mo_op_breadcrumb;

  /// No description provided for @mo_op_adjust.
  ///
  /// In en, this message translates to:
  /// **'Adjust prices'**
  String get mo_op_adjust;

  /// No description provided for @mo_op_search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get mo_op_search;

  /// No description provided for @mo_op_search_hint.
  ///
  /// In en, this message translates to:
  /// **'Product name'**
  String get mo_op_search_hint;

  /// No description provided for @mo_op_category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get mo_op_category;

  /// No description provided for @mo_op_category_all.
  ///
  /// In en, this message translates to:
  /// **'All categories'**
  String get mo_op_category_all;

  /// No description provided for @mo_op_col_product.
  ///
  /// In en, this message translates to:
  /// **'Product'**
  String get mo_op_col_product;

  /// No description provided for @mo_op_combos.
  ///
  /// In en, this message translates to:
  /// **'Combos'**
  String get mo_op_combos;

  /// No description provided for @mo_op_variants.
  ///
  /// In en, this message translates to:
  /// **'Show sizes'**
  String get mo_op_variants;

  /// No description provided for @mo_op_base.
  ///
  /// In en, this message translates to:
  /// **'Base {price}'**
  String mo_op_base(String price);

  /// No description provided for @mo_op_is86.
  ///
  /// In en, this message translates to:
  /// **'86\'d at this outlet'**
  String get mo_op_is86;

  /// No description provided for @mo_op_listed.
  ///
  /// In en, this message translates to:
  /// **'Listed. Tap to hide it at this outlet.'**
  String get mo_op_listed;

  /// No description provided for @mo_op_not_listed.
  ///
  /// In en, this message translates to:
  /// **'Not listed. Tap to list it.'**
  String get mo_op_not_listed;

  /// No description provided for @mo_op_apply_edit.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get mo_op_apply_edit;

  /// No description provided for @mo_op_invalid_price.
  ///
  /// In en, this message translates to:
  /// **'Enter a price'**
  String get mo_op_invalid_price;

  /// No description provided for @mo_op_pending.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 pending change} other{{count} pending changes}}'**
  String mo_op_pending(int count);

  /// No description provided for @mo_op_discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get mo_op_discard;

  /// No description provided for @mo_op_saved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Saved 1 change} other{Saved {count} changes}}'**
  String mo_op_saved(int count);

  /// No description provided for @mo_op_adjusted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Adjusted 1 price} other{Adjusted {count} prices}}'**
  String mo_op_adjusted(int count);

  /// No description provided for @mo_op_empty_title.
  ///
  /// In en, this message translates to:
  /// **'Nothing to price yet'**
  String get mo_op_empty_title;

  /// No description provided for @mo_op_empty_message.
  ///
  /// In en, this message translates to:
  /// **'Add products to the menu first.'**
  String get mo_op_empty_message;

  /// No description provided for @mo_op_no_match.
  ///
  /// In en, this message translates to:
  /// **'No product matches'**
  String get mo_op_no_match;

  /// No description provided for @mo_op_pick_outlet.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get mo_op_pick_outlet;

  /// No description provided for @mo_adj_title.
  ///
  /// In en, this message translates to:
  /// **'Adjust prices'**
  String get mo_adj_title;

  /// No description provided for @mo_adj_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Change prices for one outlet. Percent changes start from the base price.'**
  String get mo_adj_subtitle;

  /// No description provided for @mo_adj_outlet.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get mo_adj_outlet;

  /// No description provided for @mo_adj_categories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get mo_adj_categories;

  /// No description provided for @mo_adj_mode_percent.
  ///
  /// In en, this message translates to:
  /// **'Change by percent'**
  String get mo_adj_mode_percent;

  /// No description provided for @mo_adj_mode_clear.
  ///
  /// In en, this message translates to:
  /// **'Back to base prices'**
  String get mo_adj_mode_clear;

  /// No description provided for @mo_adj_percent.
  ///
  /// In en, this message translates to:
  /// **'Percent'**
  String get mo_adj_percent;

  /// No description provided for @mo_adj_percent_help.
  ///
  /// In en, this message translates to:
  /// **'For example 10 for +10%, or -5 to reduce'**
  String get mo_adj_percent_help;

  /// No description provided for @mo_adj_rounding.
  ///
  /// In en, this message translates to:
  /// **'Round to'**
  String get mo_adj_rounding;

  /// No description provided for @mo_adj_round_none.
  ///
  /// In en, this message translates to:
  /// **'No rounding'**
  String get mo_adj_round_none;

  /// No description provided for @mo_adj_round_1.
  ///
  /// In en, this message translates to:
  /// **'Nearest ₹1'**
  String get mo_adj_round_1;

  /// No description provided for @mo_adj_round_5.
  ///
  /// In en, this message translates to:
  /// **'Nearest ₹5'**
  String get mo_adj_round_5;

  /// No description provided for @mo_adj_round_10.
  ///
  /// In en, this message translates to:
  /// **'Nearest ₹10'**
  String get mo_adj_round_10;

  /// No description provided for @mo_adj_preview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get mo_adj_preview;

  /// No description provided for @mo_adj_preview_title.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 price will change} other{{count} prices will change}}'**
  String mo_adj_preview_title(int count);

  /// No description provided for @mo_adj_preview_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing would change.'**
  String get mo_adj_preview_empty;

  /// No description provided for @mo_adj_apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get mo_adj_apply;

  /// No description provided for @mo_adj_to_base.
  ///
  /// In en, this message translates to:
  /// **'Base'**
  String get mo_adj_to_base;

  /// No description provided for @mo_adj_err_percent.
  ///
  /// In en, this message translates to:
  /// **'Enter a percentage between -100 and 1000'**
  String get mo_adj_err_percent;

  /// No description provided for @mo_adj_err_categories.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one category'**
  String get mo_adj_err_categories;

  /// No description provided for @mo_ho_title.
  ///
  /// In en, this message translates to:
  /// **'Head office'**
  String get mo_ho_title;

  /// No description provided for @mo_ho_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'All outlets'**
  String get mo_ho_breadcrumb;

  /// No description provided for @mo_ho_refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get mo_ho_refresh;

  /// No description provided for @mo_ho_export.
  ///
  /// In en, this message translates to:
  /// **'Export to Excel'**
  String get mo_ho_export;

  /// No description provided for @mo_ho_export_done.
  ///
  /// In en, this message translates to:
  /// **'Saved {filename}'**
  String mo_ho_export_done(String filename);

  /// No description provided for @mo_ho_no_access.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have access to head office.'**
  String get mo_ho_no_access;

  /// No description provided for @mo_ho_period_today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get mo_ho_period_today;

  /// No description provided for @mo_ho_period_yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get mo_ho_period_yesterday;

  /// No description provided for @mo_ho_period_week.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get mo_ho_period_week;

  /// No description provided for @mo_ho_period_month.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get mo_ho_period_month;

  /// No description provided for @mo_ho_period_custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get mo_ho_period_custom;

  /// No description provided for @mo_ho_custom_from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get mo_ho_custom_from;

  /// No description provided for @mo_ho_custom_to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get mo_ho_custom_to;

  /// No description provided for @mo_ho_custom_apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get mo_ho_custom_apply;

  /// No description provided for @mo_ho_custom_invalid.
  ///
  /// In en, this message translates to:
  /// **'Use the date format YYYY-MM-DD'**
  String get mo_ho_custom_invalid;

  /// No description provided for @mo_ho_custom_order.
  ///
  /// In en, this message translates to:
  /// **'The start date is after the end date'**
  String get mo_ho_custom_order;

  /// No description provided for @mo_ho_outlets_all.
  ///
  /// In en, this message translates to:
  /// **'All outlets'**
  String get mo_ho_outlets_all;

  /// No description provided for @mo_ho_kpi_net.
  ///
  /// In en, this message translates to:
  /// **'Net sales'**
  String get mo_ho_kpi_net;

  /// No description provided for @mo_ho_kpi_orders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get mo_ho_kpi_orders;

  /// No description provided for @mo_ho_kpi_covers.
  ///
  /// In en, this message translates to:
  /// **'Covers'**
  String get mo_ho_kpi_covers;

  /// No description provided for @mo_ho_kpi_per_cover.
  ///
  /// In en, this message translates to:
  /// **'Per cover'**
  String get mo_ho_kpi_per_cover;

  /// No description provided for @mo_ho_kpi_voids.
  ///
  /// In en, this message translates to:
  /// **'Voids'**
  String get mo_ho_kpi_voids;

  /// No description provided for @mo_ho_kpi_labour.
  ///
  /// In en, this message translates to:
  /// **'Labour %'**
  String get mo_ho_kpi_labour;

  /// No description provided for @mo_ho_kpi_vs_prev.
  ///
  /// In en, this message translates to:
  /// **'vs previous period'**
  String get mo_ho_kpi_vs_prev;

  /// No description provided for @mo_ho_table_title.
  ///
  /// In en, this message translates to:
  /// **'Outlets compared'**
  String get mo_ho_table_title;

  /// No description provided for @mo_ho_table_empty.
  ///
  /// In en, this message translates to:
  /// **'No sales in this period'**
  String get mo_ho_table_empty;

  /// No description provided for @mo_ho_col_outlet.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get mo_ho_col_outlet;

  /// No description provided for @mo_ho_col_net.
  ///
  /// In en, this message translates to:
  /// **'Net sales'**
  String get mo_ho_col_net;

  /// No description provided for @mo_ho_col_change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get mo_ho_col_change;

  /// No description provided for @mo_ho_col_orders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get mo_ho_col_orders;

  /// No description provided for @mo_ho_col_covers.
  ///
  /// In en, this message translates to:
  /// **'Covers'**
  String get mo_ho_col_covers;

  /// No description provided for @mo_ho_col_per_cover.
  ///
  /// In en, this message translates to:
  /// **'Per cover'**
  String get mo_ho_col_per_cover;

  /// No description provided for @mo_ho_col_voids.
  ///
  /// In en, this message translates to:
  /// **'Voids'**
  String get mo_ho_col_voids;

  /// No description provided for @mo_ho_col_split.
  ///
  /// In en, this message translates to:
  /// **'Food / liquor'**
  String get mo_ho_col_split;

  /// No description provided for @mo_ho_col_labour.
  ///
  /// In en, this message translates to:
  /// **'Labour'**
  String get mo_ho_col_labour;

  /// No description provided for @mo_ho_split_value.
  ///
  /// In en, this message translates to:
  /// **'{food}% food · {liquor}% liquor'**
  String mo_ho_split_value(int food, int liquor);

  /// No description provided for @mo_ho_hours_title.
  ///
  /// In en, this message translates to:
  /// **'Sales by hour'**
  String get mo_ho_hours_title;

  /// No description provided for @mo_ho_hours_empty.
  ///
  /// In en, this message translates to:
  /// **'No sales by hour yet'**
  String get mo_ho_hours_empty;

  /// No description provided for @mo_ho_top_title.
  ///
  /// In en, this message translates to:
  /// **'Top products'**
  String get mo_ho_top_title;

  /// No description provided for @mo_ho_top_empty.
  ///
  /// In en, this message translates to:
  /// **'No sales in this period'**
  String get mo_ho_top_empty;

  /// No description provided for @mo_ho_top_qty_revenue.
  ///
  /// In en, this message translates to:
  /// **'{qty} sold · {revenue}'**
  String mo_ho_top_qty_revenue(String qty, String revenue);

  /// No description provided for @mo_ho_dayclose_title.
  ///
  /// In en, this message translates to:
  /// **'Day close'**
  String get mo_ho_dayclose_title;

  /// No description provided for @mo_ho_dayclose_empty.
  ///
  /// In en, this message translates to:
  /// **'No outlets'**
  String get mo_ho_dayclose_empty;

  /// No description provided for @mo_ho_dayclose_variance.
  ///
  /// In en, this message translates to:
  /// **'Cash variance {amount}'**
  String mo_ho_dayclose_variance(String amount);

  /// No description provided for @mo_ho_day_locked.
  ///
  /// In en, this message translates to:
  /// **'Day closed'**
  String get mo_ho_day_locked;

  /// No description provided for @mo_ho_day_open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get mo_ho_day_open;

  /// No description provided for @mo_ho_day_not_started.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get mo_ho_day_not_started;

  /// No description provided for @mo_ho_alerts_title.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get mo_ho_alerts_title;

  /// No description provided for @mo_ho_alerts_empty.
  ///
  /// In en, this message translates to:
  /// **'No alerts'**
  String get mo_ho_alerts_empty;

  /// No description provided for @mo_ho_appr_title.
  ///
  /// In en, this message translates to:
  /// **'Approvals from every outlet'**
  String get mo_ho_appr_title;

  /// No description provided for @mo_ho_appr_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing is waiting for approval'**
  String get mo_ho_appr_empty;

  /// No description provided for @mo_ho_appr_approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get mo_ho_appr_approve;

  /// No description provided for @mo_ho_appr_decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get mo_ho_appr_decline;

  /// No description provided for @mo_ho_appr_approved.
  ///
  /// In en, this message translates to:
  /// **'Approved at {outlet}'**
  String mo_ho_appr_approved(String outlet);

  /// No description provided for @mo_ho_appr_declined.
  ///
  /// In en, this message translates to:
  /// **'Declined at {outlet}'**
  String mo_ho_appr_declined(String outlet);

  /// No description provided for @mo_ho_appr_requested_by.
  ///
  /// In en, this message translates to:
  /// **'Requested by {name}'**
  String mo_ho_appr_requested_by(String name);

  /// No description provided for @mo_ho_appr_view_only.
  ///
  /// In en, this message translates to:
  /// **'You can see this request but not decide it.'**
  String get mo_ho_appr_view_only;

  /// No description provided for @mo_ho_appr_type_void.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get mo_ho_appr_type_void;

  /// No description provided for @mo_ho_appr_type_discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get mo_ho_appr_type_discount;

  /// No description provided for @mo_ho_appr_type_refund.
  ///
  /// In en, this message translates to:
  /// **'Refund'**
  String get mo_ho_appr_type_refund;

  /// No description provided for @mo_ho_appr_type_no_sale.
  ///
  /// In en, this message translates to:
  /// **'No sale'**
  String get mo_ho_appr_type_no_sale;

  /// No description provided for @mo_picker_ho_title.
  ///
  /// In en, this message translates to:
  /// **'All outlets (head office)'**
  String get mo_picker_ho_title;

  /// No description provided for @mo_picker_ho_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Consolidated sales, approvals and alerts for every outlet you manage'**
  String get mo_picker_ho_subtitle;

  /// No description provided for @mo_live_open.
  ///
  /// In en, this message translates to:
  /// **'Open · {tables} tables occupied'**
  String mo_live_open(int tables);

  /// No description provided for @mo_live_closed.
  ///
  /// In en, this message translates to:
  /// **'Day closed'**
  String get mo_live_closed;

  /// No description provided for @mo_live_not_started.
  ///
  /// In en, this message translates to:
  /// **'Day not started'**
  String get mo_live_not_started;

  /// No description provided for @mo_switch_tooltip.
  ///
  /// In en, this message translates to:
  /// **'Switch outlet'**
  String get mo_switch_tooltip;

  /// No description provided for @mo_switch_all_outlets.
  ///
  /// In en, this message translates to:
  /// **'All outlets'**
  String get mo_switch_all_outlets;

  /// No description provided for @mo_switch_outlet.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get mo_switch_outlet;

  /// No description provided for @mo_switch_done.
  ///
  /// In en, this message translates to:
  /// **'Switched outlet'**
  String get mo_switch_done;

  /// No description provided for @mo_switch_failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t switch outlet.'**
  String get mo_switch_failed;

  /// No description provided for @mo_dash_all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get mo_dash_all;

  /// No description provided for @mo_dash_all_today.
  ///
  /// In en, this message translates to:
  /// **'Today, all outlets'**
  String get mo_dash_all_today;

  /// No description provided for @mo_dash_all_line.
  ///
  /// In en, this message translates to:
  /// **'{orders} orders · {covers} covers · {change} vs yesterday'**
  String mo_dash_all_line(int orders, int covers, String change);

  /// No description provided for @mo_dash_all_approvals.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 approval is waiting} other{{count} approvals are waiting}}'**
  String mo_dash_all_approvals(int count);

  /// No description provided for @mo_dash_open_ho.
  ///
  /// In en, this message translates to:
  /// **'Open head office'**
  String get mo_dash_open_ho;

  /// No description provided for @sup_title.
  ///
  /// In en, this message translates to:
  /// **'Supply'**
  String get sup_title;

  /// No description provided for @sup_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Menu & stock'**
  String get sup_breadcrumb;

  /// No description provided for @sup_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see supply on this device.'**
  String get sup_no_access;

  /// No description provided for @sup_tab_requests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get sup_tab_requests;

  /// No description provided for @sup_tab_incoming.
  ///
  /// In en, this message translates to:
  /// **'Incoming'**
  String get sup_tab_incoming;

  /// No description provided for @sup_tab_board.
  ///
  /// In en, this message translates to:
  /// **'Dispatch board'**
  String get sup_tab_board;

  /// No description provided for @sup_tab_production.
  ///
  /// In en, this message translates to:
  /// **'Production'**
  String get sup_tab_production;

  /// No description provided for @sup_requests_hint.
  ///
  /// In en, this message translates to:
  /// **'What this outlet has asked other outlets for.'**
  String get sup_requests_hint;

  /// No description provided for @sup_new_request.
  ///
  /// In en, this message translates to:
  /// **'New request'**
  String get sup_new_request;

  /// No description provided for @sup_requests_empty.
  ///
  /// In en, this message translates to:
  /// **'No requests yet'**
  String get sup_requests_empty;

  /// No description provided for @sup_requests_empty_hint.
  ///
  /// In en, this message translates to:
  /// **'Raise a request to the central kitchen to restock.'**
  String get sup_requests_empty_hint;

  /// No description provided for @sup_view.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get sup_view;

  /// No description provided for @sup_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get sup_edit;

  /// No description provided for @sup_submit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get sup_submit;

  /// No description provided for @sup_save_draft.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get sup_save_draft;

  /// No description provided for @sup_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get sup_save;

  /// No description provided for @sup_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get sup_cancel;

  /// No description provided for @sup_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get sup_close;

  /// No description provided for @sup_cancel_request.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get sup_cancel_request;

  /// No description provided for @sup_cancel_request_title.
  ///
  /// In en, this message translates to:
  /// **'Cancel {number}?'**
  String sup_cancel_request_title(String number);

  /// No description provided for @sup_cancel_request_message.
  ///
  /// In en, this message translates to:
  /// **'The supplier will no longer see this request.'**
  String get sup_cancel_request_message;

  /// No description provided for @sup_cancel_request_confirm.
  ///
  /// In en, this message translates to:
  /// **'Yes, cancel it'**
  String get sup_cancel_request_confirm;

  /// No description provided for @sup_franchise_badge.
  ///
  /// In en, this message translates to:
  /// **'Franchise'**
  String get sup_franchise_badge;

  /// No description provided for @sup_status_draft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get sup_status_draft;

  /// No description provided for @sup_status_submitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get sup_status_submitted;

  /// No description provided for @sup_status_accepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get sup_status_accepted;

  /// No description provided for @sup_status_dispatched.
  ///
  /// In en, this message translates to:
  /// **'On the way'**
  String get sup_status_dispatched;

  /// No description provided for @sup_status_received.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get sup_status_received;

  /// No description provided for @sup_status_rejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get sup_status_rejected;

  /// No description provided for @sup_status_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get sup_status_cancelled;

  /// No description provided for @sup_needed_by.
  ///
  /// In en, this message translates to:
  /// **'Needed by'**
  String get sup_needed_by;

  /// No description provided for @sup_needed_by_on.
  ///
  /// In en, this message translates to:
  /// **'Needed by {date}'**
  String sup_needed_by_on(String date);

  /// No description provided for @sup_items_count.
  ///
  /// In en, this message translates to:
  /// **'Items: {count}'**
  String sup_items_count(int count);

  /// No description provided for @sup_invoice_no.
  ///
  /// In en, this message translates to:
  /// **'Invoice {number}'**
  String sup_invoice_no(String number);

  /// No description provided for @sup_rejected_reason.
  ///
  /// In en, this message translates to:
  /// **'Rejected: {reason}'**
  String sup_rejected_reason(String reason);

  /// No description provided for @sup_toast_submitted.
  ///
  /// In en, this message translates to:
  /// **'{number} submitted'**
  String sup_toast_submitted(String number);

  /// No description provided for @sup_toast_draft_saved.
  ///
  /// In en, this message translates to:
  /// **'{number} saved as a draft'**
  String sup_toast_draft_saved(String number);

  /// No description provided for @sup_toast_cancelled.
  ///
  /// In en, this message translates to:
  /// **'{number} cancelled'**
  String sup_toast_cancelled(String number);

  /// No description provided for @sup_toast_received.
  ///
  /// In en, this message translates to:
  /// **'{number} received'**
  String sup_toast_received(String number);

  /// No description provided for @sup_toast_accepted.
  ///
  /// In en, this message translates to:
  /// **'{number} accepted'**
  String sup_toast_accepted(String number);

  /// No description provided for @sup_toast_rejected.
  ///
  /// In en, this message translates to:
  /// **'{number} rejected'**
  String sup_toast_rejected(String number);

  /// No description provided for @sup_toast_dispatched.
  ///
  /// In en, this message translates to:
  /// **'{number} dispatched'**
  String sup_toast_dispatched(String number);

  /// No description provided for @sup_toast_batch.
  ///
  /// In en, this message translates to:
  /// **'{number} recorded: {qty} made for {cost}'**
  String sup_toast_batch(String number, String qty, String cost);

  /// No description provided for @sup_new_title.
  ///
  /// In en, this message translates to:
  /// **'New request'**
  String get sup_new_title;

  /// No description provided for @sup_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit request'**
  String get sup_edit_title;

  /// No description provided for @sup_supplier.
  ///
  /// In en, this message translates to:
  /// **'Supplier'**
  String get sup_supplier;

  /// No description provided for @sup_receiving_location.
  ///
  /// In en, this message translates to:
  /// **'Receiving location'**
  String get sup_receiving_location;

  /// No description provided for @sup_date_hint.
  ///
  /// In en, this message translates to:
  /// **'YYYY-MM-DD'**
  String get sup_date_hint;

  /// No description provided for @sup_lines.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get sup_lines;

  /// No description provided for @sup_suggest_par.
  ///
  /// In en, this message translates to:
  /// **'Suggest from par'**
  String get sup_suggest_par;

  /// No description provided for @sup_suggest_none.
  ///
  /// In en, this message translates to:
  /// **'Nothing is below par.'**
  String get sup_suggest_none;

  /// No description provided for @sup_item_n.
  ///
  /// In en, this message translates to:
  /// **'Item {n}'**
  String sup_item_n(int n);

  /// No description provided for @sup_qty_label.
  ///
  /// In en, this message translates to:
  /// **'Quantity ({unit})'**
  String sup_qty_label(String unit);

  /// No description provided for @sup_remove_line.
  ///
  /// In en, this message translates to:
  /// **'Remove item'**
  String get sup_remove_line;

  /// No description provided for @sup_add_item.
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get sup_add_item;

  /// No description provided for @sup_note_optional.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get sup_note_optional;

  /// No description provided for @sup_note.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get sup_note;

  /// No description provided for @sup_detail_title.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get sup_detail_title;

  /// No description provided for @sup_from.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get sup_from;

  /// No description provided for @sup_to.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get sup_to;

  /// No description provided for @sup_col_requested.
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get sup_col_requested;

  /// No description provided for @sup_col_approved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get sup_col_approved;

  /// No description provided for @sup_col_dispatched.
  ///
  /// In en, this message translates to:
  /// **'Dispatched'**
  String get sup_col_dispatched;

  /// No description provided for @sup_col_received.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get sup_col_received;

  /// No description provided for @sup_supply_invoice.
  ///
  /// In en, this message translates to:
  /// **'Supply invoice'**
  String get sup_supply_invoice;

  /// No description provided for @sup_subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get sup_subtotal;

  /// No description provided for @sup_cgst.
  ///
  /// In en, this message translates to:
  /// **'CGST'**
  String get sup_cgst;

  /// No description provided for @sup_sgst.
  ///
  /// In en, this message translates to:
  /// **'SGST'**
  String get sup_sgst;

  /// No description provided for @sup_igst.
  ///
  /// In en, this message translates to:
  /// **'IGST'**
  String get sup_igst;

  /// No description provided for @sup_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get sup_total;

  /// No description provided for @sup_receive.
  ///
  /// In en, this message translates to:
  /// **'Receive'**
  String get sup_receive;

  /// No description provided for @sup_receive_title.
  ///
  /// In en, this message translates to:
  /// **'Receive {number}'**
  String sup_receive_title(String number);

  /// No description provided for @sup_receive_hint.
  ///
  /// In en, this message translates to:
  /// **'Count what arrived. A short line needs a reason.'**
  String get sup_receive_hint;

  /// No description provided for @sup_receive_franchise_hint.
  ///
  /// In en, this message translates to:
  /// **'Count what arrived. You are billed for the quantity you receive.'**
  String get sup_receive_franchise_hint;

  /// No description provided for @sup_confirm_receipt.
  ///
  /// In en, this message translates to:
  /// **'Confirm receipt'**
  String get sup_confirm_receipt;

  /// No description provided for @sup_sent_qty.
  ///
  /// In en, this message translates to:
  /// **'Sent: {qty}'**
  String sup_sent_qty(String qty);

  /// No description provided for @sup_received_qty.
  ///
  /// In en, this message translates to:
  /// **'Received ({unit})'**
  String sup_received_qty(String unit);

  /// No description provided for @sup_short_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason for the shortage'**
  String get sup_short_reason;

  /// No description provided for @sup_reason_damaged.
  ///
  /// In en, this message translates to:
  /// **'Damaged'**
  String get sup_reason_damaged;

  /// No description provided for @sup_reason_short_shipped.
  ///
  /// In en, this message translates to:
  /// **'Short shipped'**
  String get sup_reason_short_shipped;

  /// No description provided for @sup_reason_expired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get sup_reason_expired;

  /// No description provided for @sup_reason_other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get sup_reason_other;

  /// No description provided for @sup_incoming_hint.
  ///
  /// In en, this message translates to:
  /// **'Requests other outlets have sent to this outlet.'**
  String get sup_incoming_hint;

  /// No description provided for @sup_filter_action.
  ///
  /// In en, this message translates to:
  /// **'Needs action'**
  String get sup_filter_action;

  /// No description provided for @sup_filter_on_the_way.
  ///
  /// In en, this message translates to:
  /// **'On the way'**
  String get sup_filter_on_the_way;

  /// No description provided for @sup_filter_done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get sup_filter_done;

  /// No description provided for @sup_filter_all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get sup_filter_all;

  /// No description provided for @sup_incoming_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing waiting'**
  String get sup_incoming_empty;

  /// No description provided for @sup_incoming_empty_hint.
  ///
  /// In en, this message translates to:
  /// **'New requests from other outlets show up here.'**
  String get sup_incoming_empty_hint;

  /// No description provided for @sup_accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get sup_accept;

  /// No description provided for @sup_accept_title.
  ///
  /// In en, this message translates to:
  /// **'Accept {number}'**
  String sup_accept_title(String number);

  /// No description provided for @sup_accept_hint.
  ///
  /// In en, this message translates to:
  /// **'Trim any quantity you can’t send. The rest isn’t back-ordered. Requested by {name}.'**
  String sup_accept_hint(String name);

  /// No description provided for @sup_requested_qty.
  ///
  /// In en, this message translates to:
  /// **'Requested: {qty}'**
  String sup_requested_qty(String qty);

  /// No description provided for @sup_approved_qty.
  ///
  /// In en, this message translates to:
  /// **'Approved: {qty}'**
  String sup_approved_qty(String qty);

  /// No description provided for @sup_approve_qty.
  ///
  /// In en, this message translates to:
  /// **'Approve ({unit})'**
  String sup_approve_qty(String unit);

  /// No description provided for @sup_on_hand_qty.
  ///
  /// In en, this message translates to:
  /// **'On hand: {qty}'**
  String sup_on_hand_qty(String qty);

  /// No description provided for @sup_reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get sup_reject;

  /// No description provided for @sup_reject_title.
  ///
  /// In en, this message translates to:
  /// **'Reject {number}'**
  String sup_reject_title(String number);

  /// No description provided for @sup_reject_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get sup_reject_reason;

  /// No description provided for @sup_dispatch.
  ///
  /// In en, this message translates to:
  /// **'Dispatch'**
  String get sup_dispatch;

  /// No description provided for @sup_dispatch_title.
  ///
  /// In en, this message translates to:
  /// **'Dispatch {number}'**
  String sup_dispatch_title(String number);

  /// No description provided for @sup_dispatch_hint.
  ///
  /// In en, this message translates to:
  /// **'Sending to {name}. One request is one dispatch; what you don’t send isn’t back-ordered.'**
  String sup_dispatch_hint(String name);

  /// No description provided for @sup_dispatch_from.
  ///
  /// In en, this message translates to:
  /// **'Dispatch from'**
  String get sup_dispatch_from;

  /// No description provided for @sup_dispatch_qty.
  ///
  /// In en, this message translates to:
  /// **'Send ({unit})'**
  String sup_dispatch_qty(String unit);

  /// No description provided for @sup_board_hint.
  ///
  /// In en, this message translates to:
  /// **'Open requests by needed-by date, with what to pick for all of them.'**
  String get sup_board_hint;

  /// No description provided for @sup_board_all_open.
  ///
  /// In en, this message translates to:
  /// **'All open'**
  String get sup_board_all_open;

  /// No description provided for @sup_board_today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get sup_board_today;

  /// No description provided for @sup_board_tomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get sup_board_tomorrow;

  /// No description provided for @sup_board_empty.
  ///
  /// In en, this message translates to:
  /// **'No open requests'**
  String get sup_board_empty;

  /// No description provided for @sup_board_empty_hint.
  ///
  /// In en, this message translates to:
  /// **'Submitted and accepted requests appear here.'**
  String get sup_board_empty_hint;

  /// No description provided for @sup_pick_list.
  ///
  /// In en, this message translates to:
  /// **'Pick list'**
  String get sup_pick_list;

  /// No description provided for @sup_pick_requests.
  ///
  /// In en, this message translates to:
  /// **'Requests: {count}'**
  String sup_pick_requests(int count);

  /// No description provided for @sup_pick_short_by.
  ///
  /// In en, this message translates to:
  /// **'Short by {qty}'**
  String sup_pick_short_by(String qty);

  /// No description provided for @sup_production_hint.
  ///
  /// In en, this message translates to:
  /// **'Make prepared items from recipes. A batch costs what its inputs cost.'**
  String get sup_production_hint;

  /// No description provided for @sup_recipe_new.
  ///
  /// In en, this message translates to:
  /// **'New recipe'**
  String get sup_recipe_new;

  /// No description provided for @sup_batch_record.
  ///
  /// In en, this message translates to:
  /// **'Record batch'**
  String get sup_batch_record;

  /// No description provided for @sup_recipes.
  ///
  /// In en, this message translates to:
  /// **'Recipes'**
  String get sup_recipes;

  /// No description provided for @sup_recipes_empty.
  ///
  /// In en, this message translates to:
  /// **'No recipes yet'**
  String get sup_recipes_empty;

  /// No description provided for @sup_recipes_empty_hint.
  ///
  /// In en, this message translates to:
  /// **'Add a recipe to make a prepared item such as gravy base.'**
  String get sup_recipes_empty_hint;

  /// No description provided for @sup_recipe_makes.
  ///
  /// In en, this message translates to:
  /// **'Makes {qty} from {count} inputs'**
  String sup_recipe_makes(String qty, int count);

  /// No description provided for @sup_recipe_make.
  ///
  /// In en, this message translates to:
  /// **'Make a batch'**
  String get sup_recipe_make;

  /// No description provided for @sup_batches.
  ///
  /// In en, this message translates to:
  /// **'Batches'**
  String get sup_batches;

  /// No description provided for @sup_batches_empty.
  ///
  /// In en, this message translates to:
  /// **'No batches yet'**
  String get sup_batches_empty;

  /// No description provided for @sup_batch_cost_line.
  ///
  /// In en, this message translates to:
  /// **'Cost {cost}'**
  String sup_batch_cost_line(String cost);

  /// No description provided for @sup_cost_per.
  ///
  /// In en, this message translates to:
  /// **'{amount} / {unit}'**
  String sup_cost_per(String amount, String unit);

  /// No description provided for @sup_recipe_new_title.
  ///
  /// In en, this message translates to:
  /// **'New recipe'**
  String get sup_recipe_new_title;

  /// No description provided for @sup_recipe_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit recipe'**
  String get sup_recipe_edit_title;

  /// No description provided for @sup_recipe_output.
  ///
  /// In en, this message translates to:
  /// **'Makes (stock item)'**
  String get sup_recipe_output;

  /// No description provided for @sup_recipe_output_qty.
  ///
  /// In en, this message translates to:
  /// **'Quantity made per batch ({unit})'**
  String sup_recipe_output_qty(String unit);

  /// No description provided for @sup_recipe_inputs.
  ///
  /// In en, this message translates to:
  /// **'Inputs per batch'**
  String get sup_recipe_inputs;

  /// No description provided for @sup_recipe_remove.
  ///
  /// In en, this message translates to:
  /// **'Remove recipe'**
  String get sup_recipe_remove;

  /// No description provided for @sup_recipe_remove_title.
  ///
  /// In en, this message translates to:
  /// **'Remove this recipe?'**
  String get sup_recipe_remove_title;

  /// No description provided for @sup_recipe_remove_message.
  ///
  /// In en, this message translates to:
  /// **'It stops being offered for new batches. Past batches stay.'**
  String get sup_recipe_remove_message;

  /// No description provided for @sup_recipe_remove_confirm.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get sup_recipe_remove_confirm;

  /// No description provided for @sup_toast_recipe_saved.
  ///
  /// In en, this message translates to:
  /// **'Recipe saved'**
  String get sup_toast_recipe_saved;

  /// No description provided for @sup_batch_title.
  ///
  /// In en, this message translates to:
  /// **'Record batch'**
  String get sup_batch_title;

  /// No description provided for @sup_batch_recipe.
  ///
  /// In en, this message translates to:
  /// **'Recipe'**
  String get sup_batch_recipe;

  /// No description provided for @sup_batch_location.
  ///
  /// In en, this message translates to:
  /// **'Make in'**
  String get sup_batch_location;

  /// No description provided for @sup_batch_multiplier.
  ///
  /// In en, this message translates to:
  /// **'Batches'**
  String get sup_batch_multiplier;

  /// No description provided for @sup_batch_inputs.
  ///
  /// In en, this message translates to:
  /// **'Inputs used'**
  String get sup_batch_inputs;

  /// No description provided for @sup_batch_output.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get sup_batch_output;

  /// No description provided for @sup_batch_total_cost.
  ///
  /// In en, this message translates to:
  /// **'Total cost'**
  String get sup_batch_total_cost;

  /// No description provided for @sup_batch_unit_cost.
  ///
  /// In en, this message translates to:
  /// **'Cost per unit'**
  String get sup_batch_unit_cost;

  /// No description provided for @sup_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get sup_err_generic;

  /// No description provided for @sup_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server. Check your connection.'**
  String get sup_err_network;

  /// No description provided for @sup_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You don’t have permission to do that.'**
  String get sup_err_forbidden;

  /// No description provided for @sup_err_insufficient_stock.
  ///
  /// In en, this message translates to:
  /// **'There isn’t enough stock for this.'**
  String get sup_err_insufficient_stock;

  /// No description provided for @sup_err_short_reason.
  ///
  /// In en, this message translates to:
  /// **'Give a reason for each short line.'**
  String get sup_err_short_reason;

  /// No description provided for @sup_err_over_dispatched.
  ///
  /// In en, this message translates to:
  /// **'You can’t receive more than was sent.'**
  String get sup_err_over_dispatched;

  /// No description provided for @sup_err_over_approved.
  ///
  /// In en, this message translates to:
  /// **'That is more than was approved.'**
  String get sup_err_over_approved;

  /// No description provided for @sup_err_over_requested.
  ///
  /// In en, this message translates to:
  /// **'That is more than was requested.'**
  String get sup_err_over_requested;

  /// No description provided for @sup_err_supplier_invalid.
  ///
  /// In en, this message translates to:
  /// **'That outlet can’t supply you.'**
  String get sup_err_supplier_invalid;

  /// No description provided for @sup_err_location_invalid.
  ///
  /// In en, this message translates to:
  /// **'That location doesn’t belong to the right outlet.'**
  String get sup_err_location_invalid;

  /// No description provided for @sup_err_liquor.
  ///
  /// In en, this message translates to:
  /// **'Liquor can’t be moved to that outlet.'**
  String get sup_err_liquor;

  /// No description provided for @sup_err_production_liquor.
  ///
  /// In en, this message translates to:
  /// **'Liquor can’t be a production input.'**
  String get sup_err_production_liquor;

  /// No description provided for @sup_err_invalid_status.
  ///
  /// In en, this message translates to:
  /// **'This has changed since you opened it. Refresh and try again.'**
  String get sup_err_invalid_status;

  /// No description provided for @sup_err_recipe_exists.
  ///
  /// In en, this message translates to:
  /// **'This item already has a recipe.'**
  String get sup_err_recipe_exists;

  /// No description provided for @sup_err_franchise_scope.
  ///
  /// In en, this message translates to:
  /// **'Signed in at a franchise outlet, you can only work on that outlet.'**
  String get sup_err_franchise_scope;

  /// No description provided for @sup_err_days_not_closed.
  ///
  /// In en, this message translates to:
  /// **'These days aren’t closed yet: {dates}. Lock them in Day close, then issue again.'**
  String sup_err_days_not_closed(String dates);

  /// No description provided for @sup_err_statement_exists.
  ///
  /// In en, this message translates to:
  /// **'A statement for this month already exists.'**
  String get sup_err_statement_exists;

  /// No description provided for @sup_err_amount_over_due.
  ///
  /// In en, this message translates to:
  /// **'That is more than is due.'**
  String get sup_err_amount_over_due;

  /// No description provided for @sup_err_indent_forbidden.
  ///
  /// In en, this message translates to:
  /// **'That request belongs to the other outlet.'**
  String get sup_err_indent_forbidden;

  /// No description provided for @sup_err_nothing_to_dispatch.
  ///
  /// In en, this message translates to:
  /// **'There is nothing to send. Set a quantity above zero on at least one line.'**
  String get sup_err_nothing_to_dispatch;

  /// No description provided for @sup_err_statement_state.
  ///
  /// In en, this message translates to:
  /// **'This statement can’t be changed in its current state.'**
  String get sup_err_statement_state;

  /// No description provided for @sup_err_nothing_to_bill.
  ///
  /// In en, this message translates to:
  /// **'There is nothing to bill for this month.'**
  String get sup_err_nothing_to_bill;

  /// No description provided for @sup_err_statement_has_receipts.
  ///
  /// In en, this message translates to:
  /// **'This statement has receipts and can’t be voided.'**
  String get sup_err_statement_has_receipts;

  /// No description provided for @sup_err_receipt_target.
  ///
  /// In en, this message translates to:
  /// **'That receipt can’t be matched to a statement or supply invoice.'**
  String get sup_err_receipt_target;

  /// No description provided for @sup_err_date.
  ///
  /// In en, this message translates to:
  /// **'Enter a date as YYYY-MM-DD'**
  String get sup_err_date;

  /// No description provided for @sup_err_number.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid number'**
  String get sup_err_number;

  /// No description provided for @sup_err_duplicate_item.
  ///
  /// In en, this message translates to:
  /// **'Each item can appear only once.'**
  String get sup_err_duplicate_item;

  /// No description provided for @sup_err_line_incomplete.
  ///
  /// In en, this message translates to:
  /// **'Pick an item and a quantity above zero for each line.'**
  String get sup_err_line_incomplete;

  /// No description provided for @sup_err_no_lines.
  ///
  /// In en, this message translates to:
  /// **'Add at least one item.'**
  String get sup_err_no_lines;

  /// No description provided for @sup_err_no_inputs.
  ///
  /// In en, this message translates to:
  /// **'Add at least one input.'**
  String get sup_err_no_inputs;

  /// No description provided for @sup_err_pick_supplier.
  ///
  /// In en, this message translates to:
  /// **'Pick a supplier.'**
  String get sup_err_pick_supplier;

  /// No description provided for @sup_err_pick_location.
  ///
  /// In en, this message translates to:
  /// **'Pick a location.'**
  String get sup_err_pick_location;

  /// No description provided for @sup_err_pick_reason.
  ///
  /// In en, this message translates to:
  /// **'Choose a reason for the short line'**
  String get sup_err_pick_reason;

  /// No description provided for @sup_err_pick_output.
  ///
  /// In en, this message translates to:
  /// **'Pick the item this recipe makes.'**
  String get sup_err_pick_output;

  /// No description provided for @sup_err_output_qty.
  ///
  /// In en, this message translates to:
  /// **'Enter how much one batch makes.'**
  String get sup_err_output_qty;

  /// No description provided for @sup_err_multiplier.
  ///
  /// In en, this message translates to:
  /// **'Enter how many batches.'**
  String get sup_err_multiplier;

  /// No description provided for @sup_err_reason_required.
  ///
  /// In en, this message translates to:
  /// **'Enter a reason.'**
  String get sup_err_reason_required;

  /// No description provided for @sup_err_nothing_to_send.
  ///
  /// In en, this message translates to:
  /// **'Enter a quantity to send for at least one item.'**
  String get sup_err_nothing_to_send;

  /// No description provided for @sup_fr_title.
  ///
  /// In en, this message translates to:
  /// **'Franchise'**
  String get sup_fr_title;

  /// No description provided for @sup_fr_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'People & money'**
  String get sup_fr_breadcrumb;

  /// No description provided for @sup_fr_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t see franchise statements on this device.'**
  String get sup_fr_no_access;

  /// No description provided for @sup_fr_tab_statements.
  ///
  /// In en, this message translates to:
  /// **'Statements'**
  String get sup_fr_tab_statements;

  /// No description provided for @sup_fr_tab_account.
  ///
  /// In en, this message translates to:
  /// **'Statement of account'**
  String get sup_fr_tab_account;

  /// No description provided for @sup_fr_new_statement.
  ///
  /// In en, this message translates to:
  /// **'New statement'**
  String get sup_fr_new_statement;

  /// No description provided for @sup_fr_statements_hint.
  ///
  /// In en, this message translates to:
  /// **'Monthly royalty statements, one per franchise outlet.'**
  String get sup_fr_statements_hint;

  /// No description provided for @sup_fr_outlet.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get sup_fr_outlet;

  /// No description provided for @sup_fr_all_outlets.
  ///
  /// In en, this message translates to:
  /// **'All outlets'**
  String get sup_fr_all_outlets;

  /// No description provided for @sup_fr_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get sup_fr_status;

  /// No description provided for @sup_fr_all_statuses.
  ///
  /// In en, this message translates to:
  /// **'All statuses'**
  String get sup_fr_all_statuses;

  /// No description provided for @sup_fr_status_draft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get sup_fr_status_draft;

  /// No description provided for @sup_fr_status_issued.
  ///
  /// In en, this message translates to:
  /// **'Issued'**
  String get sup_fr_status_issued;

  /// No description provided for @sup_fr_status_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get sup_fr_status_paid;

  /// No description provided for @sup_fr_status_void.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get sup_fr_status_void;

  /// No description provided for @sup_fr_statements_empty.
  ///
  /// In en, this message translates to:
  /// **'No statements'**
  String get sup_fr_statements_empty;

  /// No description provided for @sup_fr_statements_empty_hint.
  ///
  /// In en, this message translates to:
  /// **'Create one for a finished month.'**
  String get sup_fr_statements_empty_hint;

  /// No description provided for @sup_fr_row_net.
  ///
  /// In en, this message translates to:
  /// **'Net sales {amount}'**
  String sup_fr_row_net(String amount);

  /// No description provided for @sup_fr_row_total.
  ///
  /// In en, this message translates to:
  /// **'Total {amount}'**
  String sup_fr_row_total(String amount);

  /// No description provided for @sup_fr_row_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid {amount}'**
  String sup_fr_row_paid(String amount);

  /// No description provided for @sup_fr_new_title.
  ///
  /// In en, this message translates to:
  /// **'New royalty statement'**
  String get sup_fr_new_title;

  /// No description provided for @sup_fr_new_hint.
  ///
  /// In en, this message translates to:
  /// **'Pick the outlet and month, then preview before creating the draft.'**
  String get sup_fr_new_hint;

  /// No description provided for @sup_fr_month.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get sup_fr_month;

  /// No description provided for @sup_fr_preview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get sup_fr_preview;

  /// No description provided for @sup_fr_create_draft.
  ///
  /// In en, this message translates to:
  /// **'Create draft'**
  String get sup_fr_create_draft;

  /// No description provided for @sup_fr_unlocked_warning.
  ///
  /// In en, this message translates to:
  /// **'{count} days of this month aren’t closed yet ({dates}). You can create the draft, but it can’t be issued until they are locked.'**
  String sup_fr_unlocked_warning(int count, String dates);

  /// No description provided for @sup_fr_net_sales.
  ///
  /// In en, this message translates to:
  /// **'Net sales'**
  String get sup_fr_net_sales;

  /// No description provided for @sup_fr_royalty.
  ///
  /// In en, this message translates to:
  /// **'Royalty ({percent}%)'**
  String sup_fr_royalty(String percent);

  /// No description provided for @sup_fr_marketing.
  ///
  /// In en, this message translates to:
  /// **'Marketing fee ({percent}%)'**
  String sup_fr_marketing(String percent);

  /// No description provided for @sup_fr_taxable.
  ///
  /// In en, this message translates to:
  /// **'Taxable value'**
  String get sup_fr_taxable;

  /// No description provided for @sup_fr_cgst.
  ///
  /// In en, this message translates to:
  /// **'CGST ({percent}%)'**
  String sup_fr_cgst(String percent);

  /// No description provided for @sup_fr_sgst.
  ///
  /// In en, this message translates to:
  /// **'SGST ({percent}%)'**
  String sup_fr_sgst(String percent);

  /// No description provided for @sup_fr_igst.
  ///
  /// In en, this message translates to:
  /// **'IGST ({percent}%)'**
  String sup_fr_igst(String percent);

  /// No description provided for @sup_fr_supply_invoices.
  ///
  /// In en, this message translates to:
  /// **'Supply invoices'**
  String get sup_fr_supply_invoices;

  /// No description provided for @sup_fr_invoice_open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get sup_fr_invoice_open;

  /// No description provided for @sup_fr_invoice_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get sup_fr_invoice_paid;

  /// No description provided for @sup_fr_toast_draft.
  ///
  /// In en, this message translates to:
  /// **'{number} created as a draft'**
  String sup_fr_toast_draft(String number);

  /// No description provided for @sup_fr_statement.
  ///
  /// In en, this message translates to:
  /// **'Statement'**
  String get sup_fr_statement;

  /// No description provided for @sup_fr_period.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get sup_fr_period;

  /// No description provided for @sup_fr_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get sup_fr_paid;

  /// No description provided for @sup_fr_due.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get sup_fr_due;

  /// No description provided for @sup_fr_receipts.
  ///
  /// In en, this message translates to:
  /// **'Receipts'**
  String get sup_fr_receipts;

  /// No description provided for @sup_fr_issue.
  ///
  /// In en, this message translates to:
  /// **'Issue'**
  String get sup_fr_issue;

  /// No description provided for @sup_fr_record_receipt.
  ///
  /// In en, this message translates to:
  /// **'Record receipt'**
  String get sup_fr_record_receipt;

  /// No description provided for @sup_fr_void.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get sup_fr_void;

  /// No description provided for @sup_fr_pdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get sup_fr_pdf;

  /// No description provided for @sup_fr_void_title.
  ///
  /// In en, this message translates to:
  /// **'Void {number}?'**
  String sup_fr_void_title(String number);

  /// No description provided for @sup_fr_void_message.
  ///
  /// In en, this message translates to:
  /// **'The entries it posted are reversed. Only a statement with no receipts can be voided.'**
  String get sup_fr_void_message;

  /// No description provided for @sup_fr_void_confirm.
  ///
  /// In en, this message translates to:
  /// **'Void statement'**
  String get sup_fr_void_confirm;

  /// No description provided for @sup_fr_toast_issued.
  ///
  /// In en, this message translates to:
  /// **'{number} issued'**
  String sup_fr_toast_issued(String number);

  /// No description provided for @sup_fr_toast_voided.
  ///
  /// In en, this message translates to:
  /// **'{number} voided'**
  String sup_fr_toast_voided(String number);

  /// No description provided for @sup_fr_toast_receipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt recorded'**
  String get sup_fr_toast_receipt;

  /// No description provided for @sup_fr_toast_pdf.
  ///
  /// In en, this message translates to:
  /// **'Saved {filename}'**
  String sup_fr_toast_pdf(String filename);

  /// No description provided for @sup_fr_receipt_title.
  ///
  /// In en, this message translates to:
  /// **'Record receipt'**
  String get sup_fr_receipt_title;

  /// No description provided for @sup_fr_receipt_for.
  ///
  /// In en, this message translates to:
  /// **'Against {number}, {due} due'**
  String sup_fr_receipt_for(String number, String due);

  /// No description provided for @sup_fr_receipt_on_account.
  ///
  /// In en, this message translates to:
  /// **'On account, not against one statement'**
  String get sup_fr_receipt_on_account;

  /// No description provided for @sup_fr_amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get sup_fr_amount;

  /// No description provided for @sup_fr_method.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get sup_fr_method;

  /// No description provided for @sup_fr_method_bank.
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get sup_fr_method_bank;

  /// No description provided for @sup_fr_method_cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get sup_fr_method_cash;

  /// No description provided for @sup_fr_method_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get sup_fr_method_upi;

  /// No description provided for @sup_fr_receipt_date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get sup_fr_receipt_date;

  /// No description provided for @sup_fr_reference.
  ///
  /// In en, this message translates to:
  /// **'Reference (optional)'**
  String get sup_fr_reference;

  /// No description provided for @sup_fr_receipt_save.
  ///
  /// In en, this message translates to:
  /// **'Save receipt'**
  String get sup_fr_receipt_save;

  /// No description provided for @sup_fr_err_amount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount above zero.'**
  String get sup_fr_err_amount;

  /// No description provided for @sup_fr_account_hint.
  ///
  /// In en, this message translates to:
  /// **'Supply invoices, royalty statements and receipts with a running balance.'**
  String get sup_fr_account_hint;

  /// No description provided for @sup_fr_account_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing billed yet'**
  String get sup_fr_account_empty;

  /// No description provided for @sup_fr_balance.
  ///
  /// In en, this message translates to:
  /// **'Balance due'**
  String get sup_fr_balance;

  /// No description provided for @sup_fr_kind_supply.
  ///
  /// In en, this message translates to:
  /// **'Supply invoice'**
  String get sup_fr_kind_supply;

  /// No description provided for @sup_fr_kind_statement.
  ///
  /// In en, this message translates to:
  /// **'Royalty statement'**
  String get sup_fr_kind_statement;

  /// No description provided for @sup_fr_kind_receipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get sup_fr_kind_receipt;

  /// No description provided for @sup_fr_row_balance.
  ///
  /// In en, this message translates to:
  /// **'Balance {amount}'**
  String sup_fr_row_balance(String amount);

  /// No description provided for @sup_fr_no_outlets.
  ///
  /// In en, this message translates to:
  /// **'No franchise outlets'**
  String get sup_fr_no_outlets;

  /// No description provided for @sup_fr_no_outlets_hint.
  ///
  /// In en, this message translates to:
  /// **'Franchise outlets appear here once they are set up.'**
  String get sup_fr_no_outlets_hint;

  /// No description provided for @sup_book_label.
  ///
  /// In en, this message translates to:
  /// **'Book'**
  String get sup_book_label;

  /// No description provided for @sup_book_company.
  ///
  /// In en, this message translates to:
  /// **'Company book'**
  String get sup_book_company;

  /// No description provided for @ord_food_veg.
  ///
  /// In en, this message translates to:
  /// **'Vegetarian'**
  String get ord_food_veg;

  /// No description provided for @ord_food_non_veg.
  ///
  /// In en, this message translates to:
  /// **'Non-vegetarian'**
  String get ord_food_non_veg;

  /// No description provided for @ord_food_egg.
  ///
  /// In en, this message translates to:
  /// **'Contains egg'**
  String get ord_food_egg;

  /// No description provided for @ord_add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get ord_add;

  /// No description provided for @ord_add_for.
  ///
  /// In en, this message translates to:
  /// **'Add · {amount}'**
  String ord_add_for(String amount);

  /// No description provided for @ord_qty_less.
  ///
  /// In en, this message translates to:
  /// **'Remove one'**
  String get ord_qty_less;

  /// No description provided for @ord_qty_more.
  ///
  /// In en, this message translates to:
  /// **'Add one more'**
  String get ord_qty_more;

  /// No description provided for @ord_call_outlet.
  ///
  /// In en, this message translates to:
  /// **'Call the restaurant'**
  String get ord_call_outlet;

  /// No description provided for @ord_cancel_title.
  ///
  /// In en, this message translates to:
  /// **'Cancel this order?'**
  String get ord_cancel_title;

  /// No description provided for @ord_cancel_body.
  ///
  /// In en, this message translates to:
  /// **'The restaurant has not accepted it yet, so you can cancel it now.'**
  String get ord_cancel_body;

  /// No description provided for @ord_cancel_button.
  ///
  /// In en, this message translates to:
  /// **'Cancel order'**
  String get ord_cancel_button;

  /// No description provided for @ord_cancel_keep.
  ///
  /// In en, this message translates to:
  /// **'Keep order'**
  String get ord_cancel_keep;

  /// No description provided for @ord_cancel_confirm.
  ///
  /// In en, this message translates to:
  /// **'Yes, cancel'**
  String get ord_cancel_confirm;

  /// No description provided for @ord_cart_bar_items.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String ord_cart_bar_items(int count);

  /// No description provided for @ord_view_cart.
  ///
  /// In en, this message translates to:
  /// **'View cart'**
  String get ord_view_cart;

  /// No description provided for @ord_cart_title.
  ///
  /// In en, this message translates to:
  /// **'Your order'**
  String get ord_cart_title;

  /// No description provided for @ord_cart_empty.
  ///
  /// In en, this message translates to:
  /// **'Your cart is empty.'**
  String get ord_cart_empty;

  /// No description provided for @ord_checkout.
  ///
  /// In en, this message translates to:
  /// **'Checkout'**
  String get ord_checkout;

  /// No description provided for @ord_checkout_title.
  ///
  /// In en, this message translates to:
  /// **'Checkout'**
  String get ord_checkout_title;

  /// No description provided for @ord_choose_size.
  ///
  /// In en, this message translates to:
  /// **'Choose a size'**
  String get ord_choose_size;

  /// No description provided for @ord_closed_title.
  ///
  /// In en, this message translates to:
  /// **'We are closed right now'**
  String get ord_closed_title;

  /// No description provided for @ord_closed_opens_at.
  ///
  /// In en, this message translates to:
  /// **'Closed right now. Opens at {time}'**
  String ord_closed_opens_at(String time);

  /// No description provided for @ord_closed_paused.
  ///
  /// In en, this message translates to:
  /// **'Ordering is paused for a short while. Please try again soon.'**
  String get ord_closed_paused;

  /// No description provided for @ord_open_now.
  ///
  /// In en, this message translates to:
  /// **'Open now'**
  String get ord_open_now;

  /// No description provided for @ord_consent.
  ///
  /// In en, this message translates to:
  /// **'Send me offers and updates on WhatsApp (optional)'**
  String get ord_consent;

  /// No description provided for @ord_subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get ord_subtotal;

  /// No description provided for @ord_packaging.
  ///
  /// In en, this message translates to:
  /// **'Packaging'**
  String get ord_packaging;

  /// No description provided for @ord_delivery_fee.
  ///
  /// In en, this message translates to:
  /// **'Delivery fee'**
  String get ord_delivery_fee;

  /// No description provided for @ord_free.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get ord_free;

  /// No description provided for @ord_tax.
  ///
  /// In en, this message translates to:
  /// **'GST'**
  String get ord_tax;

  /// No description provided for @ord_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get ord_total;

  /// No description provided for @ord_empty_title.
  ///
  /// In en, this message translates to:
  /// **'The menu is not ready yet'**
  String get ord_empty_title;

  /// No description provided for @ord_empty_body.
  ///
  /// In en, this message translates to:
  /// **'Please check back in a little while.'**
  String get ord_empty_body;

  /// No description provided for @ord_off_title.
  ///
  /// In en, this message translates to:
  /// **'Online ordering is not available'**
  String get ord_off_title;

  /// No description provided for @ord_off_body.
  ///
  /// In en, this message translates to:
  /// **'Please call the restaurant to place your order.'**
  String get ord_off_body;

  /// No description provided for @ord_retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get ord_retry;

  /// No description provided for @ord_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get ord_err_generic;

  /// No description provided for @ord_err_network.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server. Check your connection and try again.'**
  String get ord_err_network;

  /// No description provided for @ord_err_name.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get ord_err_name;

  /// No description provided for @ord_err_address.
  ///
  /// In en, this message translates to:
  /// **'Enter your address'**
  String get ord_err_address;

  /// No description provided for @ord_err_verify_phone.
  ///
  /// In en, this message translates to:
  /// **'Verify your phone number with the code we send on WhatsApp'**
  String get ord_err_verify_phone;

  /// No description provided for @ord_err_pincode_format.
  ///
  /// In en, this message translates to:
  /// **'Enter a 6-digit pincode'**
  String get ord_err_pincode_format;

  /// No description provided for @ord_err_pincode.
  ///
  /// In en, this message translates to:
  /// **'We don\'t deliver to {pincode} yet'**
  String ord_err_pincode(String pincode);

  /// No description provided for @ord_err_min_order.
  ///
  /// In en, this message translates to:
  /// **'Minimum order is {amount}'**
  String ord_err_min_order(String amount);

  /// No description provided for @ord_err_delivery_off.
  ///
  /// In en, this message translates to:
  /// **'Delivery is not available right now'**
  String get ord_err_delivery_off;

  /// No description provided for @ord_err_pickup_off.
  ///
  /// In en, this message translates to:
  /// **'Pickup is not available right now'**
  String get ord_err_pickup_off;

  /// No description provided for @ord_err_quote_other.
  ///
  /// In en, this message translates to:
  /// **'Your order cannot be placed right now. Please check it and try again.'**
  String get ord_err_quote_other;

  /// No description provided for @ord_err_quote_failed.
  ///
  /// In en, this message translates to:
  /// **'Could not work out the total.'**
  String get ord_err_quote_failed;

  /// No description provided for @ord_err_quote_invalid.
  ///
  /// In en, this message translates to:
  /// **'Your order changed. Please check the total and try again.'**
  String get ord_err_quote_invalid;

  /// No description provided for @ord_err_line_unavailable.
  ///
  /// In en, this message translates to:
  /// **'No longer available. Remove it to continue.'**
  String get ord_err_line_unavailable;

  /// No description provided for @ord_err_token_expired.
  ///
  /// In en, this message translates to:
  /// **'Your phone check has expired. Please verify your number again.'**
  String get ord_err_token_expired;

  /// No description provided for @ord_fix_things.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Fix 1 thing to continue} other{Fix {count} things to continue}}'**
  String ord_fix_things(int count);

  /// No description provided for @ord_field_name.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get ord_field_name;

  /// No description provided for @ord_field_phone.
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get ord_field_phone;

  /// No description provided for @ord_field_otp.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get ord_field_otp;

  /// No description provided for @ord_field_line1.
  ///
  /// In en, this message translates to:
  /// **'Address line 1'**
  String get ord_field_line1;

  /// No description provided for @ord_field_line2.
  ///
  /// In en, this message translates to:
  /// **'Address line 2 (optional)'**
  String get ord_field_line2;

  /// No description provided for @ord_field_landmark.
  ///
  /// In en, this message translates to:
  /// **'Landmark (optional)'**
  String get ord_field_landmark;

  /// No description provided for @ord_field_pincode.
  ///
  /// In en, this message translates to:
  /// **'Pincode'**
  String get ord_field_pincode;

  /// No description provided for @ord_field_note.
  ///
  /// In en, this message translates to:
  /// **'Note for the restaurant (optional)'**
  String get ord_field_note;

  /// No description provided for @ord_from_price.
  ///
  /// In en, this message translates to:
  /// **'From {price}'**
  String ord_from_price(String price);

  /// No description provided for @ord_group_required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get ord_group_required;

  /// No description provided for @ord_group_optional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get ord_group_optional;

  /// No description provided for @ord_pick_one.
  ///
  /// In en, this message translates to:
  /// **'Choose 1'**
  String get ord_pick_one;

  /// No description provided for @ord_pick_up_to.
  ///
  /// In en, this message translates to:
  /// **'Choose up to {max}'**
  String ord_pick_up_to(int max);

  /// No description provided for @ord_pick_range.
  ///
  /// In en, this message translates to:
  /// **'Choose {min} to {max}'**
  String ord_pick_range(int min, int max);

  /// No description provided for @ord_in_cart.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 in your cart} other{{count} in your cart}}'**
  String ord_in_cart(int count);

  /// No description provided for @ord_sold_out.
  ///
  /// In en, this message translates to:
  /// **'Sold out'**
  String get ord_sold_out;

  /// No description provided for @ord_info_min_order.
  ///
  /// In en, this message translates to:
  /// **'Minimum order {amount}'**
  String ord_info_min_order(String amount);

  /// No description provided for @ord_info_delivery_fee.
  ///
  /// In en, this message translates to:
  /// **'Delivery {fee}'**
  String ord_info_delivery_fee(String fee);

  /// No description provided for @ord_info_delivery_free_above.
  ///
  /// In en, this message translates to:
  /// **'Delivery {fee}, free above {above}'**
  String ord_info_delivery_free_above(String fee, String above);

  /// No description provided for @ord_info_minutes.
  ///
  /// In en, this message translates to:
  /// **'About {minutes} min'**
  String ord_info_minutes(int minutes);

  /// No description provided for @ord_mode_pickup.
  ///
  /// In en, this message translates to:
  /// **'Pickup'**
  String get ord_mode_pickup;

  /// No description provided for @ord_mode_delivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get ord_mode_delivery;

  /// No description provided for @ord_order_number.
  ///
  /// In en, this message translates to:
  /// **'Order {number}'**
  String ord_order_number(String number);

  /// No description provided for @ord_otp_send.
  ///
  /// In en, this message translates to:
  /// **'Send code on WhatsApp'**
  String get ord_otp_send;

  /// No description provided for @ord_otp_sent.
  ///
  /// In en, this message translates to:
  /// **'We sent a 6-digit code on WhatsApp to {phone}.'**
  String ord_otp_sent(String phone);

  /// No description provided for @ord_otp_verify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get ord_otp_verify;

  /// No description provided for @ord_otp_verified.
  ///
  /// In en, this message translates to:
  /// **'Phone number verified'**
  String get ord_otp_verified;

  /// No description provided for @ord_otp_resend.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get ord_otp_resend;

  /// No description provided for @ord_otp_resend_in.
  ///
  /// In en, this message translates to:
  /// **'Resend in {seconds}s'**
  String ord_otp_resend_in(int seconds);

  /// No description provided for @ord_otp_code_format.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code'**
  String get ord_otp_code_format;

  /// No description provided for @ord_otp_wrong.
  ///
  /// In en, this message translates to:
  /// **'That code didn\'t work. Check it and try again.'**
  String get ord_otp_wrong;

  /// No description provided for @ord_otp_expired.
  ///
  /// In en, this message translates to:
  /// **'That code has expired. Ask for a new one.'**
  String get ord_otp_expired;

  /// No description provided for @ord_otp_rate_limited.
  ///
  /// In en, this message translates to:
  /// **'Too many codes requested. Please wait a few minutes and try again.'**
  String get ord_otp_rate_limited;

  /// No description provided for @ord_otp_send_failed.
  ///
  /// In en, this message translates to:
  /// **'Could not send the code. Please try again.'**
  String get ord_otp_send_failed;

  /// No description provided for @ord_pay_pickup.
  ///
  /// In en, this message translates to:
  /// **'Pay at pickup'**
  String get ord_pay_pickup;

  /// No description provided for @ord_pay_cod.
  ///
  /// In en, this message translates to:
  /// **'Cash on delivery'**
  String get ord_pay_cod;

  /// No description provided for @ord_pay_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI on delivery'**
  String get ord_pay_upi;

  /// No description provided for @ord_place.
  ///
  /// In en, this message translates to:
  /// **'Place order'**
  String get ord_place;

  /// No description provided for @ord_place_for.
  ///
  /// In en, this message translates to:
  /// **'Place order · {amount}'**
  String ord_place_for(String amount);

  /// No description provided for @ord_ready_by.
  ///
  /// In en, this message translates to:
  /// **'Ready by {time}'**
  String ord_ready_by(String time);

  /// No description provided for @ord_scheduled_for.
  ///
  /// In en, this message translates to:
  /// **'Scheduled for {time}'**
  String ord_scheduled_for(String time);

  /// No description provided for @ord_rider.
  ///
  /// In en, this message translates to:
  /// **'Your rider: {name}'**
  String ord_rider(String name);

  /// No description provided for @ord_section_summary.
  ///
  /// In en, this message translates to:
  /// **'Your order'**
  String get ord_section_summary;

  /// No description provided for @ord_section_contact.
  ///
  /// In en, this message translates to:
  /// **'Your details'**
  String get ord_section_contact;

  /// No description provided for @ord_section_address.
  ///
  /// In en, this message translates to:
  /// **'Delivery address'**
  String get ord_section_address;

  /// No description provided for @ord_section_slot.
  ///
  /// In en, this message translates to:
  /// **'When do you want it?'**
  String get ord_section_slot;

  /// No description provided for @ord_section_payment.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get ord_section_payment;

  /// No description provided for @ord_section_note.
  ///
  /// In en, this message translates to:
  /// **'Anything else?'**
  String get ord_section_note;

  /// No description provided for @ord_slot_asap.
  ///
  /// In en, this message translates to:
  /// **'As soon as possible'**
  String get ord_slot_asap;

  /// No description provided for @ord_status_placed_title.
  ///
  /// In en, this message translates to:
  /// **'Order placed'**
  String get ord_status_placed_title;

  /// No description provided for @ord_status_placed_body.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the restaurant to accept your order.'**
  String get ord_status_placed_body;

  /// No description provided for @ord_status_accepted_title.
  ///
  /// In en, this message translates to:
  /// **'Order accepted'**
  String get ord_status_accepted_title;

  /// No description provided for @ord_status_accepted_body.
  ///
  /// In en, this message translates to:
  /// **'The restaurant is preparing your food.'**
  String get ord_status_accepted_body;

  /// No description provided for @ord_status_ready_title.
  ///
  /// In en, this message translates to:
  /// **'Ready for pickup'**
  String get ord_status_ready_title;

  /// No description provided for @ord_status_ready_body.
  ///
  /// In en, this message translates to:
  /// **'Your order is ready. Please come and collect it.'**
  String get ord_status_ready_body;

  /// No description provided for @ord_status_ready_delivery_title.
  ///
  /// In en, this message translates to:
  /// **'Packed and ready'**
  String get ord_status_ready_delivery_title;

  /// No description provided for @ord_status_ready_delivery_body.
  ///
  /// In en, this message translates to:
  /// **'Your order is packed and waiting for the rider.'**
  String get ord_status_ready_delivery_body;

  /// No description provided for @ord_status_on_the_way_title.
  ///
  /// In en, this message translates to:
  /// **'On the way'**
  String get ord_status_on_the_way_title;

  /// No description provided for @ord_status_on_the_way_body.
  ///
  /// In en, this message translates to:
  /// **'Your order is out for delivery.'**
  String get ord_status_on_the_way_body;

  /// No description provided for @ord_status_delivered_title.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get ord_status_delivered_title;

  /// No description provided for @ord_status_delivered_body.
  ///
  /// In en, this message translates to:
  /// **'Enjoy your meal!'**
  String get ord_status_delivered_body;

  /// No description provided for @ord_status_picked_up_title.
  ///
  /// In en, this message translates to:
  /// **'Picked up'**
  String get ord_status_picked_up_title;

  /// No description provided for @ord_status_picked_up_body.
  ///
  /// In en, this message translates to:
  /// **'Enjoy your meal!'**
  String get ord_status_picked_up_body;

  /// No description provided for @ord_status_cancelled_title.
  ///
  /// In en, this message translates to:
  /// **'Order cancelled'**
  String get ord_status_cancelled_title;

  /// No description provided for @ord_status_cancelled_body.
  ///
  /// In en, this message translates to:
  /// **'This order was cancelled.'**
  String get ord_status_cancelled_body;

  /// No description provided for @ord_step_placed.
  ///
  /// In en, this message translates to:
  /// **'Placed'**
  String get ord_step_placed;

  /// No description provided for @ord_step_accepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get ord_step_accepted;

  /// No description provided for @ord_step_ready.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get ord_step_ready;

  /// No description provided for @ord_step_on_the_way.
  ///
  /// In en, this message translates to:
  /// **'On the way'**
  String get ord_step_on_the_way;

  /// No description provided for @ord_step_delivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get ord_step_delivered;

  /// No description provided for @ord_step_picked_up.
  ///
  /// In en, this message translates to:
  /// **'Picked up'**
  String get ord_step_picked_up;

  /// No description provided for @ord_your_order.
  ///
  /// In en, this message translates to:
  /// **'Your order'**
  String get ord_your_order;

  /// No description provided for @ord_track_not_found_title.
  ///
  /// In en, this message translates to:
  /// **'We could not find this order'**
  String get ord_track_not_found_title;

  /// No description provided for @ord_track_not_found_body.
  ///
  /// In en, this message translates to:
  /// **'Check the link you were sent.'**
  String get ord_track_not_found_body;

  /// No description provided for @onl_accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get onl_accept;

  /// No description provided for @onl_reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get onl_reject;

  /// No description provided for @onl_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get onl_cancel;

  /// No description provided for @onl_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get onl_close;

  /// No description provided for @onl_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get onl_save;

  /// No description provided for @onl_discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get onl_discard;

  /// No description provided for @onl_copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get onl_copy;

  /// No description provided for @onl_copied.
  ///
  /// In en, this message translates to:
  /// **'Copied.'**
  String get onl_copied;

  /// No description provided for @onl_refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get onl_refresh;

  /// No description provided for @onl_mute.
  ///
  /// In en, this message translates to:
  /// **'Mute alarm'**
  String get onl_mute;

  /// No description provided for @onl_unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute alarm'**
  String get onl_unmute;

  /// No description provided for @onl_no_access.
  ///
  /// In en, this message translates to:
  /// **'You can’t open this page on this device.'**
  String get onl_no_access;

  /// No description provided for @onl_minutes_short.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String onl_minutes_short(int minutes);

  /// No description provided for @onl_prep_minutes.
  ///
  /// In en, this message translates to:
  /// **'Prep time (minutes)'**
  String get onl_prep_minutes;

  /// No description provided for @onl_breadcrumb_sales.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get onl_breadcrumb_sales;

  /// No description provided for @onl_breadcrumb_menu.
  ///
  /// In en, this message translates to:
  /// **'Menu & stock'**
  String get onl_breadcrumb_menu;

  /// No description provided for @onl_breadcrumb_settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get onl_breadcrumb_settings;

  /// No description provided for @onl_breadcrumb_accounting.
  ///
  /// In en, this message translates to:
  /// **'People & money'**
  String get onl_breadcrumb_accounting;

  /// No description provided for @onl_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get onl_err_generic;

  /// No description provided for @onl_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server. Check your connection.'**
  String get onl_err_network;

  /// No description provided for @onl_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You don’t have permission to do this.'**
  String get onl_err_forbidden;

  /// No description provided for @onl_err_needs_attention.
  ///
  /// In en, this message translates to:
  /// **'Map every item to a product first, or reject the order.'**
  String get onl_err_needs_attention;

  /// No description provided for @onl_err_transition.
  ///
  /// In en, this message translates to:
  /// **'The order is no longer in a state where this is possible. Refresh and look again.'**
  String get onl_err_transition;

  /// No description provided for @onl_err_rider_required.
  ///
  /// In en, this message translates to:
  /// **'Enter the rider’s name and phone for our own delivery.'**
  String get onl_err_rider_required;

  /// No description provided for @onl_err_tender_required.
  ///
  /// In en, this message translates to:
  /// **'Pick how the money was collected.'**
  String get onl_err_tender_required;

  /// No description provided for @onl_err_menu_problems.
  ///
  /// In en, this message translates to:
  /// **'Some items have problems.'**
  String get onl_err_menu_problems;

  /// No description provided for @onl_err_settlement_overlap.
  ///
  /// In en, this message translates to:
  /// **'Another settlement of this channel already covers part of this period.'**
  String get onl_err_settlement_overlap;

  /// No description provided for @onl_err_secret_key.
  ///
  /// In en, this message translates to:
  /// **'The server has no key to store secrets with, so the API key can’t be saved. Ask your administrator to set CHANNEL_SECRET_KEY.'**
  String get onl_err_secret_key;

  /// No description provided for @onl_err_simulator_disabled.
  ///
  /// In en, this message translates to:
  /// **'The simulator only works on a channel that uses the Mock provider.'**
  String get onl_err_simulator_disabled;

  /// No description provided for @onl_err_auto_accept_user.
  ///
  /// In en, this message translates to:
  /// **'Pick the cashier who is recorded on auto-accepted orders.'**
  String get onl_err_auto_accept_user;

  /// No description provided for @onl_err_hours.
  ///
  /// In en, this message translates to:
  /// **'Opening hours must look like 11:00 to 23:30.'**
  String get onl_err_hours;

  /// No description provided for @onl_err_pincode.
  ///
  /// In en, this message translates to:
  /// **'A pincode has 6 digits.'**
  String get onl_err_pincode;

  /// No description provided for @onl_err_channel_exists.
  ///
  /// In en, this message translates to:
  /// **'This channel is already set up.'**
  String get onl_err_channel_exists;

  /// No description provided for @onl_err_field_not_for_channel.
  ///
  /// In en, this message translates to:
  /// **'One of these settings does not apply to this channel.'**
  String get onl_err_field_not_for_channel;

  /// No description provided for @onl_kind_swiggy.
  ///
  /// In en, this message translates to:
  /// **'Swiggy'**
  String get onl_kind_swiggy;

  /// No description provided for @onl_kind_zomato.
  ///
  /// In en, this message translates to:
  /// **'Zomato'**
  String get onl_kind_zomato;

  /// No description provided for @onl_kind_own.
  ///
  /// In en, this message translates to:
  /// **'Own ordering'**
  String get onl_kind_own;

  /// No description provided for @onl_channel_pos.
  ///
  /// In en, this message translates to:
  /// **'POS'**
  String get onl_channel_pos;

  /// No description provided for @onl_channel_qr.
  ///
  /// In en, this message translates to:
  /// **'QR menu'**
  String get onl_channel_qr;

  /// No description provided for @onl_channel_kiosk.
  ///
  /// In en, this message translates to:
  /// **'Kiosk'**
  String get onl_channel_kiosk;

  /// No description provided for @onl_channel_delivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery apps'**
  String get onl_channel_delivery;

  /// No description provided for @onl_status_placed.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get onl_status_placed;

  /// No description provided for @onl_status_acknowledged.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get onl_status_acknowledged;

  /// No description provided for @onl_status_food_ready.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get onl_status_food_ready;

  /// No description provided for @onl_status_dispatched.
  ///
  /// In en, this message translates to:
  /// **'Out for delivery'**
  String get onl_status_dispatched;

  /// No description provided for @onl_status_completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get onl_status_completed;

  /// No description provided for @onl_status_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get onl_status_cancelled;

  /// No description provided for @onl_reason_item_out_of_stock.
  ///
  /// In en, this message translates to:
  /// **'Item out of stock'**
  String get onl_reason_item_out_of_stock;

  /// No description provided for @onl_reason_store_closed.
  ///
  /// In en, this message translates to:
  /// **'Store closed'**
  String get onl_reason_store_closed;

  /// No description provided for @onl_reason_store_busy.
  ///
  /// In en, this message translates to:
  /// **'Store too busy'**
  String get onl_reason_store_busy;

  /// No description provided for @onl_reason_rider_not_available.
  ///
  /// In en, this message translates to:
  /// **'No rider available'**
  String get onl_reason_rider_not_available;

  /// No description provided for @onl_reason_out_of_delivery_radius.
  ///
  /// In en, this message translates to:
  /// **'Out of delivery area'**
  String get onl_reason_out_of_delivery_radius;

  /// No description provided for @onl_reason_connectivity_issue.
  ///
  /// In en, this message translates to:
  /// **'Connectivity issue'**
  String get onl_reason_connectivity_issue;

  /// No description provided for @onl_reason_total_mismatch.
  ///
  /// In en, this message translates to:
  /// **'Total doesn’t match'**
  String get onl_reason_total_mismatch;

  /// No description provided for @onl_reason_invalid_item.
  ///
  /// In en, this message translates to:
  /// **'Item not on our menu'**
  String get onl_reason_invalid_item;

  /// No description provided for @onl_reason_option_out_of_stock.
  ///
  /// In en, this message translates to:
  /// **'Option out of stock'**
  String get onl_reason_option_out_of_stock;

  /// No description provided for @onl_reason_invalid_option.
  ///
  /// In en, this message translates to:
  /// **'Option not on our menu'**
  String get onl_reason_invalid_option;

  /// No description provided for @onl_reason_unspecified.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get onl_reason_unspecified;

  /// No description provided for @onl_reason_hint.
  ///
  /// In en, this message translates to:
  /// **'Pick the reason. The platform or the customer is told.'**
  String get onl_reason_hint;

  /// No description provided for @onl_reason_note.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get onl_reason_note;

  /// No description provided for @onl_unmatched_unknown_item.
  ///
  /// In en, this message translates to:
  /// **'Not on our menu'**
  String get onl_unmatched_unknown_item;

  /// No description provided for @onl_unmatched_unknown_option.
  ///
  /// In en, this message translates to:
  /// **'Option not on our menu'**
  String get onl_unmatched_unknown_option;

  /// No description provided for @onl_unmatched_not_on_channel.
  ///
  /// In en, this message translates to:
  /// **'Not listed for this channel'**
  String get onl_unmatched_not_on_channel;

  /// No description provided for @onl_unmatched_liquor.
  ///
  /// In en, this message translates to:
  /// **'Liquor is never sold online'**
  String get onl_unmatched_liquor;

  /// No description provided for @onl_pay_prepaid.
  ///
  /// In en, this message translates to:
  /// **'Paid on the platform'**
  String get onl_pay_prepaid;

  /// No description provided for @onl_pay_at_pickup.
  ///
  /// In en, this message translates to:
  /// **'Pay at pickup'**
  String get onl_pay_at_pickup;

  /// No description provided for @onl_pay_cod.
  ///
  /// In en, this message translates to:
  /// **'Cash on delivery'**
  String get onl_pay_cod;

  /// No description provided for @onl_pay_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI on delivery'**
  String get onl_pay_upi;

  /// No description provided for @onl_round_none.
  ///
  /// In en, this message translates to:
  /// **'No rounding'**
  String get onl_round_none;

  /// No description provided for @onl_round_1.
  ///
  /// In en, this message translates to:
  /// **'Nearest ₹1'**
  String get onl_round_1;

  /// No description provided for @onl_round_5.
  ///
  /// In en, this message translates to:
  /// **'Nearest ₹5'**
  String get onl_round_5;

  /// No description provided for @onl_round_10.
  ///
  /// In en, this message translates to:
  /// **'Nearest ₹10'**
  String get onl_round_10;

  /// No description provided for @onl_problem_no_image.
  ///
  /// In en, this message translates to:
  /// **'No image'**
  String get onl_problem_no_image;

  /// No description provided for @onl_problem_no_food_type.
  ///
  /// In en, this message translates to:
  /// **'No food type'**
  String get onl_problem_no_food_type;

  /// No description provided for @onl_problem_no_category.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get onl_problem_no_category;

  /// No description provided for @onl_problem_liquor.
  ///
  /// In en, this message translates to:
  /// **'Liquor'**
  String get onl_problem_liquor;

  /// No description provided for @onl_food_veg.
  ///
  /// In en, this message translates to:
  /// **'Veg'**
  String get onl_food_veg;

  /// No description provided for @onl_food_non_veg.
  ///
  /// In en, this message translates to:
  /// **'Non-veg'**
  String get onl_food_non_veg;

  /// No description provided for @onl_food_egg.
  ///
  /// In en, this message translates to:
  /// **'Egg'**
  String get onl_food_egg;

  /// No description provided for @onl_food_none.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get onl_food_none;

  /// No description provided for @onl_provider_urbanpiper.
  ///
  /// In en, this message translates to:
  /// **'UrbanPiper'**
  String get onl_provider_urbanpiper;

  /// No description provided for @onl_provider_mock.
  ///
  /// In en, this message translates to:
  /// **'Mock (test)'**
  String get onl_provider_mock;

  /// No description provided for @onl_delivered_partner.
  ///
  /// In en, this message translates to:
  /// **'Platform rider'**
  String get onl_delivered_partner;

  /// No description provided for @onl_delivered_self.
  ///
  /// In en, this message translates to:
  /// **'Our own rider'**
  String get onl_delivered_self;

  /// No description provided for @onl_fulfilment_delivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get onl_fulfilment_delivery;

  /// No description provided for @onl_fulfilment_pickup.
  ///
  /// In en, this message translates to:
  /// **'Pickup'**
  String get onl_fulfilment_pickup;

  /// No description provided for @onl_day_mon.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get onl_day_mon;

  /// No description provided for @onl_day_tue.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get onl_day_tue;

  /// No description provided for @onl_day_wed.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get onl_day_wed;

  /// No description provided for @onl_day_thu.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get onl_day_thu;

  /// No description provided for @onl_day_fri.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get onl_day_fri;

  /// No description provided for @onl_day_sat.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get onl_day_sat;

  /// No description provided for @onl_day_sun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get onl_day_sun;

  /// No description provided for @onl_board_title.
  ///
  /// In en, this message translates to:
  /// **'Online orders'**
  String get onl_board_title;

  /// No description provided for @onl_simulate_order.
  ///
  /// In en, this message translates to:
  /// **'Simulate order'**
  String get onl_simulate_order;

  /// No description provided for @onl_col_new.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get onl_col_new;

  /// No description provided for @onl_col_preparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get onl_col_preparing;

  /// No description provided for @onl_col_ready.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get onl_col_ready;

  /// No description provided for @onl_col_out.
  ///
  /// In en, this message translates to:
  /// **'Out'**
  String get onl_col_out;

  /// No description provided for @onl_col_done.
  ///
  /// In en, this message translates to:
  /// **'Done today'**
  String get onl_col_done;

  /// No description provided for @onl_col_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here'**
  String get onl_col_empty;

  /// No description provided for @onl_needs_attention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get onl_needs_attention;

  /// No description provided for @onl_items_count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String onl_items_count(int count);

  /// No description provided for @onl_mark_ready.
  ///
  /// In en, this message translates to:
  /// **'Food ready'**
  String get onl_mark_ready;

  /// No description provided for @onl_dispatch.
  ///
  /// In en, this message translates to:
  /// **'Dispatch'**
  String get onl_dispatch;

  /// No description provided for @onl_handed_over.
  ///
  /// In en, this message translates to:
  /// **'Handed over'**
  String get onl_handed_over;

  /// No description provided for @onl_complete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get onl_complete;

  /// No description provided for @onl_cancel_order.
  ///
  /// In en, this message translates to:
  /// **'Cancel order'**
  String get onl_cancel_order;

  /// No description provided for @onl_map_item.
  ///
  /// In en, this message translates to:
  /// **'Map item'**
  String get onl_map_item;

  /// No description provided for @onl_toast_accepted.
  ///
  /// In en, this message translates to:
  /// **'{number} accepted. The kitchen has the ticket.'**
  String onl_toast_accepted(String number);

  /// No description provided for @onl_toast_rejected.
  ///
  /// In en, this message translates to:
  /// **'{number} rejected.'**
  String onl_toast_rejected(String number);

  /// No description provided for @onl_toast_cancelled.
  ///
  /// In en, this message translates to:
  /// **'{number} cancelled.'**
  String onl_toast_cancelled(String number);

  /// No description provided for @onl_toast_ready.
  ///
  /// In en, this message translates to:
  /// **'{number} marked ready.'**
  String onl_toast_ready(String number);

  /// No description provided for @onl_toast_dispatched.
  ///
  /// In en, this message translates to:
  /// **'{number} is out for delivery.'**
  String onl_toast_dispatched(String number);

  /// No description provided for @onl_toast_completed.
  ///
  /// In en, this message translates to:
  /// **'{number} completed.'**
  String onl_toast_completed(String number);

  /// No description provided for @onl_toast_mapped.
  ///
  /// In en, this message translates to:
  /// **'Item mapped.'**
  String get onl_toast_mapped;

  /// No description provided for @onl_toast_simulated.
  ///
  /// In en, this message translates to:
  /// **'Test order sent.'**
  String get onl_toast_simulated;

  /// No description provided for @onl_accept_title.
  ///
  /// In en, this message translates to:
  /// **'Accept order'**
  String get onl_accept_title;

  /// No description provided for @onl_accept_hint.
  ///
  /// In en, this message translates to:
  /// **'The kitchen gets the ticket now. The platform is told how long it will take.'**
  String get onl_accept_hint;

  /// No description provided for @onl_accept_minutes_error.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number of minutes from 1 to 240.'**
  String get onl_accept_minutes_error;

  /// No description provided for @onl_reject_title.
  ///
  /// In en, this message translates to:
  /// **'Reject {number}'**
  String onl_reject_title(String number);

  /// No description provided for @onl_cancel_title.
  ///
  /// In en, this message translates to:
  /// **'Cancel {number}'**
  String onl_cancel_title(String number);

  /// No description provided for @onl_dispatch_title.
  ///
  /// In en, this message translates to:
  /// **'Dispatch order'**
  String get onl_dispatch_title;

  /// No description provided for @onl_dispatch_hint_self.
  ///
  /// In en, this message translates to:
  /// **'Enter the rider who takes this order.'**
  String get onl_dispatch_hint_self;

  /// No description provided for @onl_dispatch_hint_partner.
  ///
  /// In en, this message translates to:
  /// **'Confirm the platform’s rider has picked the order up.'**
  String get onl_dispatch_hint_partner;

  /// No description provided for @onl_rider_name.
  ///
  /// In en, this message translates to:
  /// **'Rider name'**
  String get onl_rider_name;

  /// No description provided for @onl_rider_phone.
  ///
  /// In en, this message translates to:
  /// **'Rider phone'**
  String get onl_rider_phone;

  /// No description provided for @onl_complete_title.
  ///
  /// In en, this message translates to:
  /// **'Complete order'**
  String get onl_complete_title;

  /// No description provided for @onl_complete_hint.
  ///
  /// In en, this message translates to:
  /// **'How was the money collected?'**
  String get onl_complete_hint;

  /// No description provided for @onl_tender_cash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get onl_tender_cash;

  /// No description provided for @onl_tender_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get onl_tender_upi;

  /// No description provided for @onl_map_title.
  ///
  /// In en, this message translates to:
  /// **'Map item'**
  String get onl_map_title;

  /// No description provided for @onl_map_hint.
  ///
  /// In en, this message translates to:
  /// **'Which of our products is “{name}”?'**
  String onl_map_hint(String name);

  /// No description provided for @onl_map_search.
  ///
  /// In en, this message translates to:
  /// **'Search products'**
  String get onl_map_search;

  /// No description provided for @onl_map_variant.
  ///
  /// In en, this message translates to:
  /// **'Variant'**
  String get onl_map_variant;

  /// No description provided for @onl_map_confirm.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get onl_map_confirm;

  /// No description provided for @onl_sim_title.
  ///
  /// In en, this message translates to:
  /// **'Simulate a platform order'**
  String get onl_sim_title;

  /// No description provided for @onl_sim_hint.
  ///
  /// In en, this message translates to:
  /// **'Sends a test order as if the platform had. Works on channels that use the Mock provider.'**
  String get onl_sim_hint;

  /// No description provided for @onl_sim_channel.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get onl_sim_channel;

  /// No description provided for @onl_sim_delivered_by.
  ///
  /// In en, this message translates to:
  /// **'Delivered by'**
  String get onl_sim_delivered_by;

  /// No description provided for @onl_sim_instructions.
  ///
  /// In en, this message translates to:
  /// **'Instructions'**
  String get onl_sim_instructions;

  /// No description provided for @onl_sim_unknown_item.
  ///
  /// In en, this message translates to:
  /// **'Include an item that is not on our menu'**
  String get onl_sim_unknown_item;

  /// No description provided for @onl_sim_send.
  ///
  /// In en, this message translates to:
  /// **'Send test order'**
  String get onl_sim_send;

  /// No description provided for @onl_sim_rider.
  ///
  /// In en, this message translates to:
  /// **'Platform: rider picked up'**
  String get onl_sim_rider;

  /// No description provided for @onl_sim_rider_name.
  ///
  /// In en, this message translates to:
  /// **'Test rider'**
  String get onl_sim_rider_name;

  /// No description provided for @onl_sim_completed.
  ///
  /// In en, this message translates to:
  /// **'Platform: completed'**
  String get onl_sim_completed;

  /// No description provided for @onl_sim_customer_cancel.
  ///
  /// In en, this message translates to:
  /// **'Platform: customer cancelled'**
  String get onl_sim_customer_cancel;

  /// No description provided for @onl_drawer_items.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get onl_drawer_items;

  /// No description provided for @onl_drawer_totals.
  ///
  /// In en, this message translates to:
  /// **'Totals'**
  String get onl_drawer_totals;

  /// No description provided for @onl_drawer_customer.
  ///
  /// In en, this message translates to:
  /// **'Customer and delivery'**
  String get onl_drawer_customer;

  /// No description provided for @onl_drawer_timeline.
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get onl_drawer_timeline;

  /// No description provided for @onl_drawer_simulator.
  ///
  /// In en, this message translates to:
  /// **'Simulator'**
  String get onl_drawer_simulator;

  /// No description provided for @onl_attention_banner.
  ///
  /// In en, this message translates to:
  /// **'{count} items aren’t matched to our menu. Map them, or reject the order.'**
  String onl_attention_banner(int count);

  /// No description provided for @onl_subtotal.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get onl_subtotal;

  /// No description provided for @onl_packaging.
  ///
  /// In en, this message translates to:
  /// **'Packaging'**
  String get onl_packaging;

  /// No description provided for @onl_delivery_fee.
  ///
  /// In en, this message translates to:
  /// **'Delivery fee'**
  String get onl_delivery_fee;

  /// No description provided for @onl_discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get onl_discount;

  /// No description provided for @onl_tax.
  ///
  /// In en, this message translates to:
  /// **'GST'**
  String get onl_tax;

  /// No description provided for @onl_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get onl_total;

  /// No description provided for @onl_eco_tax_note.
  ///
  /// In en, this message translates to:
  /// **'GST paid by e-commerce operator (§9(5)). No tax invoice from us.'**
  String get onl_eco_tax_note;

  /// No description provided for @onl_customer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get onl_customer;

  /// No description provided for @onl_phone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get onl_phone;

  /// No description provided for @onl_address.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get onl_address;

  /// No description provided for @onl_payment.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get onl_payment;

  /// No description provided for @onl_instructions.
  ///
  /// In en, this message translates to:
  /// **'Instructions'**
  String get onl_instructions;

  /// No description provided for @onl_otp.
  ///
  /// In en, this message translates to:
  /// **'Pickup OTP'**
  String get onl_otp;

  /// No description provided for @onl_rider.
  ///
  /// In en, this message translates to:
  /// **'Rider'**
  String get onl_rider;

  /// No description provided for @onl_banner_text.
  ///
  /// In en, this message translates to:
  /// **'New online orders waiting: {count} · oldest has {left} left'**
  String onl_banner_text(int count, String left);

  /// No description provided for @onl_banner_open.
  ///
  /// In en, this message translates to:
  /// **'Open board'**
  String get onl_banner_open;

  /// No description provided for @onl_nav_badge_label.
  ///
  /// In en, this message translates to:
  /// **'{count} online orders waiting'**
  String onl_nav_badge_label(int count);

  /// No description provided for @onl_settings_title.
  ///
  /// In en, this message translates to:
  /// **'Online channels'**
  String get onl_settings_title;

  /// No description provided for @onl_set_not_set_up.
  ///
  /// In en, this message translates to:
  /// **'Not set up for this outlet yet.'**
  String get onl_set_not_set_up;

  /// No description provided for @onl_set_set_up.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get onl_set_set_up;

  /// No description provided for @onl_set_saved.
  ///
  /// In en, this message translates to:
  /// **'{channel} saved.'**
  String onl_set_saved(String channel);

  /// No description provided for @onl_set_enabled.
  ///
  /// In en, this message translates to:
  /// **'Take orders from this channel'**
  String get onl_set_enabled;

  /// No description provided for @onl_set_enabled_hint.
  ///
  /// In en, this message translates to:
  /// **'Off keeps the channel configured but ignores its orders.'**
  String get onl_set_enabled_hint;

  /// No description provided for @onl_set_enabled_own_hint.
  ///
  /// In en, this message translates to:
  /// **'Off turns the public ordering page off.'**
  String get onl_set_enabled_own_hint;

  /// No description provided for @onl_set_provider.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get onl_set_provider;

  /// No description provided for @onl_set_store_ref.
  ///
  /// In en, this message translates to:
  /// **'Store reference'**
  String get onl_set_store_ref;

  /// No description provided for @onl_set_store_ref_hint.
  ///
  /// In en, this message translates to:
  /// **'Your store id at the provider. Leave blank to use the outlet code.'**
  String get onl_set_store_ref_hint;

  /// No description provided for @onl_set_section_accept.
  ///
  /// In en, this message translates to:
  /// **'Accepting orders'**
  String get onl_set_section_accept;

  /// No description provided for @onl_set_auto_accept.
  ///
  /// In en, this message translates to:
  /// **'Accept new orders automatically'**
  String get onl_set_auto_accept;

  /// No description provided for @onl_set_auto_accept_hint.
  ///
  /// In en, this message translates to:
  /// **'Orders with an unknown item still wait for you.'**
  String get onl_set_auto_accept_hint;

  /// No description provided for @onl_set_auto_user.
  ///
  /// In en, this message translates to:
  /// **'Cashier recorded on auto-accepted orders'**
  String get onl_set_auto_user;

  /// No description provided for @onl_set_auto_user_required.
  ///
  /// In en, this message translates to:
  /// **'Pick a cashier.'**
  String get onl_set_auto_user_required;

  /// No description provided for @onl_set_accept_within.
  ///
  /// In en, this message translates to:
  /// **'Accept within (minutes)'**
  String get onl_set_accept_within;

  /// No description provided for @onl_set_auto_ready.
  ///
  /// In en, this message translates to:
  /// **'Mark ready when the kitchen bumps every ticket'**
  String get onl_set_auto_ready;

  /// No description provided for @onl_set_auto_ready_hint.
  ///
  /// In en, this message translates to:
  /// **'Tells the platform food is ready without a tap.'**
  String get onl_set_auto_ready_hint;

  /// No description provided for @onl_set_section_prices.
  ///
  /// In en, this message translates to:
  /// **'Prices'**
  String get onl_set_section_prices;

  /// No description provided for @onl_set_markup.
  ///
  /// In en, this message translates to:
  /// **'Price markup (%)'**
  String get onl_set_markup;

  /// No description provided for @onl_set_markup_hint.
  ///
  /// In en, this message translates to:
  /// **'Added to the outlet price for this channel.'**
  String get onl_set_markup_hint;

  /// No description provided for @onl_set_rounding.
  ///
  /// In en, this message translates to:
  /// **'Round prices to'**
  String get onl_set_rounding;

  /// No description provided for @onl_set_section_own.
  ///
  /// In en, this message translates to:
  /// **'Own ordering'**
  String get onl_set_section_own;

  /// No description provided for @onl_set_pickup.
  ///
  /// In en, this message translates to:
  /// **'Pickup'**
  String get onl_set_pickup;

  /// No description provided for @onl_set_delivery.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get onl_set_delivery;

  /// No description provided for @onl_set_pincodes.
  ///
  /// In en, this message translates to:
  /// **'Delivery pincodes'**
  String get onl_set_pincodes;

  /// No description provided for @onl_set_pincode_add.
  ///
  /// In en, this message translates to:
  /// **'Add a pincode'**
  String get onl_set_pincode_add;

  /// No description provided for @onl_set_pincode_add_button.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get onl_set_pincode_add_button;

  /// No description provided for @onl_set_pincode_invalid.
  ///
  /// In en, this message translates to:
  /// **'A pincode has 6 digits.'**
  String get onl_set_pincode_invalid;

  /// No description provided for @onl_set_pins_required.
  ///
  /// In en, this message translates to:
  /// **'Add at least one delivery pincode.'**
  String get onl_set_pins_required;

  /// No description provided for @onl_set_modes_required.
  ///
  /// In en, this message translates to:
  /// **'Turn on pickup, delivery or both.'**
  String get onl_set_modes_required;

  /// No description provided for @onl_set_free_above.
  ///
  /// In en, this message translates to:
  /// **'Free delivery above'**
  String get onl_set_free_above;

  /// No description provided for @onl_set_free_above_hint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to always charge.'**
  String get onl_set_free_above_hint;

  /// No description provided for @onl_set_min_order.
  ///
  /// In en, this message translates to:
  /// **'Minimum order'**
  String get onl_set_min_order;

  /// No description provided for @onl_set_packaging.
  ///
  /// In en, this message translates to:
  /// **'Packaging charge'**
  String get onl_set_packaging;

  /// No description provided for @onl_set_packaging_hint.
  ///
  /// In en, this message translates to:
  /// **'Per order.'**
  String get onl_set_packaging_hint;

  /// No description provided for @onl_set_delivery_minutes.
  ///
  /// In en, this message translates to:
  /// **'Delivery time (minutes)'**
  String get onl_set_delivery_minutes;

  /// No description provided for @onl_set_schedule_days.
  ///
  /// In en, this message translates to:
  /// **'Schedule ahead (days)'**
  String get onl_set_schedule_days;

  /// No description provided for @onl_set_schedule_days_hint.
  ///
  /// In en, this message translates to:
  /// **'0 means ASAP only.'**
  String get onl_set_schedule_days_hint;

  /// No description provided for @onl_set_public_link.
  ///
  /// In en, this message translates to:
  /// **'Public ordering link'**
  String get onl_set_public_link;

  /// No description provided for @onl_set_section_hours.
  ///
  /// In en, this message translates to:
  /// **'Opening hours'**
  String get onl_set_section_hours;

  /// No description provided for @onl_set_hours_custom.
  ///
  /// In en, this message translates to:
  /// **'Set opening hours'**
  String get onl_set_hours_custom;

  /// No description provided for @onl_set_hours_hint.
  ///
  /// In en, this message translates to:
  /// **'Off means open whenever the channel is on. A closing time before the opening time runs past midnight.'**
  String get onl_set_hours_hint;

  /// No description provided for @onl_set_opens.
  ///
  /// In en, this message translates to:
  /// **'Opens'**
  String get onl_set_opens;

  /// No description provided for @onl_set_closes.
  ///
  /// In en, this message translates to:
  /// **'Closes'**
  String get onl_set_closes;

  /// No description provided for @onl_set_closed_day.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get onl_set_closed_day;

  /// No description provided for @onl_set_section_pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get onl_set_section_pause;

  /// No description provided for @onl_set_not_paused.
  ///
  /// In en, this message translates to:
  /// **'Taking orders.'**
  String get onl_set_not_paused;

  /// No description provided for @onl_set_paused_until.
  ///
  /// In en, this message translates to:
  /// **'Paused until {time}'**
  String onl_set_paused_until(String time);

  /// No description provided for @onl_set_pause_for.
  ///
  /// In en, this message translates to:
  /// **'Pause {minutes} min'**
  String onl_set_pause_for(int minutes);

  /// No description provided for @onl_set_paused.
  ///
  /// In en, this message translates to:
  /// **'Paused for {minutes} minutes.'**
  String onl_set_paused(int minutes);

  /// No description provided for @onl_set_resume.
  ///
  /// In en, this message translates to:
  /// **'Resume now'**
  String get onl_set_resume;

  /// No description provided for @onl_set_resumed.
  ///
  /// In en, this message translates to:
  /// **'Taking orders again.'**
  String get onl_set_resumed;

  /// No description provided for @onl_set_err_amount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount like 40 or 40.50.'**
  String get onl_set_err_amount;

  /// No description provided for @onl_set_err_percent.
  ///
  /// In en, this message translates to:
  /// **'Enter a percentage from 0 to 100.'**
  String get onl_set_err_percent;

  /// No description provided for @onl_set_err_time.
  ///
  /// In en, this message translates to:
  /// **'Use 24-hour time like 11:00.'**
  String get onl_set_err_time;

  /// No description provided for @onl_set_err_days.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number of days from 0 to 14.'**
  String get onl_set_err_days;

  /// No description provided for @onl_set_err_minutes.
  ///
  /// In en, this message translates to:
  /// **'Enter whole minutes from {min} to {max}.'**
  String onl_set_err_minutes(int min, int max);

  /// No description provided for @onl_cred_title.
  ///
  /// In en, this message translates to:
  /// **'UrbanPiper credentials'**
  String get onl_cred_title;

  /// No description provided for @onl_cred_hint.
  ///
  /// In en, this message translates to:
  /// **'One set for the whole company. Paste the webhook URL below into the UrbanPiper dashboard.'**
  String get onl_cred_hint;

  /// No description provided for @onl_cred_username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get onl_cred_username;

  /// No description provided for @onl_cred_api_key.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get onl_cred_api_key;

  /// No description provided for @onl_cred_api_key_saved.
  ///
  /// In en, this message translates to:
  /// **'Saved. Type to replace.'**
  String get onl_cred_api_key_saved;

  /// No description provided for @onl_cred_api_key_hint.
  ///
  /// In en, this message translates to:
  /// **'Never shown again once saved.'**
  String get onl_cred_api_key_hint;

  /// No description provided for @onl_cred_biz_id.
  ///
  /// In en, this message translates to:
  /// **'Business id'**
  String get onl_cred_biz_id;

  /// No description provided for @onl_cred_webhook.
  ///
  /// In en, this message translates to:
  /// **'Webhook URL'**
  String get onl_cred_webhook;

  /// No description provided for @onl_cred_rotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate URL'**
  String get onl_cred_rotate;

  /// No description provided for @onl_cred_rotate_title.
  ///
  /// In en, this message translates to:
  /// **'Rotate the webhook URL?'**
  String get onl_cred_rotate_title;

  /// No description provided for @onl_cred_rotate_message.
  ///
  /// In en, this message translates to:
  /// **'The old URL stops working. You must paste the new one into the UrbanPiper dashboard.'**
  String get onl_cred_rotate_message;

  /// No description provided for @onl_cred_rotated.
  ///
  /// In en, this message translates to:
  /// **'New webhook URL ready. Paste it into UrbanPiper.'**
  String get onl_cred_rotated;

  /// No description provided for @onl_cred_saved.
  ///
  /// In en, this message translates to:
  /// **'Credentials saved.'**
  String get onl_cred_saved;

  /// No description provided for @onl_menu_title.
  ///
  /// In en, this message translates to:
  /// **'Channel menu'**
  String get onl_menu_title;

  /// No description provided for @onl_menu_channel.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get onl_menu_channel;

  /// No description provided for @onl_menu_tab_menu.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get onl_menu_tab_menu;

  /// No description provided for @onl_menu_tab_log.
  ///
  /// In en, this message translates to:
  /// **'Sync log'**
  String get onl_menu_tab_log;

  /// No description provided for @onl_menu_no_channels.
  ///
  /// In en, this message translates to:
  /// **'No channels yet'**
  String get onl_menu_no_channels;

  /// No description provided for @onl_menu_no_channels_hint.
  ///
  /// In en, this message translates to:
  /// **'Set up Swiggy, Zomato or own ordering under Settings, Online channels.'**
  String get onl_menu_no_channels_hint;

  /// No description provided for @onl_menu_summary.
  ///
  /// In en, this message translates to:
  /// **'Listed: {listed} · With problems: {problems}'**
  String onl_menu_summary(int listed, int problems);

  /// No description provided for @onl_menu_problems_only.
  ///
  /// In en, this message translates to:
  /// **'Problems only'**
  String get onl_menu_problems_only;

  /// No description provided for @onl_menu_empty.
  ///
  /// In en, this message translates to:
  /// **'No items on this channel.'**
  String get onl_menu_empty;

  /// No description provided for @onl_menu_no_problems.
  ///
  /// In en, this message translates to:
  /// **'No problems. Every item is ready to publish.'**
  String get onl_menu_no_problems;

  /// No description provided for @onl_menu_col_item.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get onl_menu_col_item;

  /// No description provided for @onl_menu_col_outlet_price.
  ///
  /// In en, this message translates to:
  /// **'Outlet price'**
  String get onl_menu_col_outlet_price;

  /// No description provided for @onl_menu_col_channel_price.
  ///
  /// In en, this message translates to:
  /// **'Channel price'**
  String get onl_menu_col_channel_price;

  /// No description provided for @onl_menu_col_listed.
  ///
  /// In en, this message translates to:
  /// **'Listed'**
  String get onl_menu_col_listed;

  /// No description provided for @onl_menu_col_problems.
  ///
  /// In en, this message translates to:
  /// **'Problems'**
  String get onl_menu_col_problems;

  /// No description provided for @onl_menu_outlet_price.
  ///
  /// In en, this message translates to:
  /// **'Outlet {price}'**
  String onl_menu_outlet_price(String price);

  /// No description provided for @onl_menu_pending.
  ///
  /// In en, this message translates to:
  /// **'{count} unsaved changes'**
  String onl_menu_pending(int count);

  /// No description provided for @onl_menu_publish_hint.
  ///
  /// In en, this message translates to:
  /// **'Publishing sends the saved menu to the platform.'**
  String get onl_menu_publish_hint;

  /// No description provided for @onl_menu_saved.
  ///
  /// In en, this message translates to:
  /// **'{count} changes saved.'**
  String onl_menu_saved(int count);

  /// No description provided for @onl_menu_publish.
  ///
  /// In en, this message translates to:
  /// **'Publish menu'**
  String get onl_menu_publish;

  /// No description provided for @onl_menu_published.
  ///
  /// In en, this message translates to:
  /// **'Menu publish queued. Watch the Sync log.'**
  String get onl_menu_published;

  /// No description provided for @onl_menu_force_title.
  ///
  /// In en, this message translates to:
  /// **'Some items have problems'**
  String get onl_menu_force_title;

  /// No description provided for @onl_menu_force_message.
  ///
  /// In en, this message translates to:
  /// **'{count} items will be left out of the menu until they are fixed:'**
  String onl_menu_force_message(int count);

  /// No description provided for @onl_menu_force_confirm.
  ///
  /// In en, this message translates to:
  /// **'Publish anyway'**
  String get onl_menu_force_confirm;

  /// No description provided for @onl_sync_empty.
  ///
  /// In en, this message translates to:
  /// **'No sync calls yet.'**
  String get onl_sync_empty;

  /// No description provided for @onl_sync_retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get onl_sync_retry;

  /// No description provided for @onl_sync_retried.
  ///
  /// In en, this message translates to:
  /// **'Queued to retry.'**
  String get onl_sync_retried;

  /// No description provided for @onl_sync_attempts.
  ///
  /// In en, this message translates to:
  /// **'Attempts: {count}'**
  String onl_sync_attempts(int count);

  /// No description provided for @onl_sync_kind_order_status.
  ///
  /// In en, this message translates to:
  /// **'Order status'**
  String get onl_sync_kind_order_status;

  /// No description provided for @onl_sync_kind_menu_publish.
  ///
  /// In en, this message translates to:
  /// **'Menu publish'**
  String get onl_sync_kind_menu_publish;

  /// No description provided for @onl_sync_kind_item_toggle.
  ///
  /// In en, this message translates to:
  /// **'Item on or off'**
  String get onl_sync_kind_item_toggle;

  /// No description provided for @onl_sync_kind_store_toggle.
  ///
  /// In en, this message translates to:
  /// **'Store on or off'**
  String get onl_sync_kind_store_toggle;

  /// No description provided for @onl_sync_pending.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get onl_sync_pending;

  /// No description provided for @onl_sync_sent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get onl_sync_sent;

  /// No description provided for @onl_sync_confirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get onl_sync_confirmed;

  /// No description provided for @onl_sync_failed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get onl_sync_failed;

  /// No description provided for @onl_st_title.
  ///
  /// In en, this message translates to:
  /// **'Settlements'**
  String get onl_st_title;

  /// No description provided for @onl_st_new.
  ///
  /// In en, this message translates to:
  /// **'New settlement'**
  String get onl_st_new;

  /// No description provided for @onl_st_empty.
  ///
  /// In en, this message translates to:
  /// **'No settlements yet'**
  String get onl_st_empty;

  /// No description provided for @onl_st_empty_hint.
  ///
  /// In en, this message translates to:
  /// **'Enter a platform’s payout statement to match it against its orders.'**
  String get onl_st_empty_hint;

  /// No description provided for @onl_st_no_channels.
  ///
  /// In en, this message translates to:
  /// **'Set up Swiggy or Zomato first.'**
  String get onl_st_no_channels;

  /// No description provided for @onl_st_all_channels.
  ///
  /// In en, this message translates to:
  /// **'All channels'**
  String get onl_st_all_channels;

  /// No description provided for @onl_st_channel.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get onl_st_channel;

  /// No description provided for @onl_st_new_title.
  ///
  /// In en, this message translates to:
  /// **'New settlement'**
  String get onl_st_new_title;

  /// No description provided for @onl_st_edit_title.
  ///
  /// In en, this message translates to:
  /// **'Edit {number}'**
  String onl_st_edit_title(String number);

  /// No description provided for @onl_st_hint.
  ///
  /// In en, this message translates to:
  /// **'Pick the platform and the period on its payout statement, preview the orders, then enter the statement’s amounts.'**
  String get onl_st_hint;

  /// No description provided for @onl_st_from.
  ///
  /// In en, this message translates to:
  /// **'Period from'**
  String get onl_st_from;

  /// No description provided for @onl_st_to.
  ///
  /// In en, this message translates to:
  /// **'Period to'**
  String get onl_st_to;

  /// No description provided for @onl_st_payout_date.
  ///
  /// In en, this message translates to:
  /// **'Payout date'**
  String get onl_st_payout_date;

  /// No description provided for @onl_st_reference.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get onl_st_reference;

  /// No description provided for @onl_st_reference_hint.
  ///
  /// In en, this message translates to:
  /// **'UTR or statement id.'**
  String get onl_st_reference_hint;

  /// No description provided for @onl_st_preview.
  ///
  /// In en, this message translates to:
  /// **'Preview orders'**
  String get onl_st_preview;

  /// No description provided for @onl_st_expected.
  ///
  /// In en, this message translates to:
  /// **'Expected from {count} completed orders: {amount}'**
  String onl_st_expected(int count, String amount);

  /// No description provided for @onl_st_amounts.
  ///
  /// In en, this message translates to:
  /// **'From the payout statement'**
  String get onl_st_amounts;

  /// No description provided for @onl_st_commission.
  ///
  /// In en, this message translates to:
  /// **'Commission'**
  String get onl_st_commission;

  /// No description provided for @onl_st_commission_gst.
  ///
  /// In en, this message translates to:
  /// **'GST on commission'**
  String get onl_st_commission_gst;

  /// No description provided for @onl_st_tds.
  ///
  /// In en, this message translates to:
  /// **'TDS'**
  String get onl_st_tds;

  /// No description provided for @onl_st_other.
  ///
  /// In en, this message translates to:
  /// **'Other deductions'**
  String get onl_st_other;

  /// No description provided for @onl_st_other_note.
  ///
  /// In en, this message translates to:
  /// **'Note on other deductions'**
  String get onl_st_other_note;

  /// No description provided for @onl_st_adjustments.
  ///
  /// In en, this message translates to:
  /// **'Adjustments'**
  String get onl_st_adjustments;

  /// No description provided for @onl_st_adjustments_hint.
  ///
  /// In en, this message translates to:
  /// **'Extra paid by the platform.'**
  String get onl_st_adjustments_hint;

  /// No description provided for @onl_st_payout.
  ///
  /// In en, this message translates to:
  /// **'Payout received'**
  String get onl_st_payout;

  /// No description provided for @onl_st_difference.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get onl_st_difference;

  /// No description provided for @onl_st_difference_hint.
  ///
  /// In en, this message translates to:
  /// **'The payout does not match the orders. Posting puts the difference in Suspense for you to clear.'**
  String get onl_st_difference_hint;

  /// No description provided for @onl_st_save_draft.
  ///
  /// In en, this message translates to:
  /// **'Save as draft'**
  String get onl_st_save_draft;

  /// No description provided for @onl_st_saved.
  ///
  /// In en, this message translates to:
  /// **'{number} saved as a draft.'**
  String onl_st_saved(String number);

  /// No description provided for @onl_st_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get onl_st_edit;

  /// No description provided for @onl_st_post.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get onl_st_post;

  /// No description provided for @onl_st_post_title.
  ///
  /// In en, this message translates to:
  /// **'Post {number}?'**
  String onl_st_post_title(String number);

  /// No description provided for @onl_st_post_message.
  ///
  /// In en, this message translates to:
  /// **'This writes the settlement to the books.'**
  String get onl_st_post_message;

  /// No description provided for @onl_st_post_message_diff.
  ///
  /// In en, this message translates to:
  /// **'This writes the settlement to the books. The difference of {difference} goes to Suspense.'**
  String onl_st_post_message_diff(String difference);

  /// No description provided for @onl_st_posted.
  ///
  /// In en, this message translates to:
  /// **'{number} posted.'**
  String onl_st_posted(String number);

  /// No description provided for @onl_st_void.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get onl_st_void;

  /// No description provided for @onl_st_void_title.
  ///
  /// In en, this message translates to:
  /// **'Void {number}?'**
  String onl_st_void_title(String number);

  /// No description provided for @onl_st_void_message.
  ///
  /// In en, this message translates to:
  /// **'The settlement is cancelled.'**
  String get onl_st_void_message;

  /// No description provided for @onl_st_void_message_posted.
  ///
  /// In en, this message translates to:
  /// **'The journal is reversed and the settlement is cancelled.'**
  String get onl_st_void_message_posted;

  /// No description provided for @onl_st_voided.
  ///
  /// In en, this message translates to:
  /// **'{number} voided.'**
  String onl_st_voided(String number);

  /// No description provided for @onl_st_err_date.
  ///
  /// In en, this message translates to:
  /// **'Use a date like 2026-12-07.'**
  String get onl_st_err_date;

  /// No description provided for @onl_st_err_period.
  ///
  /// In en, this message translates to:
  /// **'Enter a period where the end is not before the start.'**
  String get onl_st_err_period;

  /// No description provided for @onl_st_row_orders.
  ///
  /// In en, this message translates to:
  /// **'Orders: {count} · expected {amount}'**
  String onl_st_row_orders(int count, String amount);

  /// No description provided for @onl_st_row_commission.
  ///
  /// In en, this message translates to:
  /// **'Commission {amount}'**
  String onl_st_row_commission(String amount);

  /// No description provided for @onl_st_row_payout.
  ///
  /// In en, this message translates to:
  /// **'Payout {amount}'**
  String onl_st_row_payout(String amount);

  /// No description provided for @onl_st_row_difference.
  ///
  /// In en, this message translates to:
  /// **'Difference {amount}'**
  String onl_st_row_difference(String amount);

  /// No description provided for @onl_settle_status_draft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get onl_settle_status_draft;

  /// No description provided for @onl_settle_status_posted.
  ///
  /// In en, this message translates to:
  /// **'Posted'**
  String get onl_settle_status_posted;

  /// No description provided for @onl_settle_status_void.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get onl_settle_status_void;

  /// No description provided for @onl_pe_title.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get onl_pe_title;

  /// No description provided for @onl_pe_hint.
  ///
  /// In en, this message translates to:
  /// **'Where this product is sold. Liquor is never sold on delivery apps.'**
  String get onl_pe_hint;

  /// No description provided for @onl_pe_food_type.
  ///
  /// In en, this message translates to:
  /// **'Food type'**
  String get onl_pe_food_type;

  /// No description provided for @onl_pe_food_type_hint.
  ///
  /// In en, this message translates to:
  /// **'Delivery apps need a food type (veg, non-veg or egg) before the menu can be published.'**
  String get onl_pe_food_type_hint;

  /// No description provided for @onl_mg_show_on.
  ///
  /// In en, this message translates to:
  /// **'Show on'**
  String get onl_mg_show_on;

  /// No description provided for @onl_mg_show_on_required.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one place to show this group.'**
  String get onl_mg_show_on_required;

  /// No description provided for @onl_orders_badge_aggregator.
  ///
  /// In en, this message translates to:
  /// **'Delivery app'**
  String get onl_orders_badge_aggregator;

  /// No description provided for @onl_orders_badge_online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get onl_orders_badge_online;

  /// No description provided for @onl_orders_invoice_by.
  ///
  /// In en, this message translates to:
  /// **'Invoice by {platform}'**
  String onl_orders_invoice_by(String platform);

  /// No description provided for @onl_orders_invoice_by_platform.
  ///
  /// In en, this message translates to:
  /// **'Invoice by the platform'**
  String get onl_orders_invoice_by_platform;

  /// No description provided for @onl_report_title.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get onl_report_title;

  /// No description provided for @onl_report_today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get onl_report_today;

  /// No description provided for @onl_report_7d.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get onl_report_7d;

  /// No description provided for @onl_report_30d.
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get onl_report_30d;

  /// No description provided for @onl_report_empty.
  ///
  /// In en, this message translates to:
  /// **'No orders in this period.'**
  String get onl_report_empty;

  /// No description provided for @onl_report_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get onl_report_total;

  /// No description provided for @onl_report_orders.
  ///
  /// In en, this message translates to:
  /// **'Orders: {count}'**
  String onl_report_orders(int count);

  /// No description provided for @onl_report_net.
  ///
  /// In en, this message translates to:
  /// **'Net sales {amount}'**
  String onl_report_net(String amount);

  /// No description provided for @onl_report_avg.
  ///
  /// In en, this message translates to:
  /// **'Average {amount}'**
  String onl_report_avg(String amount);

  /// No description provided for @onl_report_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled: {count} ({value})'**
  String onl_report_cancelled(int count, String value);

  /// No description provided for @onl_report_commission.
  ///
  /// In en, this message translates to:
  /// **'Commission {percent}'**
  String onl_report_commission(String percent);

  /// No description provided for @onl_report_realisation.
  ///
  /// In en, this message translates to:
  /// **'Realised {percent}'**
  String onl_report_realisation(String percent);

  /// No description provided for @sub_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get sub_err_generic;

  /// No description provided for @sub_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server. Check your connection.'**
  String get sub_err_network;

  /// No description provided for @sub_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You don’t have permission to do this.'**
  String get sub_err_forbidden;

  /// No description provided for @sub_err_dependency.
  ///
  /// In en, this message translates to:
  /// **'Other features need this one. Turn those off first.'**
  String get sub_err_dependency;

  /// No description provided for @sub_err_dependency_with.
  ///
  /// In en, this message translates to:
  /// **'These features need it: {names}. Turn them off first.'**
  String sub_err_dependency_with(String names);

  /// No description provided for @sub_err_not_in_plan.
  ///
  /// In en, this message translates to:
  /// **'This feature is not in your plan.'**
  String get sub_err_not_in_plan;

  /// No description provided for @sub_err_read_only.
  ///
  /// In en, this message translates to:
  /// **'Your subscription is read-only. Pay the open invoice to make changes.'**
  String get sub_err_read_only;

  /// No description provided for @sub_err_limit.
  ///
  /// In en, this message translates to:
  /// **'You have reached a limit of your plan.'**
  String get sub_err_limit;

  /// No description provided for @sub_upgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get sub_upgrade;

  /// No description provided for @sub_upgrade_to.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to {plan}'**
  String sub_upgrade_to(String plan);

  /// No description provided for @sub_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get sub_cancel;

  /// No description provided for @sub_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get sub_close;

  /// No description provided for @sub_no_access.
  ///
  /// In en, this message translates to:
  /// **'You don’t have access to this page.'**
  String get sub_no_access;

  /// No description provided for @sub_locked_title.
  ///
  /// In en, this message translates to:
  /// **'This feature is not in your plan'**
  String get sub_locked_title;

  /// No description provided for @sub_locked_admin_body.
  ///
  /// In en, this message translates to:
  /// **'Upgrade your plan to use it. The platform team approves upgrade requests.'**
  String get sub_locked_admin_body;

  /// No description provided for @sub_locked_staff_body.
  ///
  /// In en, this message translates to:
  /// **'Ask an admin of your venue to upgrade the plan.'**
  String get sub_locked_staff_body;

  /// No description provided for @sub_locked_outlet_title.
  ///
  /// In en, this message translates to:
  /// **'Switched off at this outlet'**
  String get sub_locked_outlet_title;

  /// No description provided for @sub_locked_outlet_body.
  ///
  /// In en, this message translates to:
  /// **'An admin can turn it on for this outlet in Settings, Subscription.'**
  String get sub_locked_outlet_body;

  /// No description provided for @sub_locked_suspended_title.
  ///
  /// In en, this message translates to:
  /// **'Subscription suspended'**
  String get sub_locked_suspended_title;

  /// No description provided for @sub_locked_suspended_body.
  ///
  /// In en, this message translates to:
  /// **'Only Subscription, invoices and data export are available. Your data is safe.'**
  String get sub_locked_suspended_body;

  /// No description provided for @sub_locked_open_subscription.
  ///
  /// In en, this message translates to:
  /// **'Open Subscription'**
  String get sub_locked_open_subscription;

  /// No description provided for @sub_banner_action.
  ///
  /// In en, this message translates to:
  /// **'Open Subscription'**
  String get sub_banner_action;

  /// No description provided for @sub_banner_past_due.
  ///
  /// In en, this message translates to:
  /// **'Your subscription payment is past due.'**
  String get sub_banner_past_due;

  /// No description provided for @sub_banner_grace.
  ///
  /// In en, this message translates to:
  /// **'Your subscription is in its grace period. Pay soon to avoid read-only mode.'**
  String get sub_banner_grace;

  /// No description provided for @sub_banner_read_only.
  ///
  /// In en, this message translates to:
  /// **'Your subscription is read-only: no new orders or edits. Open orders can still be settled.'**
  String get sub_banner_read_only;

  /// No description provided for @sub_banner_suspended.
  ///
  /// In en, this message translates to:
  /// **'Your subscription is suspended. Only Subscription and data export are available.'**
  String get sub_banner_suspended;

  /// No description provided for @sub_banner_generic.
  ///
  /// In en, this message translates to:
  /// **'Check your subscription.'**
  String get sub_banner_generic;

  /// No description provided for @sub_banner_due.
  ///
  /// In en, this message translates to:
  /// **'Due {date}.'**
  String sub_banner_due(String date);

  /// No description provided for @sub_title.
  ///
  /// In en, this message translates to:
  /// **'Subscription & features'**
  String get sub_title;

  /// No description provided for @sub_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get sub_breadcrumb;

  /// No description provided for @sub_export_data.
  ///
  /// In en, this message translates to:
  /// **'Export my data'**
  String get sub_export_data;

  /// No description provided for @sub_export_started.
  ///
  /// In en, this message translates to:
  /// **'Export started. We will notify you when it is ready.'**
  String get sub_export_started;

  /// No description provided for @sub_pending_requests.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change request is waiting for approval.} other{{count} change requests are waiting for approval.}}'**
  String sub_pending_requests(int count);

  /// No description provided for @sub_plan_title.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get sub_plan_title;

  /// No description provided for @sub_cycle_monthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get sub_cycle_monthly;

  /// No description provided for @sub_cycle_yearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get sub_cycle_yearly;

  /// No description provided for @sub_billed_monthly.
  ///
  /// In en, this message translates to:
  /// **'Billed monthly'**
  String get sub_billed_monthly;

  /// No description provided for @sub_billed_yearly.
  ///
  /// In en, this message translates to:
  /// **'Billed yearly'**
  String get sub_billed_yearly;

  /// No description provided for @sub_renews_on.
  ///
  /// In en, this message translates to:
  /// **'renews {date}'**
  String sub_renews_on(String date);

  /// No description provided for @sub_plan_current.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get sub_plan_current;

  /// No description provided for @sub_plan_downgrade.
  ///
  /// In en, this message translates to:
  /// **'Downgrade'**
  String get sub_plan_downgrade;

  /// No description provided for @sub_plan_talk_to_sales.
  ///
  /// In en, this message translates to:
  /// **'Talk to sales'**
  String get sub_plan_talk_to_sales;

  /// No description provided for @sub_plan_custom_price.
  ///
  /// In en, this message translates to:
  /// **'Custom pricing'**
  String get sub_plan_custom_price;

  /// No description provided for @sub_plan_price.
  ///
  /// In en, this message translates to:
  /// **'{price} / {unit}'**
  String sub_plan_price(String price, String unit);

  /// No description provided for @sub_per_month.
  ///
  /// In en, this message translates to:
  /// **'month'**
  String get sub_per_month;

  /// No description provided for @sub_per_year.
  ///
  /// In en, this message translates to:
  /// **'year'**
  String get sub_per_year;

  /// No description provided for @sub_unlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get sub_unlimited;

  /// No description provided for @sub_features_title.
  ///
  /// In en, this message translates to:
  /// **'Features'**
  String get sub_features_title;

  /// No description provided for @sub_outlet_label.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get sub_outlet_label;

  /// No description provided for @sub_needs.
  ///
  /// In en, this message translates to:
  /// **'needs {names}'**
  String sub_needs(String names);

  /// No description provided for @sub_status_included.
  ///
  /// In en, this message translates to:
  /// **'Included'**
  String get sub_status_included;

  /// No description provided for @sub_status_addon_active.
  ///
  /// In en, this message translates to:
  /// **'Add-on active'**
  String get sub_status_addon_active;

  /// No description provided for @sub_status_override.
  ///
  /// In en, this message translates to:
  /// **'Enabled by support'**
  String get sub_status_override;

  /// No description provided for @sub_status_not_in_plan.
  ///
  /// In en, this message translates to:
  /// **'Not in plan'**
  String get sub_status_not_in_plan;

  /// No description provided for @sub_usage_title.
  ///
  /// In en, this message translates to:
  /// **'Usage this month'**
  String get sub_usage_title;

  /// No description provided for @sub_usage_users.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get sub_usage_users;

  /// No description provided for @sub_usage_screens.
  ///
  /// In en, this message translates to:
  /// **'Screens'**
  String get sub_usage_screens;

  /// No description provided for @sub_usage_outlets.
  ///
  /// In en, this message translates to:
  /// **'Outlets'**
  String get sub_usage_outlets;

  /// No description provided for @sub_usage_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp messages'**
  String get sub_usage_whatsapp;

  /// No description provided for @sub_usage_ai.
  ///
  /// In en, this message translates to:
  /// **'AI credits'**
  String get sub_usage_ai;

  /// No description provided for @sub_usage_storage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get sub_usage_storage;

  /// No description provided for @sub_limit_reached.
  ///
  /// In en, this message translates to:
  /// **'{name} limit reached. Add an add-on or upgrade to continue.'**
  String sub_limit_reached(String name);

  /// No description provided for @sub_buy_addon.
  ///
  /// In en, this message translates to:
  /// **'Buy add-on'**
  String get sub_buy_addon;

  /// No description provided for @sub_invoices_title.
  ///
  /// In en, this message translates to:
  /// **'Invoices'**
  String get sub_invoices_title;

  /// No description provided for @sub_invoices_empty.
  ///
  /// In en, this message translates to:
  /// **'No invoices yet.'**
  String get sub_invoices_empty;

  /// No description provided for @sub_invoice_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get sub_invoice_paid;

  /// No description provided for @sub_invoice_overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get sub_invoice_overdue;

  /// No description provided for @sub_invoice_void.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get sub_invoice_void;

  /// No description provided for @sub_invoice_due.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get sub_invoice_due;

  /// No description provided for @sub_invoice_due_on.
  ///
  /// In en, this message translates to:
  /// **'due {date}'**
  String sub_invoice_due_on(String date);

  /// No description provided for @sub_invoice_pdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get sub_invoice_pdf;

  /// No description provided for @sub_pdf_saved.
  ///
  /// In en, this message translates to:
  /// **'Saved {name}'**
  String sub_pdf_saved(String name);

  /// No description provided for @sub_request_sent.
  ///
  /// In en, this message translates to:
  /// **'Request sent. The platform team will review it.'**
  String get sub_request_sent;

  /// No description provided for @sub_request_title_upgrade.
  ///
  /// In en, this message translates to:
  /// **'Request upgrade to {plan}'**
  String sub_request_title_upgrade(String plan);

  /// No description provided for @sub_request_title_downgrade.
  ///
  /// In en, this message translates to:
  /// **'Request downgrade to {plan}'**
  String sub_request_title_downgrade(String plan);

  /// No description provided for @sub_request_title_sales.
  ///
  /// In en, this message translates to:
  /// **'Talk to sales'**
  String get sub_request_title_sales;

  /// No description provided for @sub_request_title_addon.
  ///
  /// In en, this message translates to:
  /// **'Request an add-on'**
  String get sub_request_title_addon;

  /// No description provided for @sub_request_title_remove_addon.
  ///
  /// In en, this message translates to:
  /// **'Remove an add-on'**
  String get sub_request_title_remove_addon;

  /// No description provided for @sub_request_title_cycle.
  ///
  /// In en, this message translates to:
  /// **'Change billing cycle'**
  String get sub_request_title_cycle;

  /// No description provided for @sub_request_hint.
  ///
  /// In en, this message translates to:
  /// **'The platform team approves requests. Billing follows, with the change prorated by days.'**
  String get sub_request_hint;

  /// No description provided for @sub_request_hint_downgrade.
  ///
  /// In en, this message translates to:
  /// **'Downgrades take effect at your next renewal.'**
  String get sub_request_hint_downgrade;

  /// No description provided for @sub_request_no_addons.
  ///
  /// In en, this message translates to:
  /// **'Every add-on is already active.'**
  String get sub_request_no_addons;

  /// No description provided for @sub_request_addon_label.
  ///
  /// In en, this message translates to:
  /// **'Add-on'**
  String get sub_request_addon_label;

  /// No description provided for @sub_request_note_label.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get sub_request_note_label;

  /// No description provided for @sub_request_send.
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get sub_request_send;

  /// No description provided for @sub_mon_title.
  ///
  /// In en, this message translates to:
  /// **'Monitoring & support'**
  String get sub_mon_title;

  /// No description provided for @sub_download_logs.
  ///
  /// In en, this message translates to:
  /// **'Download my logs'**
  String get sub_download_logs;

  /// No description provided for @sub_logs_saved.
  ///
  /// In en, this message translates to:
  /// **'Logs saved.'**
  String get sub_logs_saved;

  /// No description provided for @sub_raise_ticket.
  ///
  /// In en, this message translates to:
  /// **'Raise a ticket with logs'**
  String get sub_raise_ticket;

  /// No description provided for @sub_consent_title.
  ///
  /// In en, this message translates to:
  /// **'What can our support team see?'**
  String get sub_consent_title;

  /// No description provided for @sub_consent_hint.
  ///
  /// In en, this message translates to:
  /// **'You can change or revoke this at any time. Every change is logged.'**
  String get sub_consent_hint;

  /// No description provided for @sub_consent_saved.
  ///
  /// In en, this message translates to:
  /// **'Support access updated.'**
  String get sub_consent_saved;

  /// No description provided for @sub_level_off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get sub_level_off;

  /// No description provided for @sub_level_off_body.
  ///
  /// In en, this message translates to:
  /// **'Nothing is sent'**
  String get sub_level_off_body;

  /// No description provided for @sub_level_errors.
  ///
  /// In en, this message translates to:
  /// **'Errors only'**
  String get sub_level_errors;

  /// No description provided for @sub_level_errors_body.
  ///
  /// In en, this message translates to:
  /// **'Crashes and failed requests'**
  String get sub_level_errors_body;

  /// No description provided for @sub_level_standard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get sub_level_standard;

  /// No description provided for @sub_level_standard_body.
  ///
  /// In en, this message translates to:
  /// **'Errors, speed and device health'**
  String get sub_level_standard_body;

  /// No description provided for @sub_level_full.
  ///
  /// In en, this message translates to:
  /// **'Full diagnostic'**
  String get sub_level_full;

  /// No description provided for @sub_level_full_body.
  ///
  /// In en, this message translates to:
  /// **'Detailed logs for 24 hours'**
  String get sub_level_full_body;

  /// No description provided for @sub_level_live.
  ///
  /// In en, this message translates to:
  /// **'Live support session'**
  String get sub_level_live;

  /// No description provided for @sub_level_live_body.
  ///
  /// In en, this message translates to:
  /// **'Support views a device live, approved each time'**
  String get sub_level_live_body;

  /// No description provided for @sub_masking_note.
  ///
  /// In en, this message translates to:
  /// **'Always masked before it leaves your venue: names, phone numbers, emails, card details, PINs and passwords.'**
  String get sub_masking_note;

  /// No description provided for @sub_health_title.
  ///
  /// In en, this message translates to:
  /// **'System health'**
  String get sub_health_title;

  /// No description provided for @sub_health_ok.
  ///
  /// In en, this message translates to:
  /// **'All systems normal'**
  String get sub_health_ok;

  /// No description provided for @sub_health_warn.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get sub_health_warn;

  /// No description provided for @sub_health_down.
  ///
  /// In en, this message translates to:
  /// **'Something is down'**
  String get sub_health_down;

  /// No description provided for @sub_tile_pos_sync.
  ///
  /// In en, this message translates to:
  /// **'POS sync'**
  String get sub_tile_pos_sync;

  /// No description provided for @sub_tile_printers.
  ///
  /// In en, this message translates to:
  /// **'Printers'**
  String get sub_tile_printers;

  /// No description provided for @sub_tile_payments.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get sub_tile_payments;

  /// No description provided for @sub_tile_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get sub_tile_whatsapp;

  /// No description provided for @sub_tile_screens.
  ///
  /// In en, this message translates to:
  /// **'Screens'**
  String get sub_tile_screens;

  /// No description provided for @sub_tile_offline_queue.
  ///
  /// In en, this message translates to:
  /// **'Offline queue'**
  String get sub_tile_offline_queue;

  /// No description provided for @sub_tile_online.
  ///
  /// In en, this message translates to:
  /// **'Online channels'**
  String get sub_tile_online;

  /// No description provided for @sub_app_version.
  ///
  /// In en, this message translates to:
  /// **'App version {version}'**
  String sub_app_version(String version);

  /// No description provided for @sub_issues_title.
  ///
  /// In en, this message translates to:
  /// **'Recent issues'**
  String get sub_issues_title;

  /// No description provided for @sub_issues_empty.
  ///
  /// In en, this message translates to:
  /// **'No issues in the last day.'**
  String get sub_issues_empty;

  /// No description provided for @sub_issue_open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get sub_issue_open;

  /// No description provided for @sub_issue_auto_fixed.
  ///
  /// In en, this message translates to:
  /// **'Auto-fixed'**
  String get sub_issue_auto_fixed;

  /// No description provided for @sub_issue_sent.
  ///
  /// In en, this message translates to:
  /// **'Sent to support'**
  String get sub_issue_sent;

  /// No description provided for @sub_issue_resolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get sub_issue_resolved;

  /// No description provided for @sub_issue_restart.
  ///
  /// In en, this message translates to:
  /// **'Restart device'**
  String get sub_issue_restart;

  /// No description provided for @sub_issue_retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get sub_issue_retry;

  /// No description provided for @sub_issue_action_sent.
  ///
  /// In en, this message translates to:
  /// **'Done. It may take a minute to show.'**
  String get sub_issue_action_sent;

  /// No description provided for @sub_checks_title.
  ///
  /// In en, this message translates to:
  /// **'Automatic checks'**
  String get sub_checks_title;

  /// No description provided for @sub_checks_every.
  ///
  /// In en, this message translates to:
  /// **'Every 10 minutes'**
  String get sub_checks_every;

  /// No description provided for @sub_check_pass.
  ///
  /// In en, this message translates to:
  /// **'Pass'**
  String get sub_check_pass;

  /// No description provided for @sub_check_fail.
  ///
  /// In en, this message translates to:
  /// **'Fail'**
  String get sub_check_fail;

  /// No description provided for @sub_access_log_title.
  ///
  /// In en, this message translates to:
  /// **'Support access log'**
  String get sub_access_log_title;

  /// No description provided for @sub_access_log_empty.
  ///
  /// In en, this message translates to:
  /// **'Support has not accessed your data.'**
  String get sub_access_log_empty;

  /// No description provided for @sub_end_all_button.
  ///
  /// In en, this message translates to:
  /// **'End all support access'**
  String get sub_end_all_button;

  /// No description provided for @sub_end_all_title.
  ///
  /// In en, this message translates to:
  /// **'End all support access?'**
  String get sub_end_all_title;

  /// No description provided for @sub_end_all_body.
  ///
  /// In en, this message translates to:
  /// **'This ends every live session and sets sharing to Errors only. You can turn it back on at any time.'**
  String get sub_end_all_body;

  /// No description provided for @sub_end_all_confirm.
  ///
  /// In en, this message translates to:
  /// **'End all access'**
  String get sub_end_all_confirm;

  /// No description provided for @sub_end_all_done.
  ///
  /// In en, this message translates to:
  /// **'All support access ended.'**
  String get sub_end_all_done;

  /// No description provided for @sub_tickets_title.
  ///
  /// In en, this message translates to:
  /// **'Support tickets'**
  String get sub_tickets_title;

  /// No description provided for @sub_tickets_empty.
  ///
  /// In en, this message translates to:
  /// **'No tickets yet.'**
  String get sub_tickets_empty;

  /// No description provided for @sub_ticket_title.
  ///
  /// In en, this message translates to:
  /// **'Raise a ticket with logs'**
  String get sub_ticket_title;

  /// No description provided for @sub_ticket_hint.
  ///
  /// In en, this message translates to:
  /// **'We attach the last hour of masked events, system health and app versions.'**
  String get sub_ticket_hint;

  /// No description provided for @sub_ticket_subject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get sub_ticket_subject;

  /// No description provided for @sub_ticket_details.
  ///
  /// In en, this message translates to:
  /// **'What happened?'**
  String get sub_ticket_details;

  /// No description provided for @sub_ticket_send.
  ///
  /// In en, this message translates to:
  /// **'Send ticket'**
  String get sub_ticket_send;

  /// No description provided for @sub_ticket_sent.
  ///
  /// In en, this message translates to:
  /// **'Ticket #{number} sent to support.'**
  String sub_ticket_sent(int number);

  /// No description provided for @sub_note_label.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get sub_note_label;

  /// No description provided for @sub_note_send.
  ///
  /// In en, this message translates to:
  /// **'Send reply'**
  String get sub_note_send;

  /// No description provided for @sub_note_you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get sub_note_you;

  /// No description provided for @sub_note_support.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get sub_note_support;

  /// No description provided for @sub_session_title.
  ///
  /// In en, this message translates to:
  /// **'Support wants to view your venue'**
  String get sub_session_title;

  /// No description provided for @sub_session_body.
  ///
  /// In en, this message translates to:
  /// **'{who} asked for a live support session. Everything they do is logged here.'**
  String sub_session_body(String who);

  /// No description provided for @sub_session_support.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get sub_session_support;

  /// No description provided for @sub_session_whole_venue.
  ///
  /// In en, this message translates to:
  /// **'Whole venue'**
  String get sub_session_whole_venue;

  /// No description provided for @sub_session_minutes.
  ///
  /// In en, this message translates to:
  /// **'How long?'**
  String get sub_session_minutes;

  /// No description provided for @sub_minutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String sub_minutes(int count);

  /// No description provided for @sub_session_approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get sub_session_approve;

  /// No description provided for @sub_session_decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get sub_session_decline;

  /// No description provided for @sub_session_banner.
  ///
  /// In en, this message translates to:
  /// **'{who} is asking for a live support session.'**
  String sub_session_banner(String who);

  /// No description provided for @sub_session_review.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get sub_session_review;

  /// No description provided for @sub_session_chip.
  ///
  /// In en, this message translates to:
  /// **'Support session · {time}'**
  String sub_session_chip(String time);

  /// No description provided for @sub_session_end.
  ///
  /// In en, this message translates to:
  /// **'End session'**
  String get sub_session_end;

  /// No description provided for @sub_scope_logs.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get sub_scope_logs;

  /// No description provided for @sub_scope_actions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get sub_scope_actions;

  /// No description provided for @sub_scope_view_as.
  ///
  /// In en, this message translates to:
  /// **'View as venue (read-only)'**
  String get sub_scope_view_as;

  /// No description provided for @ai_title.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant'**
  String get ai_title;

  /// No description provided for @ai_breadcrumb.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get ai_breadcrumb;

  /// No description provided for @ai_credits_chip.
  ///
  /// In en, this message translates to:
  /// **'AI credits {left} / {limit}'**
  String ai_credits_chip(int left, int limit);

  /// No description provided for @ai_credits_unlimited.
  ///
  /// In en, this message translates to:
  /// **'AI credits · unlimited'**
  String get ai_credits_unlimited;

  /// No description provided for @ai_setup_checklist.
  ///
  /// In en, this message translates to:
  /// **'Setup checklist'**
  String get ai_setup_checklist;

  /// No description provided for @ai_checklist_progress.
  ///
  /// In en, this message translates to:
  /// **'{done} / {total}'**
  String ai_checklist_progress(int done, int total);

  /// No description provided for @ai_change_history.
  ///
  /// In en, this message translates to:
  /// **'Change history'**
  String get ai_change_history;

  /// No description provided for @ai_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get ai_close;

  /// No description provided for @ai_dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get ai_dismiss;

  /// No description provided for @ai_done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get ai_done;

  /// No description provided for @ai_thread_empty.
  ///
  /// In en, this message translates to:
  /// **'Tell me what to set up, or attach a menu or staff file.'**
  String get ai_thread_empty;

  /// No description provided for @ai_msg_hint.
  ///
  /// In en, this message translates to:
  /// **'Message the assistant'**
  String get ai_msg_hint;

  /// No description provided for @ai_send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get ai_send;

  /// No description provided for @ai_attach.
  ///
  /// In en, this message translates to:
  /// **'Attach file'**
  String get ai_attach;

  /// No description provided for @ai_drop_hint.
  ///
  /// In en, this message translates to:
  /// **'Attach Excel, CSV, PDF or photos of menus'**
  String get ai_drop_hint;

  /// No description provided for @ai_remove_file.
  ///
  /// In en, this message translates to:
  /// **'Remove file'**
  String get ai_remove_file;

  /// No description provided for @ai_file_rows.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 row} other{{count} rows}}'**
  String ai_file_rows(int count);

  /// No description provided for @ai_review_proposal.
  ///
  /// In en, this message translates to:
  /// **'Review changes'**
  String get ai_review_proposal;

  /// No description provided for @ai_qa_floor.
  ///
  /// In en, this message translates to:
  /// **'Create floor plan'**
  String get ai_qa_floor;

  /// No description provided for @ai_qa_theme.
  ///
  /// In en, this message translates to:
  /// **'Theme from logo'**
  String get ai_qa_theme;

  /// No description provided for @ai_qa_soon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get ai_qa_soon;

  /// No description provided for @ai_qa_translate.
  ///
  /// In en, this message translates to:
  /// **'Translate menu to Tamil'**
  String get ai_qa_translate;

  /// No description provided for @ai_qa_translate_msg.
  ///
  /// In en, this message translates to:
  /// **'Translate my menu to Tamil'**
  String get ai_qa_translate_msg;

  /// No description provided for @ai_qa_queue.
  ///
  /// In en, this message translates to:
  /// **'Set up queue display'**
  String get ai_qa_queue;

  /// No description provided for @ai_map_title.
  ///
  /// In en, this message translates to:
  /// **'Column mapping · {file}'**
  String ai_map_title(String file);

  /// No description provided for @ai_map_save.
  ///
  /// In en, this message translates to:
  /// **'Save mapping for next time'**
  String get ai_map_save;

  /// No description provided for @ai_map_saved.
  ///
  /// In en, this message translates to:
  /// **'Mapping saved'**
  String get ai_map_saved;

  /// No description provided for @ai_map_col_file.
  ///
  /// In en, this message translates to:
  /// **'Column in your file'**
  String get ai_map_col_file;

  /// No description provided for @ai_map_col_target.
  ///
  /// In en, this message translates to:
  /// **'Maps to'**
  String get ai_map_col_target;

  /// No description provided for @ai_map_col_conf.
  ///
  /// In en, this message translates to:
  /// **'Confidence'**
  String get ai_map_col_conf;

  /// No description provided for @ai_map_col_sample.
  ///
  /// In en, this message translates to:
  /// **'Sample'**
  String get ai_map_col_sample;

  /// No description provided for @ai_map_build.
  ///
  /// In en, this message translates to:
  /// **'Build preview'**
  String get ai_map_build;

  /// No description provided for @ai_conf_high.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get ai_conf_high;

  /// No description provided for @ai_conf_check.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get ai_conf_check;

  /// No description provided for @ai_conf_low.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get ai_conf_low;

  /// No description provided for @ai_kind_label.
  ///
  /// In en, this message translates to:
  /// **'Import type'**
  String get ai_kind_label;

  /// No description provided for @ai_kind_menu.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get ai_kind_menu;

  /// No description provided for @ai_kind_staff.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get ai_kind_staff;

  /// No description provided for @ai_kind_inventory.
  ///
  /// In en, this message translates to:
  /// **'Inventory items'**
  String get ai_kind_inventory;

  /// No description provided for @ai_kind_vendors.
  ///
  /// In en, this message translates to:
  /// **'Vendors'**
  String get ai_kind_vendors;

  /// No description provided for @ai_kind_price_rule.
  ///
  /// In en, this message translates to:
  /// **'Price rule'**
  String get ai_kind_price_rule;

  /// No description provided for @ai_kind_translations.
  ///
  /// In en, this message translates to:
  /// **'Translations'**
  String get ai_kind_translations;

  /// No description provided for @ai_t_item_name.
  ///
  /// In en, this message translates to:
  /// **'Item name'**
  String get ai_t_item_name;

  /// No description provided for @ai_t_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get ai_t_name;

  /// No description provided for @ai_t_category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get ai_t_category;

  /// No description provided for @ai_t_price.
  ///
  /// In en, this message translates to:
  /// **'Price'**
  String get ai_t_price;

  /// No description provided for @ai_t_tax_class.
  ///
  /// In en, this message translates to:
  /// **'Tax class'**
  String get ai_t_tax_class;

  /// No description provided for @ai_t_food_type.
  ///
  /// In en, this message translates to:
  /// **'Food type'**
  String get ai_t_food_type;

  /// No description provided for @ai_t_description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get ai_t_description;

  /// No description provided for @ai_t_sku.
  ///
  /// In en, this message translates to:
  /// **'SKU'**
  String get ai_t_sku;

  /// No description provided for @ai_t_username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get ai_t_username;

  /// No description provided for @ai_t_phone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get ai_t_phone;

  /// No description provided for @ai_t_email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get ai_t_email;

  /// No description provided for @ai_t_persona.
  ///
  /// In en, this message translates to:
  /// **'Persona'**
  String get ai_t_persona;

  /// No description provided for @ai_t_outlet.
  ///
  /// In en, this message translates to:
  /// **'Outlet'**
  String get ai_t_outlet;

  /// No description provided for @ai_t_unit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get ai_t_unit;

  /// No description provided for @ai_t_cost.
  ///
  /// In en, this message translates to:
  /// **'Cost'**
  String get ai_t_cost;

  /// No description provided for @ai_t_quantity.
  ///
  /// In en, this message translates to:
  /// **'Opening stock'**
  String get ai_t_quantity;

  /// No description provided for @ai_t_contact.
  ///
  /// In en, this message translates to:
  /// **'Contact person'**
  String get ai_t_contact;

  /// No description provided for @ai_t_gstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN'**
  String get ai_t_gstin;

  /// No description provided for @ai_t_address.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get ai_t_address;

  /// No description provided for @ai_t_ignore.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get ai_t_ignore;

  /// No description provided for @ai_t_variant_price.
  ///
  /// In en, this message translates to:
  /// **'Variant price · {label}'**
  String ai_t_variant_price(String label);

  /// No description provided for @ai_prev_title.
  ///
  /// In en, this message translates to:
  /// **'Preview changes'**
  String get ai_prev_title;

  /// No description provided for @ai_tab_new.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get ai_tab_new;

  /// No description provided for @ai_tab_update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get ai_tab_update;

  /// No description provided for @ai_tab_needs.
  ///
  /// In en, this message translates to:
  /// **'Needs input'**
  String get ai_tab_needs;

  /// No description provided for @ai_tab_all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get ai_tab_all;

  /// No description provided for @ai_tab_count.
  ///
  /// In en, this message translates to:
  /// **'{label} {count}'**
  String ai_tab_count(String label, int count);

  /// No description provided for @ai_col_row.
  ///
  /// In en, this message translates to:
  /// **'Row'**
  String get ai_col_row;

  /// No description provided for @ai_col_item.
  ///
  /// In en, this message translates to:
  /// **'Item'**
  String get ai_col_item;

  /// No description provided for @ai_col_category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get ai_col_category;

  /// No description provided for @ai_col_price.
  ///
  /// In en, this message translates to:
  /// **'Price'**
  String get ai_col_price;

  /// No description provided for @ai_col_30.
  ///
  /// In en, this message translates to:
  /// **'30 ml'**
  String get ai_col_30;

  /// No description provided for @ai_col_bottle.
  ///
  /// In en, this message translates to:
  /// **'Bottle'**
  String get ai_col_bottle;

  /// No description provided for @ai_col_tax.
  ///
  /// In en, this message translates to:
  /// **'Tax'**
  String get ai_col_tax;

  /// No description provided for @ai_col_detail.
  ///
  /// In en, this message translates to:
  /// **'Detail'**
  String get ai_col_detail;

  /// No description provided for @ai_col_result.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get ai_col_result;

  /// No description provided for @ai_res_ready.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get ai_res_ready;

  /// No description provided for @ai_res_update.
  ///
  /// In en, this message translates to:
  /// **'Will update'**
  String get ai_res_update;

  /// No description provided for @ai_res_skip.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get ai_res_skip;

  /// No description provided for @ai_issue_price_missing.
  ///
  /// In en, this message translates to:
  /// **'Price missing'**
  String get ai_issue_price_missing;

  /// No description provided for @ai_issue_duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate: update or skip?'**
  String get ai_issue_duplicate;

  /// No description provided for @ai_issue_unknown_category.
  ///
  /// In en, this message translates to:
  /// **'Unknown category'**
  String get ai_issue_unknown_category;

  /// No description provided for @ai_issue_not_a_number.
  ///
  /// In en, this message translates to:
  /// **'Not a number'**
  String get ai_issue_not_a_number;

  /// No description provided for @ai_issue_unknown_tax_class.
  ///
  /// In en, this message translates to:
  /// **'Unknown tax class'**
  String get ai_issue_unknown_tax_class;

  /// No description provided for @ai_issue_unknown_persona.
  ///
  /// In en, this message translates to:
  /// **'Unknown persona'**
  String get ai_issue_unknown_persona;

  /// No description provided for @ai_issue_over_limit.
  ///
  /// In en, this message translates to:
  /// **'Over your plan limit'**
  String get ai_issue_over_limit;

  /// No description provided for @ai_edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get ai_edit;

  /// No description provided for @ai_edit_save.
  ///
  /// In en, this message translates to:
  /// **'Save row'**
  String get ai_edit_save;

  /// No description provided for @ai_field_name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get ai_field_name;

  /// No description provided for @ai_field_category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get ai_field_category;

  /// No description provided for @ai_field_price.
  ///
  /// In en, this message translates to:
  /// **'Price'**
  String get ai_field_price;

  /// No description provided for @ai_row_update_existing.
  ///
  /// In en, this message translates to:
  /// **'Update existing'**
  String get ai_row_update_existing;

  /// No description provided for @ai_row_skip.
  ///
  /// In en, this message translates to:
  /// **'Skip row'**
  String get ai_row_skip;

  /// No description provided for @ai_create_cats.
  ///
  /// In en, this message translates to:
  /// **'Create missing categories'**
  String get ai_create_cats;

  /// No description provided for @ai_skip_issues.
  ///
  /// In en, this message translates to:
  /// **'Skip rows with issues'**
  String get ai_skip_issues;

  /// No description provided for @ai_apply.
  ///
  /// In en, this message translates to:
  /// **'Apply {count, plural, =1{1 change} other{{count} changes}}'**
  String ai_apply(int count);

  /// No description provided for @ai_apply_blocked.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 row needs} other{{count} rows need}} your input. Fix them or skip rows with issues.'**
  String ai_apply_blocked(int count);

  /// No description provided for @ai_over_limit.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 row is} other{{count} rows are}} over your plan limit and can’t be added yet. Upgrade your plan to add them.'**
  String ai_over_limit(int count);

  /// No description provided for @ai_nothing_changes.
  ///
  /// In en, this message translates to:
  /// **'Nothing changes until you apply. You can undo the whole import afterwards.'**
  String get ai_nothing_changes;

  /// No description provided for @ai_show_more.
  ///
  /// In en, this message translates to:
  /// **'Show {count} more'**
  String ai_show_more(int count);

  /// No description provided for @ai_rows_none.
  ///
  /// In en, this message translates to:
  /// **'No rows here.'**
  String get ai_rows_none;

  /// No description provided for @ai_result_title.
  ///
  /// In en, this message translates to:
  /// **'Import applied'**
  String get ai_result_title;

  /// No description provided for @ai_result_title_partial.
  ///
  /// In en, this message translates to:
  /// **'Import partly applied'**
  String get ai_result_title_partial;

  /// No description provided for @ai_result_title_undone.
  ///
  /// In en, this message translates to:
  /// **'Import undone'**
  String get ai_result_title_undone;

  /// No description provided for @ai_result_summary.
  ///
  /// In en, this message translates to:
  /// **'{applied} applied · {skipped} skipped · {failed} failed'**
  String ai_result_summary(int applied, int skipped, int failed);

  /// No description provided for @ai_result_undo.
  ///
  /// In en, this message translates to:
  /// **'Undo the whole import'**
  String get ai_result_undo;

  /// No description provided for @ai_result_undone.
  ///
  /// In en, this message translates to:
  /// **'Undone. Everything this import created was removed.'**
  String get ai_result_undone;

  /// No description provided for @ai_undo_title.
  ///
  /// In en, this message translates to:
  /// **'Undo this import?'**
  String get ai_undo_title;

  /// No description provided for @ai_undo_message.
  ///
  /// In en, this message translates to:
  /// **'Everything it created is removed, and items it changed go back to how they were.'**
  String get ai_undo_message;

  /// No description provided for @ai_undo_confirm.
  ///
  /// In en, this message translates to:
  /// **'Undo import'**
  String get ai_undo_confirm;

  /// No description provided for @ai_invite_title.
  ///
  /// In en, this message translates to:
  /// **'Invite links'**
  String get ai_invite_title;

  /// No description provided for @ai_invite_note.
  ///
  /// In en, this message translates to:
  /// **'Staff set their own password from the link. No passwords were imported.'**
  String get ai_invite_note;

  /// No description provided for @ai_copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get ai_copy;

  /// No description provided for @ai_copy_all.
  ///
  /// In en, this message translates to:
  /// **'Copy all links'**
  String get ai_copy_all;

  /// No description provided for @ai_copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get ai_copied;

  /// No description provided for @ai_hist_empty.
  ///
  /// In en, this message translates to:
  /// **'No changes yet.'**
  String get ai_hist_empty;

  /// No description provided for @ai_hist_applied.
  ///
  /// In en, this message translates to:
  /// **'Applied'**
  String get ai_hist_applied;

  /// No description provided for @ai_hist_partial.
  ///
  /// In en, this message translates to:
  /// **'Partly applied'**
  String get ai_hist_partial;

  /// No description provided for @ai_hist_undone.
  ///
  /// In en, this message translates to:
  /// **'Undone'**
  String get ai_hist_undone;

  /// No description provided for @ai_hist_discarded.
  ///
  /// In en, this message translates to:
  /// **'Discarded'**
  String get ai_hist_discarded;

  /// No description provided for @ai_hist_draft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get ai_hist_draft;

  /// No description provided for @ai_hist_counts.
  ///
  /// In en, this message translates to:
  /// **'{created} new · {update} updated · {needs} needing input'**
  String ai_hist_counts(int created, int update, int needs);

  /// No description provided for @ai_hist_undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get ai_hist_undo;

  /// No description provided for @ai_hist_open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get ai_hist_open;

  /// No description provided for @ai_cl_menu.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get ai_cl_menu;

  /// No description provided for @ai_cl_taxes.
  ///
  /// In en, this message translates to:
  /// **'Taxes'**
  String get ai_cl_taxes;

  /// No description provided for @ai_cl_staff.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get ai_cl_staff;

  /// No description provided for @ai_cl_floor.
  ///
  /// In en, this message translates to:
  /// **'Floor plan'**
  String get ai_cl_floor;

  /// No description provided for @ai_cl_printers.
  ///
  /// In en, this message translates to:
  /// **'Printers'**
  String get ai_cl_printers;

  /// No description provided for @ai_cl_payments.
  ///
  /// In en, this message translates to:
  /// **'Payment methods'**
  String get ai_cl_payments;

  /// No description provided for @ai_cl_theme.
  ///
  /// In en, this message translates to:
  /// **'Theme & branding'**
  String get ai_cl_theme;

  /// No description provided for @ai_err_credits.
  ///
  /// In en, this message translates to:
  /// **'You’ve used all your AI credits for this month. Buy an AI credits add-on, or wait for the next cycle.'**
  String get ai_err_credits;

  /// No description provided for @ai_err_not_configured.
  ///
  /// In en, this message translates to:
  /// **'The AI assistant isn’t set up on this server yet. Ask your platform admin to add an AI key.'**
  String get ai_err_not_configured;

  /// No description provided for @ai_err_not_in_plan.
  ///
  /// In en, this message translates to:
  /// **'The AI Assistant isn’t part of your plan. Upgrade or buy the add-on to use it.'**
  String get ai_err_not_in_plan;

  /// No description provided for @ai_err_issues.
  ///
  /// In en, this message translates to:
  /// **'Some rows still need your input.'**
  String get ai_err_issues;

  /// No description provided for @ai_err_file_big.
  ///
  /// In en, this message translates to:
  /// **'That file is too large (10 MB at most).'**
  String get ai_err_file_big;

  /// No description provided for @ai_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server. Check your connection.'**
  String get ai_err_network;

  /// No description provided for @ai_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'You don’t have access to this.'**
  String get ai_err_forbidden;

  /// No description provided for @ai_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get ai_err_generic;

  /// No description provided for @ai_ins_yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday at a glance'**
  String get ai_ins_yesterday;

  /// No description provided for @ai_ins_by_ai.
  ///
  /// In en, this message translates to:
  /// **'Written by AI'**
  String get ai_ins_by_ai;

  /// No description provided for @ai_ins_forecast.
  ///
  /// In en, this message translates to:
  /// **'Next 7 days'**
  String get ai_ins_forecast;

  /// No description provided for @ai_ins_day.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get ai_ins_day;

  /// No description provided for @ai_ins_net.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get ai_ins_net;

  /// No description provided for @ai_ins_covers.
  ///
  /// In en, this message translates to:
  /// **'Covers'**
  String get ai_ins_covers;

  /// No description provided for @ai_ins_prep.
  ///
  /// In en, this message translates to:
  /// **'Top items to prep'**
  String get ai_ins_prep;

  /// No description provided for @ai_ins_qty.
  ///
  /// In en, this message translates to:
  /// **'{qty} expected'**
  String ai_ins_qty(int qty);

  /// No description provided for @plt_dash.
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get plt_dash;

  /// No description provided for @plt_cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get plt_cancel;

  /// No description provided for @plt_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get plt_close;

  /// No description provided for @plt_save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get plt_save;

  /// No description provided for @plt_add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get plt_add;

  /// No description provided for @plt_approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get plt_approve;

  /// No description provided for @plt_reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get plt_reject;

  /// No description provided for @plt_search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get plt_search;

  /// No description provided for @plt_search_hint.
  ///
  /// In en, this message translates to:
  /// **'Search name or city'**
  String get plt_search_hint;

  /// No description provided for @plt_err_generic.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get plt_err_generic;

  /// No description provided for @plt_err_network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Check your connection.'**
  String get plt_err_network;

  /// No description provided for @plt_err_totp_invalid.
  ///
  /// In en, this message translates to:
  /// **'That code didn\'t work. Check your device\'s clock and try the new code.'**
  String get plt_err_totp_invalid;

  /// No description provided for @plt_err_too_many.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in 15 minutes.'**
  String get plt_err_too_many;

  /// No description provided for @plt_err_credentials.
  ///
  /// In en, this message translates to:
  /// **'Wrong email or password.'**
  String get plt_err_credentials;

  /// No description provided for @plt_err_credentials_missing.
  ///
  /// In en, this message translates to:
  /// **'Enter your work email and password.'**
  String get plt_err_credentials_missing;

  /// No description provided for @plt_err_challenge.
  ///
  /// In en, this message translates to:
  /// **'That sign-in expired. Start again.'**
  String get plt_err_challenge;

  /// No description provided for @plt_err_ip.
  ///
  /// In en, this message translates to:
  /// **'This network is not allowed. Connect to the company VPN.'**
  String get plt_err_ip;

  /// No description provided for @plt_err_forbidden.
  ///
  /// In en, this message translates to:
  /// **'Only a Super Admin can do this.'**
  String get plt_err_forbidden;

  /// No description provided for @plt_err_consent.
  ///
  /// In en, this message translates to:
  /// **'This tenant has not allowed log access. Ask for a live session.'**
  String get plt_err_consent;

  /// No description provided for @plt_err_reason.
  ///
  /// In en, this message translates to:
  /// **'A reason is required.'**
  String get plt_err_reason;

  /// No description provided for @plt_err_session_inactive.
  ///
  /// In en, this message translates to:
  /// **'The session is not active.'**
  String get plt_err_session_inactive;

  /// No description provided for @plt_err_code_format.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app.'**
  String get plt_err_code_format;

  /// No description provided for @plt_err_required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get plt_err_required;

  /// No description provided for @plt_err_trial_days.
  ///
  /// In en, this message translates to:
  /// **'Enter 0 to 90 days (0 = paid now).'**
  String get plt_err_trial_days;

  /// No description provided for @plt_err_limit_number.
  ///
  /// In en, this message translates to:
  /// **'Limits must be whole numbers.'**
  String get plt_err_limit_number;

  /// No description provided for @plt_err_price.
  ///
  /// In en, this message translates to:
  /// **'Enter both prices as numbers.'**
  String get plt_err_price;

  /// No description provided for @plt_err_flag_required.
  ///
  /// In en, this message translates to:
  /// **'Enter the feature flag to roll back.'**
  String get plt_err_flag_required;

  /// No description provided for @plt_err_message_required.
  ///
  /// In en, this message translates to:
  /// **'Write a message to the customer first.'**
  String get plt_err_message_required;

  /// No description provided for @plt_err_date.
  ///
  /// In en, this message translates to:
  /// **'Use the date format yyyy-mm-dd.'**
  String get plt_err_date;

  /// No description provided for @plt_status_trial.
  ///
  /// In en, this message translates to:
  /// **'Trial'**
  String get plt_status_trial;

  /// No description provided for @plt_status_trial_days.
  ///
  /// In en, this message translates to:
  /// **'Trial · {days} d left'**
  String plt_status_trial_days(int days);

  /// No description provided for @plt_status_active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get plt_status_active;

  /// No description provided for @plt_status_past_due.
  ///
  /// In en, this message translates to:
  /// **'Past due'**
  String get plt_status_past_due;

  /// No description provided for @plt_status_grace.
  ///
  /// In en, this message translates to:
  /// **'Grace'**
  String get plt_status_grace;

  /// No description provided for @plt_status_read_only.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get plt_status_read_only;

  /// No description provided for @plt_status_suspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get plt_status_suspended;

  /// No description provided for @plt_status_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get plt_status_cancelled;

  /// No description provided for @plt_health_ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get plt_health_ok;

  /// No description provided for @plt_health_issues.
  ///
  /// In en, this message translates to:
  /// **'Issues'**
  String get plt_health_issues;

  /// No description provided for @plt_health_incident.
  ///
  /// In en, this message translates to:
  /// **'Incident'**
  String get plt_health_incident;

  /// No description provided for @plt_consent_off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get plt_consent_off;

  /// No description provided for @plt_consent_errors.
  ///
  /// In en, this message translates to:
  /// **'Errors only'**
  String get plt_consent_errors;

  /// No description provided for @plt_consent_standard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get plt_consent_standard;

  /// No description provided for @plt_consent_full.
  ///
  /// In en, this message translates to:
  /// **'Full diagnostic'**
  String get plt_consent_full;

  /// No description provided for @plt_cycle_monthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get plt_cycle_monthly;

  /// No description provided for @plt_cycle_yearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get plt_cycle_yearly;

  /// No description provided for @plt_ago_now.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get plt_ago_now;

  /// No description provided for @plt_ago_minutes.
  ///
  /// In en, this message translates to:
  /// **'{n} min'**
  String plt_ago_minutes(int n);

  /// No description provided for @plt_ago_hours.
  ///
  /// In en, this message translates to:
  /// **'{n} h'**
  String plt_ago_hours(int n);

  /// No description provided for @plt_ago_days.
  ///
  /// In en, this message translates to:
  /// **'{n} d'**
  String plt_ago_days(int n);

  /// No description provided for @plt_limit_users.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get plt_limit_users;

  /// No description provided for @plt_limit_screens.
  ///
  /// In en, this message translates to:
  /// **'Screens'**
  String get plt_limit_screens;

  /// No description provided for @plt_limit_outlets.
  ///
  /// In en, this message translates to:
  /// **'Outlets'**
  String get plt_limit_outlets;

  /// No description provided for @plt_limit_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp messages / month'**
  String get plt_limit_whatsapp;

  /// No description provided for @plt_limit_ai.
  ///
  /// In en, this message translates to:
  /// **'AI credits / month'**
  String get plt_limit_ai;

  /// No description provided for @plt_limit_storage.
  ///
  /// In en, this message translates to:
  /// **'Storage (GB)'**
  String get plt_limit_storage;

  /// No description provided for @plt_stage_off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get plt_stage_off;

  /// No description provided for @plt_stage_internal.
  ///
  /// In en, this message translates to:
  /// **'Internal'**
  String get plt_stage_internal;

  /// No description provided for @plt_stage_beta.
  ///
  /// In en, this message translates to:
  /// **'Beta'**
  String get plt_stage_beta;

  /// No description provided for @plt_stage_25.
  ///
  /// In en, this message translates to:
  /// **'25%'**
  String get plt_stage_25;

  /// No description provided for @plt_stage_all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get plt_stage_all;

  /// No description provided for @plt_inv_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get plt_inv_paid;

  /// No description provided for @plt_inv_overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get plt_inv_overdue;

  /// No description provided for @plt_inv_void.
  ///
  /// In en, this message translates to:
  /// **'Void'**
  String get plt_inv_void;

  /// No description provided for @plt_inv_draft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get plt_inv_draft;

  /// No description provided for @plt_inv_issued.
  ///
  /// In en, this message translates to:
  /// **'Issued'**
  String get plt_inv_issued;

  /// No description provided for @plt_req_upgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to {plan}'**
  String plt_req_upgrade(String plan);

  /// No description provided for @plt_req_downgrade.
  ///
  /// In en, this message translates to:
  /// **'Downgrade to {plan}'**
  String plt_req_downgrade(String plan);

  /// No description provided for @plt_req_add_addon.
  ///
  /// In en, this message translates to:
  /// **'Add {addon}'**
  String plt_req_add_addon(String addon);

  /// No description provided for @plt_req_remove_addon.
  ///
  /// In en, this message translates to:
  /// **'Remove {addon}'**
  String plt_req_remove_addon(String addon);

  /// No description provided for @plt_req_cycle.
  ///
  /// In en, this message translates to:
  /// **'Change billing to {cycle}'**
  String plt_req_cycle(String cycle);

  /// No description provided for @plt_signin_kicker.
  ///
  /// In en, this message translates to:
  /// **'PLATFORM CONSOLE · STAFF ONLY'**
  String get plt_signin_kicker;

  /// No description provided for @plt_signin_title.
  ///
  /// In en, this message translates to:
  /// **'Pub ERP platform'**
  String get plt_signin_title;

  /// No description provided for @plt_signin_subtitle.
  ///
  /// In en, this message translates to:
  /// **'For Super Admins and Support agents. Venue staff sign in at the venue app.'**
  String get plt_signin_subtitle;

  /// No description provided for @plt_signin_footer.
  ///
  /// In en, this message translates to:
  /// **'Every platform sign-in is logged. Access needs company VPN or an approved IP.'**
  String get plt_signin_footer;

  /// No description provided for @plt_step_of.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}'**
  String plt_step_of(int step, int total);

  /// No description provided for @plt_signin_heading.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get plt_signin_heading;

  /// No description provided for @plt_email.
  ///
  /// In en, this message translates to:
  /// **'Work email'**
  String get plt_email;

  /// No description provided for @plt_password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get plt_password;

  /// No description provided for @plt_continue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get plt_continue;

  /// No description provided for @plt_signin_sso.
  ///
  /// In en, this message translates to:
  /// **'Single sign-on with your company account is also supported.'**
  String get plt_signin_sso;

  /// No description provided for @plt_enrol_heading.
  ///
  /// In en, this message translates to:
  /// **'Set up your authenticator'**
  String get plt_enrol_heading;

  /// No description provided for @plt_enrol_hint.
  ///
  /// In en, this message translates to:
  /// **'Scan this QR code with an authenticator app, or type the secret in. Then enter the 6-digit code it shows.'**
  String get plt_enrol_hint;

  /// No description provided for @plt_enrol_secret_label.
  ///
  /// In en, this message translates to:
  /// **'Secret key'**
  String get plt_enrol_secret_label;

  /// No description provided for @plt_code_heading.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit code'**
  String get plt_code_heading;

  /// No description provided for @plt_code_hint.
  ///
  /// In en, this message translates to:
  /// **'From your authenticator app. Codes change every 30 seconds.'**
  String get plt_code_hint;

  /// No description provided for @plt_code_label.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get plt_code_label;

  /// No description provided for @plt_trust_browser.
  ///
  /// In en, this message translates to:
  /// **'Trust this browser for 12 hours'**
  String get plt_trust_browser;

  /// No description provided for @plt_verify.
  ///
  /// In en, this message translates to:
  /// **'Verify & sign in'**
  String get plt_verify;

  /// No description provided for @plt_use_other_account.
  ///
  /// In en, this message translates to:
  /// **'Use a different account'**
  String get plt_use_other_account;

  /// No description provided for @plt_lost_device.
  ///
  /// In en, this message translates to:
  /// **'Lost your device? Another Super Admin must reset your 2FA.'**
  String get plt_lost_device;

  /// No description provided for @plt_console_title.
  ///
  /// In en, this message translates to:
  /// **'Platform console'**
  String get plt_console_title;

  /// No description provided for @plt_tab_tenants.
  ///
  /// In en, this message translates to:
  /// **'Tenants'**
  String get plt_tab_tenants;

  /// No description provided for @plt_tab_plans.
  ///
  /// In en, this message translates to:
  /// **'Plans & features'**
  String get plt_tab_plans;

  /// No description provided for @plt_tab_revenue.
  ///
  /// In en, this message translates to:
  /// **'Usage & revenue'**
  String get plt_tab_revenue;

  /// No description provided for @plt_tab_support.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get plt_tab_support;

  /// No description provided for @plt_role_super_admin.
  ///
  /// In en, this message translates to:
  /// **'Super Admin'**
  String get plt_role_super_admin;

  /// No description provided for @plt_role_support.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get plt_role_support;

  /// No description provided for @plt_sign_out.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get plt_sign_out;

  /// No description provided for @plt_tenants_title.
  ///
  /// In en, this message translates to:
  /// **'Tenants'**
  String get plt_tenants_title;

  /// No description provided for @plt_tenants_title_count.
  ///
  /// In en, this message translates to:
  /// **'Tenants · {count}'**
  String plt_tenants_title_count(int count);

  /// No description provided for @plt_new_tenant.
  ///
  /// In en, this message translates to:
  /// **'New tenant'**
  String get plt_new_tenant;

  /// No description provided for @plt_tenants_empty.
  ///
  /// In en, this message translates to:
  /// **'No tenants match these filters.'**
  String get plt_tenants_empty;

  /// No description provided for @plt_requests_title.
  ///
  /// In en, this message translates to:
  /// **'Plan requests · {count}'**
  String plt_requests_title(int count);

  /// No description provided for @plt_filter_plan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get plt_filter_plan;

  /// No description provided for @plt_filter_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get plt_filter_status;

  /// No description provided for @plt_filter_all_plans.
  ///
  /// In en, this message translates to:
  /// **'All plans'**
  String get plt_filter_all_plans;

  /// No description provided for @plt_filter_all_statuses.
  ///
  /// In en, this message translates to:
  /// **'All statuses'**
  String get plt_filter_all_statuses;

  /// No description provided for @plt_col_tenant.
  ///
  /// In en, this message translates to:
  /// **'Tenant'**
  String get plt_col_tenant;

  /// No description provided for @plt_col_plan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get plt_col_plan;

  /// No description provided for @plt_col_outlets.
  ///
  /// In en, this message translates to:
  /// **'Outlets'**
  String get plt_col_outlets;

  /// No description provided for @plt_col_mrr.
  ///
  /// In en, this message translates to:
  /// **'MRR'**
  String get plt_col_mrr;

  /// No description provided for @plt_col_health.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get plt_col_health;

  /// No description provided for @plt_col_status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get plt_col_status;

  /// No description provided for @plt_col_last_active.
  ///
  /// In en, this message translates to:
  /// **'Last active'**
  String get plt_col_last_active;

  /// No description provided for @plt_addons_count.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 add-on} other{{count} add-ons}}'**
  String plt_addons_count(int count);

  /// No description provided for @plt_plan_trial_suffix.
  ///
  /// In en, this message translates to:
  /// **'trial'**
  String get plt_plan_trial_suffix;

  /// No description provided for @plt_toast_tenant_created.
  ///
  /// In en, this message translates to:
  /// **'Tenant created.'**
  String get plt_toast_tenant_created;

  /// No description provided for @plt_toast_request_approved.
  ///
  /// In en, this message translates to:
  /// **'Request approved.'**
  String get plt_toast_request_approved;

  /// No description provided for @plt_toast_request_rejected.
  ///
  /// In en, this message translates to:
  /// **'Request rejected.'**
  String get plt_toast_request_rejected;

  /// No description provided for @plt_detail_plan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get plt_detail_plan;

  /// No description provided for @plt_detail_billing.
  ///
  /// In en, this message translates to:
  /// **'Billing'**
  String get plt_detail_billing;

  /// No description provided for @plt_renews_on.
  ///
  /// In en, this message translates to:
  /// **'Renews {date}'**
  String plt_renews_on(String date);

  /// No description provided for @plt_since.
  ///
  /// In en, this message translates to:
  /// **'{status} since {date}'**
  String plt_since(String status, String date);

  /// No description provided for @plt_addons_heading.
  ///
  /// In en, this message translates to:
  /// **'Add-ons'**
  String get plt_addons_heading;

  /// No description provided for @plt_effective.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get plt_effective;

  /// No description provided for @plt_effective_now.
  ///
  /// In en, this message translates to:
  /// **'Now (prorated)'**
  String get plt_effective_now;

  /// No description provided for @plt_effective_renewal.
  ///
  /// In en, this message translates to:
  /// **'At renewal'**
  String get plt_effective_renewal;

  /// No description provided for @plt_apply_plan.
  ///
  /// In en, this message translates to:
  /// **'Apply plan change'**
  String get plt_apply_plan;

  /// No description provided for @plt_overrides_heading.
  ///
  /// In en, this message translates to:
  /// **'Overrides for this tenant'**
  String get plt_overrides_heading;

  /// No description provided for @plt_overrides_none.
  ///
  /// In en, this message translates to:
  /// **'No feature overrides.'**
  String get plt_overrides_none;

  /// No description provided for @plt_override_until.
  ///
  /// In en, this message translates to:
  /// **'Pilot until {date}'**
  String plt_override_until(String date);

  /// No description provided for @plt_add_override.
  ///
  /// In en, this message translates to:
  /// **'Add a feature override'**
  String get plt_add_override;

  /// No description provided for @plt_limits_heading.
  ///
  /// In en, this message translates to:
  /// **'Limit overrides'**
  String get plt_limits_heading;

  /// No description provided for @plt_plan_limit.
  ///
  /// In en, this message translates to:
  /// **'Plan: {limit}'**
  String plt_plan_limit(int limit);

  /// No description provided for @plt_plan_limit_unlimited.
  ///
  /// In en, this message translates to:
  /// **'Plan: unlimited'**
  String get plt_plan_limit_unlimited;

  /// No description provided for @plt_overrides_reason.
  ///
  /// In en, this message translates to:
  /// **'Reason for overrides'**
  String get plt_overrides_reason;

  /// No description provided for @plt_flags_heading.
  ///
  /// In en, this message translates to:
  /// **'Beta and feature flags'**
  String get plt_flags_heading;

  /// No description provided for @plt_beta_tenant.
  ///
  /// In en, this message translates to:
  /// **'Beta tenant'**
  String get plt_beta_tenant;

  /// No description provided for @plt_flag_follows_rollout.
  ///
  /// In en, this message translates to:
  /// **'Follows the rollout stage'**
  String get plt_flag_follows_rollout;

  /// No description provided for @plt_support_access.
  ///
  /// In en, this message translates to:
  /// **'Support access: {level} (set by the tenant). Viewing as the tenant needs their approval each time.'**
  String plt_support_access(String level);

  /// No description provided for @plt_reactivate.
  ///
  /// In en, this message translates to:
  /// **'Reactivate'**
  String get plt_reactivate;

  /// No description provided for @plt_suspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get plt_suspend;

  /// No description provided for @plt_ask_view_as.
  ///
  /// In en, this message translates to:
  /// **'Ask to view as tenant'**
  String get plt_ask_view_as;

  /// No description provided for @plt_save_overrides.
  ///
  /// In en, this message translates to:
  /// **'Save overrides'**
  String get plt_save_overrides;

  /// No description provided for @plt_suspend_title.
  ///
  /// In en, this message translates to:
  /// **'Suspend {name}?'**
  String plt_suspend_title(String name);

  /// No description provided for @plt_suspend_message.
  ///
  /// In en, this message translates to:
  /// **'The tenant can sign in but only sees Subscription, invoices and data export. Data is never deleted.'**
  String get plt_suspend_message;

  /// No description provided for @plt_view_as_title.
  ///
  /// In en, this message translates to:
  /// **'Ask to view as {name}'**
  String plt_view_as_title(String name);

  /// No description provided for @plt_view_as_message.
  ///
  /// In en, this message translates to:
  /// **'The tenant admin must approve each time. The session is read-only and logged.'**
  String get plt_view_as_message;

  /// No description provided for @plt_view_as_send.
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get plt_view_as_send;

  /// No description provided for @plt_reason_label.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get plt_reason_label;

  /// No description provided for @plt_toast_plan_saved.
  ///
  /// In en, this message translates to:
  /// **'Plan change applied.'**
  String get plt_toast_plan_saved;

  /// No description provided for @plt_toast_overrides_saved.
  ///
  /// In en, this message translates to:
  /// **'Overrides saved.'**
  String get plt_toast_overrides_saved;

  /// No description provided for @plt_toast_suspended.
  ///
  /// In en, this message translates to:
  /// **'Tenant suspended.'**
  String get plt_toast_suspended;

  /// No description provided for @plt_toast_reactivated.
  ///
  /// In en, this message translates to:
  /// **'Tenant reactivated.'**
  String get plt_toast_reactivated;

  /// No description provided for @plt_toast_view_as_sent.
  ///
  /// In en, this message translates to:
  /// **'Request sent to the tenant admin.'**
  String get plt_toast_view_as_sent;

  /// No description provided for @plt_nt_title.
  ///
  /// In en, this message translates to:
  /// **'New tenant'**
  String get plt_nt_title;

  /// No description provided for @plt_nt_create.
  ///
  /// In en, this message translates to:
  /// **'Create tenant'**
  String get plt_nt_create;

  /// No description provided for @plt_nt_name.
  ///
  /// In en, this message translates to:
  /// **'Tenant name'**
  String get plt_nt_name;

  /// No description provided for @plt_nt_city.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get plt_nt_city;

  /// No description provided for @plt_nt_state.
  ///
  /// In en, this message translates to:
  /// **'State code'**
  String get plt_nt_state;

  /// No description provided for @plt_nt_gstin.
  ///
  /// In en, this message translates to:
  /// **'GSTIN (optional)'**
  String get plt_nt_gstin;

  /// No description provided for @plt_nt_plan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get plt_nt_plan;

  /// No description provided for @plt_nt_cycle.
  ///
  /// In en, this message translates to:
  /// **'Billing'**
  String get plt_nt_cycle;

  /// No description provided for @plt_nt_trial_days.
  ///
  /// In en, this message translates to:
  /// **'Trial days'**
  String get plt_nt_trial_days;

  /// No description provided for @plt_nt_trial_hint.
  ///
  /// In en, this message translates to:
  /// **'0 = paid from today'**
  String get plt_nt_trial_hint;

  /// No description provided for @plt_nt_admin_heading.
  ///
  /// In en, this message translates to:
  /// **'First admin'**
  String get plt_nt_admin_heading;

  /// No description provided for @plt_nt_admin_name.
  ///
  /// In en, this message translates to:
  /// **'Admin name'**
  String get plt_nt_admin_name;

  /// No description provided for @plt_nt_admin_username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get plt_nt_admin_username;

  /// No description provided for @plt_nt_admin_email.
  ///
  /// In en, this message translates to:
  /// **'Email (optional)'**
  String get plt_nt_admin_email;

  /// No description provided for @plt_nt_admin_phone.
  ///
  /// In en, this message translates to:
  /// **'Phone (optional)'**
  String get plt_nt_admin_phone;

  /// No description provided for @plt_nt_outlet_heading.
  ///
  /// In en, this message translates to:
  /// **'First outlet'**
  String get plt_nt_outlet_heading;

  /// No description provided for @plt_nt_outlet_name.
  ///
  /// In en, this message translates to:
  /// **'Outlet name'**
  String get plt_nt_outlet_name;

  /// No description provided for @plt_nt_outlet_code.
  ///
  /// In en, this message translates to:
  /// **'Outlet code'**
  String get plt_nt_outlet_code;

  /// No description provided for @plt_nt_timezone.
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get plt_nt_timezone;

  /// No description provided for @plt_nt_created_title.
  ///
  /// In en, this message translates to:
  /// **'Tenant created'**
  String get plt_nt_created_title;

  /// No description provided for @plt_nt_created_body.
  ///
  /// In en, this message translates to:
  /// **'{name} is ready. Send the admin this invite link; it works for 72 hours.'**
  String plt_nt_created_body(String name);

  /// No description provided for @plt_nt_invite_label.
  ///
  /// In en, this message translates to:
  /// **'Invite link'**
  String get plt_nt_invite_label;

  /// No description provided for @plt_nt_invite_hint.
  ///
  /// In en, this message translates to:
  /// **'The admin sets a password from this link.'**
  String get plt_nt_invite_hint;

  /// No description provided for @plt_plans_title.
  ///
  /// In en, this message translates to:
  /// **'Plans & features'**
  String get plt_plans_title;

  /// No description provided for @plt_history.
  ///
  /// In en, this message translates to:
  /// **'Version history'**
  String get plt_history;

  /// No description provided for @plt_publish.
  ///
  /// In en, this message translates to:
  /// **'Publish plan changes'**
  String get plt_publish;

  /// No description provided for @plt_plans_readonly.
  ///
  /// In en, this message translates to:
  /// **'You can read plans and rollouts. Only a Super Admin can change them.'**
  String get plt_plans_readonly;

  /// No description provided for @plt_publish_title.
  ///
  /// In en, this message translates to:
  /// **'Publish plan changes?'**
  String get plt_publish_title;

  /// No description provided for @plt_publish_message.
  ///
  /// In en, this message translates to:
  /// **'This publishes a new version of: {plans}. Existing customers keep their version until renewal and get 30 days notice.'**
  String plt_publish_message(String plans);

  /// No description provided for @plt_publish_confirm.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get plt_publish_confirm;

  /// No description provided for @plt_toast_published.
  ///
  /// In en, this message translates to:
  /// **'Published. Latest version is {version}.'**
  String plt_toast_published(int version);

  /// No description provided for @plt_toast_addon_saved.
  ///
  /// In en, this message translates to:
  /// **'Add-on saved.'**
  String get plt_toast_addon_saved;

  /// No description provided for @plt_custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get plt_custom;

  /// No description provided for @plt_unlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get plt_unlimited;

  /// No description provided for @plt_col_feature_limit.
  ///
  /// In en, this message translates to:
  /// **'Feature / limit'**
  String get plt_col_feature_limit;

  /// No description provided for @plt_price_month.
  ///
  /// In en, this message translates to:
  /// **'Price per month'**
  String get plt_price_month;

  /// No description provided for @plt_price_year.
  ///
  /// In en, this message translates to:
  /// **'Price per year'**
  String get plt_price_year;

  /// No description provided for @plt_mode_included.
  ///
  /// In en, this message translates to:
  /// **'Included'**
  String get plt_mode_included;

  /// No description provided for @plt_mode_addon.
  ///
  /// In en, this message translates to:
  /// **'Add-on'**
  String get plt_mode_addon;

  /// No description provided for @plt_mode_none.
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get plt_mode_none;

  /// No description provided for @plt_price_note.
  ///
  /// In en, this message translates to:
  /// **'Price changes apply to new subscriptions and renewals only. Existing customers get 30 days\' notice by email.'**
  String get plt_price_note;

  /// No description provided for @plt_addons_card.
  ///
  /// In en, this message translates to:
  /// **'Add-ons'**
  String get plt_addons_card;

  /// No description provided for @plt_per_month.
  ///
  /// In en, this message translates to:
  /// **'per month'**
  String get plt_per_month;

  /// No description provided for @plt_per_year.
  ///
  /// In en, this message translates to:
  /// **'per year'**
  String get plt_per_year;

  /// No description provided for @plt_history_title.
  ///
  /// In en, this message translates to:
  /// **'Version history'**
  String get plt_history_title;

  /// No description provided for @plt_version.
  ///
  /// In en, this message translates to:
  /// **'Version {number}'**
  String plt_version(int number);

  /// No description provided for @plt_rollout_title.
  ///
  /// In en, this message translates to:
  /// **'Feature rollout'**
  String get plt_rollout_title;

  /// No description provided for @plt_rollout_empty.
  ///
  /// In en, this message translates to:
  /// **'No feature flags yet.'**
  String get plt_rollout_empty;

  /// No description provided for @plt_flag_label.
  ///
  /// In en, this message translates to:
  /// **'Feature'**
  String get plt_flag_label;

  /// No description provided for @plt_stage_label.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get plt_stage_label;

  /// No description provided for @plt_flag_killed.
  ///
  /// In en, this message translates to:
  /// **'Killed for everyone. Reason: {reason}'**
  String plt_flag_killed(String reason);

  /// No description provided for @plt_beta_24h.
  ///
  /// In en, this message translates to:
  /// **'Last 24 h on beta'**
  String get plt_beta_24h;

  /// No description provided for @plt_beta_rates.
  ///
  /// In en, this message translates to:
  /// **'Error rate {error} (normal {normal}) · {events} events'**
  String plt_beta_rates(String error, String normal, String events);

  /// No description provided for @plt_beta_threshold.
  ///
  /// In en, this message translates to:
  /// **'Auto-rollback if errors go above {threshold}'**
  String plt_beta_threshold(String threshold);

  /// No description provided for @plt_unkill.
  ///
  /// In en, this message translates to:
  /// **'Switch back on'**
  String get plt_unkill;

  /// No description provided for @plt_kill_switch.
  ///
  /// In en, this message translates to:
  /// **'Kill switch'**
  String get plt_kill_switch;

  /// No description provided for @plt_move_to.
  ///
  /// In en, this message translates to:
  /// **'Move to {stage}'**
  String plt_move_to(String stage);

  /// No description provided for @plt_kill_title.
  ///
  /// In en, this message translates to:
  /// **'Kill {flag} for everyone?'**
  String plt_kill_title(String flag);

  /// No description provided for @plt_kill_message.
  ///
  /// In en, this message translates to:
  /// **'This turns the feature off for every tenant within 1 minute. It is logged and needs a reason.'**
  String get plt_kill_message;

  /// No description provided for @plt_kill_confirm.
  ///
  /// In en, this message translates to:
  /// **'Kill feature'**
  String get plt_kill_confirm;

  /// No description provided for @plt_kill_note.
  ///
  /// In en, this message translates to:
  /// **'The kill switch turns the feature off for every tenant within 1 minute. It\'s logged and needs a reason.'**
  String get plt_kill_note;

  /// No description provided for @plt_toast_stage.
  ///
  /// In en, this message translates to:
  /// **'Moved to {stage}.'**
  String plt_toast_stage(String stage);

  /// No description provided for @plt_toast_killed.
  ///
  /// In en, this message translates to:
  /// **'Feature killed.'**
  String get plt_toast_killed;

  /// No description provided for @plt_toast_unkilled.
  ///
  /// In en, this message translates to:
  /// **'Feature switched back on.'**
  String get plt_toast_unkilled;

  /// No description provided for @plt_revenue_title.
  ///
  /// In en, this message translates to:
  /// **'Usage & revenue'**
  String get plt_revenue_title;

  /// No description provided for @plt_kpi_mrr.
  ///
  /// In en, this message translates to:
  /// **'MRR'**
  String get plt_kpi_mrr;

  /// No description provided for @plt_kpi_mrr_change.
  ///
  /// In en, this message translates to:
  /// **'{change} this month'**
  String plt_kpi_mrr_change(String change);

  /// No description provided for @plt_kpi_paying.
  ///
  /// In en, this message translates to:
  /// **'Paying tenants'**
  String get plt_kpi_paying;

  /// No description provided for @plt_kpi_paying_delta.
  ///
  /// In en, this message translates to:
  /// **'{delta} this month'**
  String plt_kpi_paying_delta(String delta);

  /// No description provided for @plt_kpi_trials.
  ///
  /// In en, this message translates to:
  /// **'Trials'**
  String get plt_kpi_trials;

  /// No description provided for @plt_kpi_trials_convert.
  ///
  /// In en, this message translates to:
  /// **'{pct} convert'**
  String plt_kpi_trials_convert(String pct);

  /// No description provided for @plt_kpi_churn.
  ///
  /// In en, this message translates to:
  /// **'Churn (logo)'**
  String get plt_kpi_churn;

  /// No description provided for @plt_kpi_churn_count.
  ///
  /// In en, this message translates to:
  /// **'{count} this month'**
  String plt_kpi_churn_count(int count);

  /// No description provided for @plt_kpi_outlets.
  ///
  /// In en, this message translates to:
  /// **'Outlets live'**
  String get plt_kpi_outlets;

  /// No description provided for @plt_kpi_outlets_per.
  ///
  /// In en, this message translates to:
  /// **'{value} per tenant'**
  String plt_kpi_outlets_per(String value);

  /// No description provided for @plt_mrr_by_month.
  ///
  /// In en, this message translates to:
  /// **'MRR by month'**
  String get plt_mrr_by_month;

  /// No description provided for @plt_mrr_chart_label.
  ///
  /// In en, this message translates to:
  /// **'MRR by month, one bar per month'**
  String get plt_mrr_chart_label;

  /// No description provided for @plt_feature_use.
  ///
  /// In en, this message translates to:
  /// **'Feature use (share of tenants)'**
  String get plt_feature_use;

  /// No description provided for @plt_pass_through.
  ///
  /// In en, this message translates to:
  /// **'Pass-through costs vs add-on revenue · this month'**
  String get plt_pass_through;

  /// No description provided for @plt_pt_service.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get plt_pt_service;

  /// No description provided for @plt_pt_volume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get plt_pt_volume;

  /// No description provided for @plt_pt_cost.
  ///
  /// In en, this message translates to:
  /// **'Our cost'**
  String get plt_pt_cost;

  /// No description provided for @plt_pt_billed.
  ///
  /// In en, this message translates to:
  /// **'Billed to tenants'**
  String get plt_pt_billed;

  /// No description provided for @plt_pt_margin.
  ///
  /// In en, this message translates to:
  /// **'Margin'**
  String get plt_pt_margin;

  /// No description provided for @plt_svc_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp messages'**
  String get plt_svc_whatsapp;

  /// No description provided for @plt_svc_ai.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant credits'**
  String get plt_svc_ai;

  /// No description provided for @plt_svc_sms.
  ///
  /// In en, this message translates to:
  /// **'SMS fallback'**
  String get plt_svc_sms;

  /// No description provided for @plt_invoices_title.
  ///
  /// In en, this message translates to:
  /// **'SaaS invoices'**
  String get plt_invoices_title;

  /// No description provided for @plt_invoices_empty.
  ///
  /// In en, this message translates to:
  /// **'No invoices match this filter.'**
  String get plt_invoices_empty;

  /// No description provided for @plt_inv_due.
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String plt_inv_due(String date);

  /// No description provided for @plt_record_payment.
  ///
  /// In en, this message translates to:
  /// **'Record payment'**
  String get plt_record_payment;

  /// No description provided for @plt_pdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get plt_pdf;

  /// No description provided for @plt_toast_payment_recorded.
  ///
  /// In en, this message translates to:
  /// **'Payment recorded for {number}.'**
  String plt_toast_payment_recorded(String number);

  /// No description provided for @plt_toast_pdf.
  ///
  /// In en, this message translates to:
  /// **'PDF ready: {file}'**
  String plt_toast_pdf(String file);

  /// No description provided for @plt_pay_title.
  ///
  /// In en, this message translates to:
  /// **'Record payment · {number}'**
  String plt_pay_title(String number);

  /// No description provided for @plt_pay_amount.
  ///
  /// In en, this message translates to:
  /// **'Invoice total {amount}'**
  String plt_pay_amount(String amount);

  /// No description provided for @plt_pay_date.
  ///
  /// In en, this message translates to:
  /// **'Paid on (yyyy-mm-dd)'**
  String get plt_pay_date;

  /// No description provided for @plt_pay_method.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get plt_pay_method;

  /// No description provided for @plt_pay_reference.
  ///
  /// In en, this message translates to:
  /// **'Reference (UTR, cheque no.)'**
  String get plt_pay_reference;

  /// No description provided for @plt_pay_save.
  ///
  /// In en, this message translates to:
  /// **'Record payment'**
  String get plt_pay_save;

  /// No description provided for @plt_method_bank.
  ///
  /// In en, this message translates to:
  /// **'Bank transfer'**
  String get plt_method_bank;

  /// No description provided for @plt_method_upi.
  ///
  /// In en, this message translates to:
  /// **'UPI'**
  String get plt_method_upi;

  /// No description provided for @plt_method_cheque.
  ///
  /// In en, this message translates to:
  /// **'Cheque'**
  String get plt_method_cheque;

  /// No description provided for @plt_method_other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get plt_method_other;

  /// No description provided for @plt_support_title.
  ///
  /// In en, this message translates to:
  /// **'Tenant health'**
  String get plt_support_title;

  /// No description provided for @plt_p1_incidents.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 P1 incident} other{{count} P1 incidents}}'**
  String plt_p1_incidents(int count);

  /// No description provided for @plt_tickets_open.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 ticket open} other{{count} tickets open}}'**
  String plt_tickets_open(int count);

  /// No description provided for @plt_support_search_hint.
  ///
  /// In en, this message translates to:
  /// **'Search tenant or ticket'**
  String get plt_support_search_hint;

  /// No description provided for @plt_support_empty.
  ///
  /// In en, this message translates to:
  /// **'No tenants match.'**
  String get plt_support_empty;

  /// No description provided for @plt_support_pick.
  ///
  /// In en, this message translates to:
  /// **'Pick a tenant to see its health.'**
  String get plt_support_pick;

  /// No description provided for @plt_tickets_heading.
  ///
  /// In en, this message translates to:
  /// **'Ticket queue'**
  String get plt_tickets_heading;

  /// No description provided for @plt_panel_title.
  ///
  /// In en, this message translates to:
  /// **'{name} · {city} · {outlets, plural, =1{1 outlet} other{{outlets} outlets}}'**
  String plt_panel_title(String name, String city, int outlets);

  /// No description provided for @plt_panel_subtitle.
  ///
  /// In en, this message translates to:
  /// **'Plan {plan} · app {version} · access level {level} (set by tenant)'**
  String plt_panel_subtitle(String plan, String version, String level);

  /// No description provided for @plt_request_session.
  ///
  /// In en, this message translates to:
  /// **'Request live session'**
  String get plt_request_session;

  /// No description provided for @plt_sig_error_rate.
  ///
  /// In en, this message translates to:
  /// **'Error rate'**
  String get plt_sig_error_rate;

  /// No description provided for @plt_sig_failed_payments.
  ///
  /// In en, this message translates to:
  /// **'Failed payments'**
  String get plt_sig_failed_payments;

  /// No description provided for @plt_sig_devices.
  ///
  /// In en, this message translates to:
  /// **'Devices online'**
  String get plt_sig_devices;

  /// No description provided for @plt_sig_sync_backlog.
  ///
  /// In en, this message translates to:
  /// **'Sync backlog'**
  String get plt_sig_sync_backlog;

  /// No description provided for @plt_live_logs.
  ///
  /// In en, this message translates to:
  /// **'Live logs'**
  String get plt_live_logs;

  /// No description provided for @plt_log_level.
  ///
  /// In en, this message translates to:
  /// **'Level'**
  String get plt_log_level;

  /// No description provided for @plt_log_warn_error.
  ///
  /// In en, this message translates to:
  /// **'Errors & warnings'**
  String get plt_log_warn_error;

  /// No description provided for @plt_log_errors.
  ///
  /// In en, this message translates to:
  /// **'Errors only'**
  String get plt_log_errors;

  /// No description provided for @plt_log_all.
  ///
  /// In en, this message translates to:
  /// **'Everything (info and up)'**
  String get plt_log_all;

  /// No description provided for @plt_log_filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get plt_log_filter;

  /// No description provided for @plt_log_filter_hint.
  ///
  /// In en, this message translates to:
  /// **'Filter, e.g. payment'**
  String get plt_log_filter_hint;

  /// No description provided for @plt_logs_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show yet.'**
  String get plt_logs_empty;

  /// No description provided for @plt_logs_note.
  ///
  /// In en, this message translates to:
  /// **'Names, phone numbers and amounts are masked before they leave the venue. Card data never reaches logs.'**
  String get plt_logs_note;

  /// No description provided for @plt_toast_session_requested.
  ///
  /// In en, this message translates to:
  /// **'Live session requested.'**
  String get plt_toast_session_requested;

  /// No description provided for @plt_session_title.
  ///
  /// In en, this message translates to:
  /// **'Live session for {name}'**
  String plt_session_title(String name);

  /// No description provided for @plt_session_message.
  ///
  /// In en, this message translates to:
  /// **'The tenant admin approves each session. Say why you need it.'**
  String get plt_session_message;

  /// No description provided for @plt_session_minutes.
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get plt_session_minutes;

  /// No description provided for @plt_minutes.
  ///
  /// In en, this message translates to:
  /// **'{count} minutes'**
  String plt_minutes(int count);

  /// No description provided for @plt_session_allow_actions.
  ///
  /// In en, this message translates to:
  /// **'Allow actions (restart, clear print queue, flags)'**
  String get plt_session_allow_actions;

  /// No description provided for @plt_session_send.
  ///
  /// In en, this message translates to:
  /// **'Send request'**
  String get plt_session_send;

  /// No description provided for @plt_session_page_title.
  ///
  /// In en, this message translates to:
  /// **'Live session · {name}'**
  String plt_session_page_title(String name);

  /// No description provided for @plt_session_ticket_title.
  ///
  /// In en, this message translates to:
  /// **'Ticket #{number} · “{subject}”'**
  String plt_session_ticket_title(int number, String subject);

  /// No description provided for @plt_act_refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh config'**
  String get plt_act_refresh;

  /// No description provided for @plt_act_refresh_hint.
  ///
  /// In en, this message translates to:
  /// **'Reload printer routing from the server'**
  String get plt_act_refresh_hint;

  /// No description provided for @plt_act_clear_queue.
  ///
  /// In en, this message translates to:
  /// **'Clear print queue'**
  String get plt_act_clear_queue;

  /// No description provided for @plt_act_clear_queue_hint.
  ///
  /// In en, this message translates to:
  /// **'Remove stuck or duplicate print jobs'**
  String get plt_act_clear_queue_hint;

  /// No description provided for @plt_act_restart.
  ///
  /// In en, this message translates to:
  /// **'Restart POS app'**
  String get plt_act_restart;

  /// No description provided for @plt_act_restart_hint.
  ///
  /// In en, this message translates to:
  /// **'Open orders are saved first'**
  String get plt_act_restart_hint;

  /// No description provided for @plt_act_verbose.
  ///
  /// In en, this message translates to:
  /// **'Verbose logs for 1 hour'**
  String get plt_act_verbose;

  /// No description provided for @plt_act_verbose_hint.
  ///
  /// In en, this message translates to:
  /// **'Allowed by this session'**
  String get plt_act_verbose_hint;

  /// No description provided for @plt_act_rollback.
  ///
  /// In en, this message translates to:
  /// **'Roll back feature flag'**
  String get plt_act_rollback;

  /// No description provided for @plt_act_rollback_hint.
  ///
  /// In en, this message translates to:
  /// **'Turns the flag off for this tenant only'**
  String get plt_act_rollback_hint;

  /// No description provided for @plt_act_run.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get plt_act_run;

  /// No description provided for @plt_act_turn_on.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get plt_act_turn_on;

  /// No description provided for @plt_act_roll_back.
  ///
  /// In en, this message translates to:
  /// **'Roll back'**
  String get plt_act_roll_back;

  /// No description provided for @plt_act_confirm_title.
  ///
  /// In en, this message translates to:
  /// **'Run “{action}”?'**
  String plt_act_confirm_title(String action);

  /// No description provided for @plt_act_confirm_message.
  ///
  /// In en, this message translates to:
  /// **'This runs on the tenant’s device and is visible in their access log.'**
  String get plt_act_confirm_message;

  /// No description provided for @plt_flag_key.
  ///
  /// In en, this message translates to:
  /// **'Feature flag'**
  String get plt_flag_key;

  /// No description provided for @plt_toast_action_done.
  ///
  /// In en, this message translates to:
  /// **'{action}: done.'**
  String plt_toast_action_done(String action);

  /// No description provided for @plt_what_happened.
  ///
  /// In en, this message translates to:
  /// **'What happened'**
  String get plt_what_happened;

  /// No description provided for @plt_timeline_empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing logged yet.'**
  String get plt_timeline_empty;

  /// No description provided for @plt_note_label.
  ///
  /// In en, this message translates to:
  /// **'Add a note'**
  String get plt_note_label;

  /// No description provided for @plt_note_add.
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get plt_note_add;

  /// No description provided for @plt_close_ticket_title.
  ///
  /// In en, this message translates to:
  /// **'Close the ticket'**
  String get plt_close_ticket_title;

  /// No description provided for @plt_resolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get plt_resolution;

  /// No description provided for @plt_res_config.
  ///
  /// In en, this message translates to:
  /// **'Fixed by config / flag change'**
  String get plt_res_config;

  /// No description provided for @plt_res_restart.
  ///
  /// In en, this message translates to:
  /// **'Fixed by restart'**
  String get plt_res_restart;

  /// No description provided for @plt_res_code.
  ///
  /// In en, this message translates to:
  /// **'Needs a code fix'**
  String get plt_res_code;

  /// No description provided for @plt_customer_message.
  ///
  /// In en, this message translates to:
  /// **'Message to the customer'**
  String get plt_customer_message;

  /// No description provided for @plt_end_session_now.
  ///
  /// In en, this message translates to:
  /// **'End live session now'**
  String get plt_end_session_now;

  /// No description provided for @plt_keep_open.
  ///
  /// In en, this message translates to:
  /// **'Keep open'**
  String get plt_keep_open;

  /// No description provided for @plt_close_notify.
  ///
  /// In en, this message translates to:
  /// **'Close ticket & notify'**
  String get plt_close_notify;

  /// No description provided for @plt_close_note.
  ///
  /// In en, this message translates to:
  /// **'The customer sees this in Monitoring › Support access log.'**
  String get plt_close_note;

  /// No description provided for @plt_toast_ticket_closed.
  ///
  /// In en, this message translates to:
  /// **'Ticket closed. The customer was notified.'**
  String get plt_toast_ticket_closed;

  /// No description provided for @plt_end_title.
  ///
  /// In en, this message translates to:
  /// **'End the live session?'**
  String get plt_end_title;

  /// No description provided for @plt_end_message.
  ///
  /// In en, this message translates to:
  /// **'Access stops right away for you and the tenant sees it ended.'**
  String get plt_end_message;

  /// No description provided for @plt_end_session.
  ///
  /// In en, this message translates to:
  /// **'End session'**
  String get plt_end_session;

  /// No description provided for @plt_toast_session_ended.
  ///
  /// In en, this message translates to:
  /// **'Session ended.'**
  String get plt_toast_session_ended;

  /// No description provided for @plt_banner_waiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {tenant} to approve this session…'**
  String plt_banner_waiting(String tenant);

  /// No description provided for @plt_banner_live.
  ///
  /// In en, this message translates to:
  /// **'Live session approved by {approver} · {device} · logs and actions'**
  String plt_banner_live(String approver, String device);

  /// No description provided for @plt_banner_declined.
  ///
  /// In en, this message translates to:
  /// **'The tenant declined this session.'**
  String get plt_banner_declined;

  /// No description provided for @plt_banner_ended.
  ///
  /// In en, this message translates to:
  /// **'This session has ended.'**
  String get plt_banner_ended;

  /// No description provided for @plt_banner_ends_in.
  ///
  /// In en, this message translates to:
  /// **'Ends in {time} · everything is logged'**
  String plt_banner_ends_in(String time);

  /// No description provided for @bill_action.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp bill'**
  String get bill_action;

  /// No description provided for @bill_title.
  ///
  /// In en, this message translates to:
  /// **'Send bill on WhatsApp'**
  String get bill_title;

  /// No description provided for @bill_phone.
  ///
  /// In en, this message translates to:
  /// **'Guest\'s mobile number'**
  String get bill_phone;

  /// No description provided for @bill_phone_on_file.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to use the customer\'s number, {phone}'**
  String bill_phone_on_file(String phone);

  /// No description provided for @bill_consent.
  ///
  /// In en, this message translates to:
  /// **'The guest asked for the bill on WhatsApp'**
  String get bill_consent;

  /// No description provided for @bill_send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get bill_send;

  /// No description provided for @bill_close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get bill_close;

  /// No description provided for @bill_open_whatsapp.
  ///
  /// In en, this message translates to:
  /// **'Open WhatsApp'**
  String get bill_open_whatsapp;

  /// No description provided for @bill_not_live.
  ///
  /// In en, this message translates to:
  /// **'The venue\'s WhatsApp number is not connected yet. Open WhatsApp sends the bill from this device instead.'**
  String get bill_not_live;

  /// No description provided for @bill_open_failed.
  ///
  /// In en, this message translates to:
  /// **'Could not open WhatsApp on this device.'**
  String get bill_open_failed;

  /// No description provided for @bill_sent.
  ///
  /// In en, this message translates to:
  /// **'Sending the bill to {phone}'**
  String bill_sent(String phone);

  /// No description provided for @bill_last.
  ///
  /// In en, this message translates to:
  /// **'Last sent to {phone}: {status}'**
  String bill_last(String phone, String status);

  /// No description provided for @bill_status_queued.
  ///
  /// In en, this message translates to:
  /// **'sending'**
  String get bill_status_queued;

  /// No description provided for @bill_status_sent.
  ///
  /// In en, this message translates to:
  /// **'sent'**
  String get bill_status_sent;

  /// No description provided for @bill_status_delivered.
  ///
  /// In en, this message translates to:
  /// **'delivered'**
  String get bill_status_delivered;

  /// No description provided for @bill_status_read.
  ///
  /// In en, this message translates to:
  /// **'read'**
  String get bill_status_read;

  /// No description provided for @bill_status_failed.
  ///
  /// In en, this message translates to:
  /// **'not delivered'**
  String get bill_status_failed;

  /// No description provided for @bill_pub_invoice.
  ///
  /// In en, this message translates to:
  /// **'Invoice {number}'**
  String bill_pub_invoice(String number);

  /// No description provided for @bill_pub_order.
  ///
  /// In en, this message translates to:
  /// **'Order {number}'**
  String bill_pub_order(String number);

  /// No description provided for @bill_pub_table.
  ///
  /// In en, this message translates to:
  /// **'Table {name}'**
  String bill_pub_table(String name);

  /// No description provided for @bill_pub_paid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get bill_pub_paid;

  /// No description provided for @bill_pub_refunded.
  ///
  /// In en, this message translates to:
  /// **'Refunded'**
  String get bill_pub_refunded;

  /// No description provided for @bill_pub_cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get bill_pub_cancelled;

  /// No description provided for @bill_pub_subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get bill_pub_subtotal;

  /// No description provided for @bill_pub_discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get bill_pub_discount;

  /// No description provided for @bill_pub_service.
  ///
  /// In en, this message translates to:
  /// **'Service charge'**
  String get bill_pub_service;

  /// No description provided for @bill_pub_round_off.
  ///
  /// In en, this message translates to:
  /// **'Round off'**
  String get bill_pub_round_off;

  /// No description provided for @bill_pub_total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get bill_pub_total;

  /// No description provided for @bill_pub_tip.
  ///
  /// In en, this message translates to:
  /// **'Tip'**
  String get bill_pub_tip;

  /// No description provided for @bill_pub_paid_by.
  ///
  /// In en, this message translates to:
  /// **'Paid by {method}'**
  String bill_pub_paid_by(String method);

  /// No description provided for @bill_pub_refund.
  ///
  /// In en, this message translates to:
  /// **'Refund'**
  String get bill_pub_refund;

  /// No description provided for @bill_pub_cash.
  ///
  /// In en, this message translates to:
  /// **'cash'**
  String get bill_pub_cash;

  /// No description provided for @bill_pub_card.
  ///
  /// In en, this message translates to:
  /// **'card'**
  String get bill_pub_card;

  /// No description provided for @bill_pub_other.
  ///
  /// In en, this message translates to:
  /// **'other'**
  String get bill_pub_other;

  /// No description provided for @bill_pub_not_found.
  ///
  /// In en, this message translates to:
  /// **'Bill not found'**
  String get bill_pub_not_found;

  /// No description provided for @bill_pub_not_found_body.
  ///
  /// In en, this message translates to:
  /// **'Check the link in your WhatsApp message, or ask the venue to send it again.'**
  String get bill_pub_not_found_body;

  /// No description provided for @bill_pub_error.
  ///
  /// In en, this message translates to:
  /// **'Could not load the bill'**
  String get bill_pub_error;

  /// No description provided for @bill_pub_retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get bill_pub_retry;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi', 'ta'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
    case 'ta':
      return AppLocalizationsTa();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
