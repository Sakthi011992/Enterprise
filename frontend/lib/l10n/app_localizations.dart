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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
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
