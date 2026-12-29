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
    return '$outlet · Waiting list';
  }

  @override
  String get queueMonitorNowCalling => 'Now calling';

  @override
  String get queueMonitorCallMessage =>
      'Your table is ready. Please come to the host desk.';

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
    return '~$minutes min';
  }

  @override
  String get queueMonitorScanToJoin => 'Scan to join the queue from your phone';

  @override
  String get queueMonitorFooterPrivacy =>
      'Names are shortened for privacy. Updates are also sent on WhatsApp.';

  @override
  String queueMonitorFooterDrink(int age) {
    return 'Please drink responsibly · $age+ only';
  }

  @override
  String get queueMonitorReconnecting => 'Reconnecting…';

  @override
  String get queueMonitorConnecting => 'Connecting to the waiting list…';

  @override
  String get queueMonitorUnpaired =>
      'This screen is not paired. Enter the TV device key, then reload.';

  @override
  String get queueMonitorSetKey => 'Enter device key';

  @override
  String queuePublicJoinAt(String outlet) {
    return 'Join the queue at $outlet';
  }

  @override
  String get queuePublicJoinTitle => 'Join the queue';

  @override
  String queuePublicWaitHint(int minutes) {
    return 'Wait for your party size is about $minutes min';
  }

  @override
  String get queuePublicPausedTitle =>
      'The queue is paused, please ask the host';

  @override
  String get queuePublicPausedBody =>
      'New guests can still be added at the host desk.';

  @override
  String get queuePublicSelfJoinOffTitle => 'Joining from your phone is off';

  @override
  String get queuePublicSelfJoinOffBody =>
      'Please ask the host to add you to the queue.';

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
    return '$count guests';
  }

  @override
  String get queuePublicConsent =>
      'I agree to get queue updates on WhatsApp. Required to join the queue.';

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
    return 'Enter a 10-digit mobile number ($count digits entered)';
  }

  @override
  String get queuePublicErrConsent =>
      'WhatsApp consent is needed to send updates';

  @override
  String get queuePublicErrParty => 'Choose a party size between 1 and 30';

  @override
  String get queuePublicErrGeneric => 'Something went wrong. Please try again.';

  @override
  String get queuePublicErrOffline =>
      'You\'re offline. Check your connection and try again.';

  @override
  String get queuePublicRetry => 'Try again';

  @override
  String get queuePublicAlreadyIn =>
      'This number is already in the queue today.';

  @override
  String get queuePublicViewStatus => 'View your status';

  @override
  String get queuePublicYourToken => 'Your token';

  @override
  String queuePublicPosition(int position) {
    return 'You are number $position in line';
  }

  @override
  String get queuePublicEtaLabel => 'Estimated wait';

  @override
  String queuePublicEta(int minutes) {
    return 'about $minutes min';
  }

  @override
  String get queuePublicWaitingNote =>
      'We will message you on WhatsApp when your table is ready. This page updates by itself.';

  @override
  String get queuePublicOnHold =>
      'Your spot is on hold. Please check with the host.';

  @override
  String get queuePublicCalledTitle => 'Your table is ready';

  @override
  String get queuePublicCalledBody =>
      'Your table is ready. Please come to the host desk.';

  @override
  String queuePublicGrace(String time) {
    return 'We will hold your table until $time.';
  }

  @override
  String get queuePublicSeatedTitle => 'You are seated';

  @override
  String get queuePublicSeatedBody => 'Enjoy your visit.';

  @override
  String get queuePublicCancelledTitle => 'You left the queue';

  @override
  String get queuePublicCancelledBody =>
      'Your token was cancelled. Ask the host if you would like a new one.';

  @override
  String get queuePublicNoShowTitle => 'Your token has expired';

  @override
  String get queuePublicNoShowBody =>
      'We could not reach you in time. Please ask the host for a new token.';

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

  @override
  String get queue_title => 'Walk-in queue';

  @override
  String get queue_breadcrumb => 'Guests';

  @override
  String get queue_pause_queue => 'Pause queue';

  @override
  String get queue_resume_queue => 'Resume queue';

  @override
  String get queue_settings_button => 'Queue settings';

  @override
  String get queue_open_monitor => 'Open monitor view';

  @override
  String get queue_new_token => 'New token';

  @override
  String get queue_no_access =>
      'You can’t see the walk-in queue on this device.';

  @override
  String get queue_paused_banner =>
      'The queue is paused for guests joining from their phone. You can still add tokens here.';

  @override
  String get queue_paused_toast =>
      'Queue paused. Guests can’t join from their phone.';

  @override
  String get queue_resumed_queue_toast => 'Queue resumed.';

  @override
  String get queue_close => 'Close';

  @override
  String get queue_more_actions => 'More actions';

  @override
  String get queue_search_hint => 'Search token, name or phone';

  @override
  String get queue_stats_label => 'Queue summary';

  @override
  String get queue_stat_waiting => 'Waiting';

  @override
  String get queue_stat_avg_wait => 'Avg wait';

  @override
  String get queue_stat_longest_wait => 'Longest wait';

  @override
  String get queue_stat_seated_today => 'Seated today';

  @override
  String get queue_stat_no_shows => 'No-shows';

  @override
  String queue_minutes_short(int minutes) {
    return '$minutes min';
  }

  @override
  String queue_guests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count guests',
      one: '1 guest',
    );
    return '$_temp0';
  }

  @override
  String queue_match_title(String table, int seats, String area) {
    return 'Table $table ($seats seats, $area) is free';
  }

  @override
  String queue_match_best(String token) {
    return 'Best match: $token';
  }

  @override
  String queue_match_prefers(String area) {
    return 'prefers $area';
  }

  @override
  String get queue_match_any_area => 'any area';

  @override
  String queue_match_waited(int minutes) {
    return 'waited $minutes min';
  }

  @override
  String get queue_pick_another => 'Pick another';

  @override
  String queue_call_token(String token) {
    return 'Call $token';
  }

  @override
  String queue_pick_title(String table) {
    return 'Pick a party for $table';
  }

  @override
  String get queue_pick_none => 'No waiting party fits this table.';

  @override
  String get queue_filter_party => 'Party size';

  @override
  String get queue_filter_all_parties => 'All party sizes';

  @override
  String get queue_filter_group_a => 'A · 1–2';

  @override
  String get queue_filter_group_b => 'B · 3–4';

  @override
  String get queue_filter_group_c => 'C · 5+';

  @override
  String get queue_filter_status => 'Status';

  @override
  String get queue_filter_active => 'Active';

  @override
  String get queue_filter_called => 'Called';

  @override
  String get queue_filter_on_hold => 'On hold';

  @override
  String get queue_filter_seated => 'Seated';

  @override
  String get queue_filter_closed => 'Cancelled / no-show';

  @override
  String get queue_col_token => 'Token';

  @override
  String get queue_col_guest => 'Guest';

  @override
  String get queue_col_party => 'Party';

  @override
  String get queue_col_prefers => 'Prefers';

  @override
  String get queue_col_waited => 'Waited';

  @override
  String get queue_col_whatsapp => 'WhatsApp';

  @override
  String get queue_col_status => 'Status';

  @override
  String get queue_col_actions => 'Actions';

  @override
  String get queue_empty_title => 'No parties in this view';

  @override
  String get queue_empty_message =>
      'New walk-in tokens appear here as soon as they are created.';

  @override
  String queue_card_prefers(String area) {
    return 'Prefers $area';
  }

  @override
  String get queue_area_any => 'Any';

  @override
  String queue_tab_pill(String number) {
    return 'Tab $number';
  }

  @override
  String queue_tab_items(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get queue_status_waiting => 'Waiting';

  @override
  String get queue_status_on_hold => 'On hold';

  @override
  String get queue_status_called => 'Called';

  @override
  String queue_status_called_min(int minutes) {
    return 'Called $minutes min';
  }

  @override
  String get queue_status_grace_over => 'Grace over';

  @override
  String get queue_status_seated => 'Seated';

  @override
  String get queue_status_cancelled => 'Cancelled';

  @override
  String get queue_status_no_show => 'No-show';

  @override
  String queue_wa_replied(String text) {
    return 'Replied “$text”';
  }

  @override
  String queue_wa_called(String status) {
    return 'Called · $status';
  }

  @override
  String get queue_wa_not_sent => 'Not sent yet';

  @override
  String get queue_wa_no_consent => 'No WhatsApp';

  @override
  String get queue_wa_sms_fallback => 'SMS fallback';

  @override
  String get queue_msg_queued => 'Queued';

  @override
  String get queue_msg_sent => 'Sent';

  @override
  String get queue_msg_delivered => 'Delivered';

  @override
  String get queue_msg_read => 'Read';

  @override
  String get queue_msg_failed => 'Failed';

  @override
  String queue_messages_title(String token, String name) {
    return 'Messages · $token $name';
  }

  @override
  String get queue_messages_empty => 'No messages yet.';

  @override
  String get queue_msg_from_guest => 'From guest';

  @override
  String get queue_msg_to_guest => 'To guest';

  @override
  String get queue_msg_channel_sms => 'SMS';

  @override
  String get queue_action_call => 'Call';

  @override
  String get queue_action_recall => 'Re-call';

  @override
  String get queue_action_seat => 'Seat';

  @override
  String get queue_action_hold => 'Hold';

  @override
  String get queue_action_resume => 'Resume';

  @override
  String get queue_action_no_show => 'No-show';

  @override
  String get queue_action_cancel => 'Cancel';

  @override
  String get queue_action_edit => 'Edit';

  @override
  String get queue_action_link_tab => 'Link tab';

  @override
  String get queue_action_print => 'Print';

  @override
  String get queue_action_messages => 'Messages';

  @override
  String queue_called_toast(String token) {
    return '$token called.';
  }

  @override
  String queue_held_toast(String token) {
    return '$token is on hold.';
  }

  @override
  String queue_resumed_toast(String token) {
    return '$token is back in the queue.';
  }

  @override
  String queue_seated_toast(String token, String table) {
    return '$token seated at $table.';
  }

  @override
  String queue_linked_toast(String token, String tab) {
    return '$token linked to tab $tab.';
  }

  @override
  String queue_printed_toast(String token) {
    return 'Paper token $token sent to the printer.';
  }

  @override
  String queue_paper_toast(String token) {
    return 'Paper token $token sent to the printer.';
  }

  @override
  String queue_created_toast(String token, int position, int minutes) {
    return 'Token $token · position $position · about $minutes min';
  }

  @override
  String queue_created_simple(String token) {
    return 'Token $token created.';
  }

  @override
  String queue_saved_toast(String token) {
    return '$token updated.';
  }

  @override
  String queue_cancel_toast(String token) {
    return '$token cancelled.';
  }

  @override
  String queue_no_show_toast(String token) {
    return '$token marked as no-show.';
  }

  @override
  String queue_cancel_title(String token) {
    return 'Cancel $token?';
  }

  @override
  String queue_cancel_message(String name) {
    return '$name will be removed from the queue.';
  }

  @override
  String queue_no_show_title(String token) {
    return 'Mark $token as no-show?';
  }

  @override
  String queue_no_show_message(String name) {
    return '$name didn’t come to the desk after being called.';
  }

  @override
  String queue_seat_title(String token, String name) {
    return 'Seat $token · $name';
  }

  @override
  String queue_seat_hint(int count) {
    return 'Free tables with at least $count seats.';
  }

  @override
  String queue_seat_none(int count) {
    return 'No free table fits $count guests right now.';
  }

  @override
  String queue_seat_table_line(String table, int seats, String area) {
    return '$table · $seats seats · $area';
  }

  @override
  String get queue_seat_suggested => 'Suggested';

  @override
  String get queue_seat_confirm => 'Seat here';

  @override
  String queue_link_title(String token, String name) {
    return 'Link a bar tab to $token · $name';
  }

  @override
  String get queue_link_none =>
      'No open bar tab to link. Open one from Bar tabs first.';

  @override
  String get queue_replies_title => 'WhatsApp replies';

  @override
  String get queue_replies_empty => 'No replies yet.';

  @override
  String get queue_reply_grace_extended => 'grace extended once';

  @override
  String get queue_reply_token_removed => 'token removed';

  @override
  String queue_reply_status_position(int position) {
    return 'auto-replied position $position';
  }

  @override
  String get queue_form_title_new => 'New walk-in token';

  @override
  String get queue_form_title_new_phone => 'New walk-in token';

  @override
  String queue_form_title_edit(String token) {
    return 'Edit $token';
  }

  @override
  String get queue_form_name_required => 'Guest name *';

  @override
  String get queue_form_name => 'Guest name';

  @override
  String get queue_form_name_hint => 'First name is enough';

  @override
  String get queue_form_name_error =>
      'Enter the guest’s name (first name is enough)';

  @override
  String get queue_form_phone_required => 'WhatsApp number *';

  @override
  String get queue_form_phone => 'WhatsApp number';

  @override
  String queue_form_phone_error(int digits) {
    return 'Enter a 10-digit mobile number ($digits digits entered)';
  }

  @override
  String queue_form_phone_keep(String phone) {
    return 'Leave empty to keep $phone';
  }

  @override
  String get queue_form_party => 'Party size';

  @override
  String get queue_form_party_big => 'Exact party size (6 or more)';

  @override
  String get queue_form_area => 'Seating preference';

  @override
  String get queue_form_notes => 'Notes';

  @override
  String get queue_form_notes_hint => 'High chair, birthday, wheelchair access';

  @override
  String queue_form_notes_count(int count) {
    return '$count / 120';
  }

  @override
  String get queue_form_consent =>
      'Guest agrees to get queue updates on WhatsApp.';

  @override
  String get queue_form_consent_error =>
      'Required to send the token. Without consent, print a paper token instead.';

  @override
  String queue_form_ahead(String group, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parties ahead',
      one: '1 party ahead',
      zero: 'no one ahead',
    );
    return 'Group $group · $_temp0';
  }

  @override
  String queue_form_fix_things(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fix $count things to create the token',
      one: 'Fix 1 thing to create the token',
    );
    return '$_temp0';
  }

  @override
  String get queue_form_clear => 'Clear';

  @override
  String get queue_form_cancel => 'Cancel';

  @override
  String get queue_form_create => 'Create token';

  @override
  String get queue_form_create_send => 'Create & send WhatsApp';

  @override
  String get queue_form_save => 'Save changes';

  @override
  String get queue_form_print_paper => 'Print paper token';

  @override
  String get queue_err_summary_name => 'Guest name is required';

  @override
  String get queue_err_summary_phone => 'Mobile number is not valid';

  @override
  String get queue_err_summary_consent =>
      'WhatsApp consent is needed to send updates';

  @override
  String get queue_err_party_range => 'Enter a party size from 1 to 30';

  @override
  String get queue_err_notes_long => 'Notes can be up to 120 characters';

  @override
  String get queue_err_guest_name_required => 'Enter the guest’s name.';

  @override
  String get queue_err_phone_invalid => 'That mobile number isn’t valid.';

  @override
  String get queue_err_consent_required =>
      'WhatsApp consent is needed to send updates. Untick it and print a paper token instead.';

  @override
  String get queue_err_area_not_found =>
      'That seating area no longer exists. Pick another.';

  @override
  String get queue_err_disabled =>
      'The walk-in queue is turned off for this outlet.';

  @override
  String get queue_err_entry_closed => 'This token is already closed.';

  @override
  String get queue_err_bad_status =>
      'That can’t be done in the token’s current state. Refresh and try again.';

  @override
  String get queue_err_table_occupied =>
      'That table was just taken. Pick another table.';

  @override
  String get queue_err_table_not_found => 'That table wasn’t found.';

  @override
  String get queue_err_tab_not_linkable =>
      'That tab can’t be linked. It must be open and not on a table.';

  @override
  String get queue_err_token_conflict =>
      'Another host created a token at the same moment. Try again.';

  @override
  String get queue_err_generic => 'Something went wrong. Try again.';

  @override
  String get queue_err_network =>
      'Couldn’t reach the server. Check your connection.';

  @override
  String queue_nav_badge_label(int count) {
    return '$count in the walk-in queue';
  }

  @override
  String get queue_settings_title => 'Walk-in queue';

  @override
  String get queue_settings_breadcrumb => 'Settings';

  @override
  String get queue_settings_no_access => 'You can’t see queue settings.';

  @override
  String get queue_settings_save => 'Save changes';

  @override
  String get queue_settings_saved => 'Queue settings saved.';

  @override
  String get queue_set_section_queue => 'Queue';

  @override
  String get queue_set_enabled => 'Walk-in queue';

  @override
  String get queue_set_enabled_hint =>
      'Turn the whole queue on or off for this outlet.';

  @override
  String get queue_set_paused => 'Pause queue';

  @override
  String get queue_set_paused_hint =>
      'Stops guests joining from their phone. Hosts can still add tokens.';

  @override
  String get queue_set_self_join => 'Let guests join from their phone';

  @override
  String get queue_set_self_join_hint =>
      'Guests scan the QR code on the waiting-area monitor.';

  @override
  String get queue_set_section_timing => 'Timing';

  @override
  String get queue_set_section_timing_hint =>
      'Applies to new calls as soon as you save.';

  @override
  String get queue_set_grace => 'Grace period (minutes)';

  @override
  String get queue_set_grace_hint =>
      'How long a called party has to reach the desk. 1 to 60.';

  @override
  String get queue_set_auto => 'Auto no-show after (minutes)';

  @override
  String get queue_set_auto_hint =>
      'Counted from the call. 0 turns it off, otherwise at least the grace period.';

  @override
  String get queue_set_per_party => 'Minutes per party';

  @override
  String get queue_set_per_party_hint =>
      'Used for the wait estimate until there are enough seatings today. 1 to 60.';

  @override
  String get queue_set_fill => 'Minimum table fill';

  @override
  String get queue_set_fill_hint =>
      'A party must fill at least this share of a table’s seats to be suggested. 0.1 to 1.';

  @override
  String queue_set_err_range(int min, int max) {
    return 'Enter a number from $min to $max';
  }

  @override
  String get queue_set_err_auto =>
      'Enter 0 to turn it off, or at least the grace period';

  @override
  String get queue_set_err_fill => 'Enter a number from 0.1 to 1';

  @override
  String get queue_set_err_languages => 'Pick at least one language';

  @override
  String get queue_set_section_messages => 'Messages';

  @override
  String get queue_set_whatsapp => 'WhatsApp updates';

  @override
  String get queue_set_whatsapp_hint =>
      'Send token, call and no-show messages on WhatsApp.';

  @override
  String get queue_set_sms => 'SMS fallback';

  @override
  String get queue_set_sms_hint => 'Send an SMS when WhatsApp fails.';

  @override
  String get queue_set_locale => 'Message language';

  @override
  String get queue_set_section_monitor => 'Waiting-area monitor';

  @override
  String get queue_set_section_monitor_hint =>
      'Languages rotate every 15 seconds.';

  @override
  String get queue_set_languages => 'Monitor languages';

  @override
  String get queue_set_promo_1 => 'Promo line 1';

  @override
  String get queue_set_promo_2 => 'Promo line 2';

  @override
  String get queue_lang_en => 'English';

  @override
  String get queue_lang_ta => 'Tamil';

  @override
  String get queue_lang_hi => 'Hindi';

  @override
  String get crm_title => 'Customers & bookings';

  @override
  String get crm_breadcrumb => 'Guests';

  @override
  String get crm_tab_customers => 'Customers';

  @override
  String get crm_tab_reservations => 'Reservations';

  @override
  String get crm_tab_tiers => 'Loyalty tiers';

  @override
  String get crm_no_access => 'You can’t see customers on this device.';

  @override
  String get crm_reservations_placeholder_title => 'Reservations';

  @override
  String get crm_reservations_placeholder_message =>
      'The reservations list appears here.';

  @override
  String crm_nav_badge_label(int count) {
    return '$count unconfirmed bookings today';
  }

  @override
  String get crm_close => 'Close';

  @override
  String get crm_cancel => 'Cancel';

  @override
  String get crm_save => 'Save';

  @override
  String get crm_create => 'Create customer';

  @override
  String get crm_edit => 'Edit';

  @override
  String get crm_view => 'View';

  @override
  String get crm_details => 'Details';

  @override
  String get crm_back => 'Back';

  @override
  String get crm_erased_badge => 'Erased';

  @override
  String get crm_no_phone => 'No phone';

  @override
  String get crm_last_visit_today => 'Today';

  @override
  String get crm_last_visit_never => 'Never';

  @override
  String get crm_search_label => 'Search customers';

  @override
  String get crm_search_hint => 'Search name or phone';

  @override
  String get crm_filter_tier => 'Tier';

  @override
  String get crm_filter_segment => 'Segment';

  @override
  String get crm_tier_all => 'All tiers';

  @override
  String get crm_segment_all => 'All segments';

  @override
  String get crm_segment_birthday => 'Birthday this week';

  @override
  String crm_segment_lapsed(int days) {
    return 'Not visited $days days';
  }

  @override
  String get crm_import_button => 'Import';

  @override
  String get crm_new_customer => 'New customer';

  @override
  String get crm_col_customer => 'Customer';

  @override
  String get crm_col_tier => 'Tier';

  @override
  String get crm_col_points => 'Points';

  @override
  String get crm_col_visits => 'Visits';

  @override
  String get crm_col_spend => 'Lifetime spend';

  @override
  String get crm_col_last_visit => 'Last visit';

  @override
  String get crm_col_actions => 'Actions';

  @override
  String get crm_empty_title => 'No customers yet';

  @override
  String get crm_empty_message =>
      'Customers appear here when they book, join the queue or are added at the till.';

  @override
  String get crm_empty_filtered_title => 'No customers found';

  @override
  String get crm_empty_filtered_message => 'Try a different search or filter.';

  @override
  String crm_pager_range(int first, int last, int total) {
    return '$first–$last of $total';
  }

  @override
  String get crm_pager_prev => 'Previous';

  @override
  String get crm_pager_next => 'Next';

  @override
  String get crm_form_new_title => 'New customer';

  @override
  String get crm_form_edit_title => 'Edit customer';

  @override
  String get crm_form_erased_notice =>
      'This customer was erased. The profile can’t be edited.';

  @override
  String get crm_form_name => 'Name';

  @override
  String get crm_form_phone => 'Mobile';

  @override
  String get crm_form_phone_hint => 'Mobile number';

  @override
  String crm_form_phone_keep(String masked) {
    return 'Leave empty to keep $masked';
  }

  @override
  String get crm_form_email => 'Email';

  @override
  String get crm_form_birthday => 'Birthday';

  @override
  String get crm_form_birthday_hint => 'DD-MM, for example 22-11';

  @override
  String get crm_form_tier => 'Tier';

  @override
  String get crm_form_points => 'Points balance';

  @override
  String get crm_form_notes => 'Preferences';

  @override
  String get crm_form_consent => 'Consent';

  @override
  String get crm_consent_whatsapp => 'WhatsApp offers';

  @override
  String get crm_consent_sms => 'SMS';

  @override
  String get crm_consent_email => 'Email';

  @override
  String get crm_consent_none => 'None';

  @override
  String get crm_visit_history => 'Visit history';

  @override
  String get crm_adjust_points => 'Adjust points';

  @override
  String get crm_erase_button => 'Erase data';

  @override
  String crm_saved_toast(String name) {
    return 'Saved $name.';
  }

  @override
  String crm_created_toast(String name) {
    return 'Added $name.';
  }

  @override
  String get crm_err_field_required => 'This field is required';

  @override
  String get crm_err_field_invalid => 'Check this value';

  @override
  String get crm_err_field_too_long => 'This is too long';

  @override
  String get crm_adjust_title => 'Adjust points';

  @override
  String crm_adjust_subtitle(String name, String balance) {
    return '$name has $balance points.';
  }

  @override
  String get crm_adjust_points_label => 'Points (use − to take away)';

  @override
  String get crm_adjust_points_hint => 'For example 100 or -50';

  @override
  String get crm_adjust_reason_label => 'Reason';

  @override
  String get crm_adjust_reason_hint => 'For example Complaint goodwill';

  @override
  String get crm_adjust_save => 'Adjust points';

  @override
  String crm_adjust_toast(String name, String balance) {
    return '$name now has $balance points.';
  }

  @override
  String get crm_adjust_err_zero => 'Enter a number of points that isn’t 0';

  @override
  String get crm_adjust_err_number => 'Enter a whole number';

  @override
  String get crm_adjust_err_large => 'Use 100,000 points or fewer';

  @override
  String get crm_adjust_err_reason_short =>
      'Give a reason of at least 3 characters';

  @override
  String get crm_adjust_err_reason_long => 'Keep the reason to 120 characters';

  @override
  String get crm_adjust_err_negative =>
      'That would take the balance below zero';

  @override
  String crm_erase_title(String name) {
    return 'Erase $name?';
  }

  @override
  String get crm_erase_message =>
      'This removes the phone number, email, birthday and notes. Visits and spend stay in the reports. This can’t be undone.';

  @override
  String crm_erase_type_label(String word) {
    return 'Type $word to confirm';
  }

  @override
  String get crm_erase_confirm => 'Erase';

  @override
  String get crm_erase_toast => 'Customer data erased.';

  @override
  String get crm_import_title => 'Import customers';

  @override
  String get crm_import_hint =>
      'CSV columns: name, mobile, email, birthday, whatsapp_consent, sms_consent, email_consent. Existing numbers only fill empty fields.';

  @override
  String get crm_import_choose => 'Choose CSV file';

  @override
  String get crm_import_paste_hint => 'Or paste the CSV here';

  @override
  String get crm_import_upload => 'Import';

  @override
  String get crm_import_done_title => 'Import finished';

  @override
  String crm_import_summary(int created, int updated) {
    return '$created created, $updated updated.';
  }

  @override
  String crm_import_errors_title(int count) {
    return '$count rows skipped';
  }

  @override
  String crm_import_error_row(int row, String message) {
    return 'Row $row: $message';
  }

  @override
  String get crm_contact_title => 'Contact';

  @override
  String get crm_visits_title => 'Recent visits';

  @override
  String get crm_visits_empty => 'No visits yet.';

  @override
  String get crm_visit_no_invoice => 'Bill';

  @override
  String crm_visit_points(int earned, int redeemed) {
    return '+$earned / -$redeemed pts';
  }

  @override
  String get crm_upcoming_title => 'Upcoming bookings';

  @override
  String get crm_upcoming_empty => 'No upcoming bookings.';

  @override
  String crm_party_of(int count) {
    return '$count guests';
  }

  @override
  String get crm_ledger_title => 'Points ledger';

  @override
  String get crm_ledger_empty => 'No points activity yet.';

  @override
  String get crm_ledger_earn => 'Earned';

  @override
  String get crm_ledger_redeem => 'Redeemed';

  @override
  String get crm_ledger_adjust => 'Adjusted';

  @override
  String get crm_ledger_reverse => 'Reversed';

  @override
  String get crm_tiers_view_only =>
      'You can see the loyalty rules but not change them.';

  @override
  String get crm_rules_title => 'Earn and redeem rules';

  @override
  String get crm_rule_enabled => 'Loyalty is on';

  @override
  String get crm_rule_earn => 'Points per ₹100';

  @override
  String get crm_rule_earn_hint => 'Before the tier multiplier. 0 to 100.';

  @override
  String get crm_rule_point_value => 'Value of 1 point (₹)';

  @override
  String get crm_rule_point_value_hint => '0.01 to 10.';

  @override
  String get crm_rule_min_redeem => 'Minimum points to redeem';

  @override
  String get crm_rule_max_percent => 'Most of a bill paid by points (%)';

  @override
  String get crm_rule_max_percent_hint => '1 to 100.';

  @override
  String get crm_rule_lapsed_days => 'Lapsed after (days)';

  @override
  String get crm_rule_lapsed_hint => 'Used by the “Not visited” filter.';

  @override
  String get crm_rule_liquor => 'Earn points on liquor';

  @override
  String get crm_rule_liquor_hint =>
      'Off by default. Check the excise rules for liquor promotions first.';

  @override
  String get crm_tiers_title => 'Tiers';

  @override
  String get crm_tiers_hint =>
      'Tiers follow lifetime spend. The first tier starts at ₹0.';

  @override
  String get crm_tier_name => 'Name';

  @override
  String get crm_tier_from_spend => 'From lifetime spend (₹)';

  @override
  String get crm_tier_multiplier => 'Points multiplier (×)';

  @override
  String get crm_tier_add => 'Add tier';

  @override
  String get crm_tier_remove => 'Remove tier';

  @override
  String get crm_tier_new_name => 'New tier';

  @override
  String get crm_tiers_err_empty => 'Add at least one tier.';

  @override
  String get crm_tiers_err_name => 'Every tier needs a name.';

  @override
  String get crm_tiers_err_first => 'The first tier must start at ₹0.';

  @override
  String get crm_tiers_err_ascending =>
      'Each tier must start above the one before it.';

  @override
  String get crm_tiers_err_duplicate => 'Two tiers share the same key.';

  @override
  String get crm_tiers_err_multiplier =>
      'The multiplier must be between 1 and 10.';

  @override
  String get crm_tiers_saved_toast => 'Loyalty rules saved.';

  @override
  String get crm_pos_add_customer => 'Customer';

  @override
  String get crm_pos_remove_customer => 'Remove customer';

  @override
  String crm_pos_points(String points) {
    return '$points pts';
  }

  @override
  String get crm_pick_title => 'Add a customer';

  @override
  String get crm_pick_subtitle =>
      'Find a guest by mobile number or name, or add a new one.';

  @override
  String get crm_pick_search_label => 'Mobile or name';

  @override
  String get crm_pick_search_hint => '98765 43210 or a name';

  @override
  String get crm_pick_no_match =>
      'No customer matches. Type the full mobile number to add a new one.';

  @override
  String get crm_pick_no_permission =>
      'No customer has this number, and you can’t add customers.';

  @override
  String get crm_pick_not_found =>
      'No customer has this number yet. Add them now.';

  @override
  String get crm_pick_create => 'Add and attach';

  @override
  String get crm_pay_title => 'Loyalty and deposits';

  @override
  String crm_pay_redeem_chip(String points, String amount) {
    return 'Redeem points · up to $points pts ($amount)';
  }

  @override
  String crm_pay_deposit_chip(String amount) {
    return 'Reservation deposit $amount available';
  }

  @override
  String crm_pay_points_label(String max) {
    return 'Points to redeem (up to $max)';
  }

  @override
  String crm_pay_points_hint(String balance, String value) {
    return 'Balance $balance pts. Redeeming $value.';
  }

  @override
  String crm_pay_applied_points(String points, String amount) {
    return '$points points redeemed: $amount';
  }

  @override
  String crm_pay_applied_deposit(String amount) {
    return 'Reservation deposit applied: $amount';
  }

  @override
  String get crm_pay_deposit_note =>
      'The deposit was taken at booking, so the cash drawer doesn’t open for it.';

  @override
  String get crm_err_generic => 'Something went wrong. Try again.';

  @override
  String get crm_err_network => 'Can’t reach the server. Check the connection.';

  @override
  String get crm_err_customer_exists =>
      'A customer with this mobile number already exists.';

  @override
  String get crm_err_phone_invalid => 'Enter a valid mobile number.';

  @override
  String get crm_err_name_required => 'Enter a name.';

  @override
  String get crm_err_customer_erased =>
      'This customer was erased and can’t be changed.';

  @override
  String get crm_err_customer_not_found => 'Customer not found.';

  @override
  String get crm_err_negative_balance =>
      'That would take the points balance below zero.';

  @override
  String get crm_err_confirm_required => 'Type ERASE to confirm.';

  @override
  String get crm_err_csv_invalid =>
      'The CSV file couldn’t be read. Check the header row.';

  @override
  String get crm_err_order_closed =>
      'This order is closed, so its customer can’t change.';

  @override
  String get crm_err_loyalty_no_customer =>
      'Add a customer to the order before redeeming points.';

  @override
  String get crm_err_loyalty_insufficient =>
      'The customer doesn’t have enough points.';

  @override
  String get crm_err_loyalty_over_limit =>
      'That is more than can be redeemed on this bill.';

  @override
  String get crm_err_config_invalid =>
      'The loyalty rules aren’t valid. Check the tiers and numbers.';

  @override
  String get res_no_access => 'You can’t see reservations.';

  @override
  String get res_page_title => 'Reservations';

  @override
  String get res_page_breadcrumb => 'Guests & displays';

  @override
  String get res_title_today => 'Today’s reservations';

  @override
  String res_title_day(String date) {
    return 'Reservations · $date';
  }

  @override
  String res_summary_bookings(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bookings',
      one: '1 booking',
    );
    return '$_temp0';
  }

  @override
  String res_summary_guests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count guests',
      one: '1 guest',
    );
    return '$_temp0';
  }

  @override
  String get res_empty_title => 'No reservations this day';

  @override
  String get res_empty_message =>
      'Bookings from the host desk and the online page show here.';

  @override
  String get res_new => 'New reservation';

  @override
  String get res_today => 'Today';

  @override
  String get res_refresh => 'Refresh';

  @override
  String get res_day_prev => 'Previous day';

  @override
  String get res_day_next => 'Next day';

  @override
  String get res_close => 'Close';

  @override
  String get res_retry => 'Try again';

  @override
  String get res_col_time => 'Time';

  @override
  String get res_col_guest => 'Guest';

  @override
  String get res_col_party => 'Party';

  @override
  String get res_col_table => 'Table';

  @override
  String get res_col_deposit => 'Deposit';

  @override
  String get res_col_status => 'Status';

  @override
  String get res_col_actions => 'Actions';

  @override
  String res_party_short(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count guests',
      one: '1 guest',
    );
    return '$_temp0';
  }

  @override
  String get res_needs_tables => 'Needs tables';

  @override
  String get res_hold_over => 'Hold over';

  @override
  String get res_area_any => 'Any area';

  @override
  String get res_status_unconfirmed => 'Unconfirmed';

  @override
  String get res_status_confirmed => 'Confirmed';

  @override
  String get res_status_seated => 'Seated';

  @override
  String get res_status_completed => 'Completed';

  @override
  String get res_status_cancelled => 'Cancelled';

  @override
  String get res_status_no_show => 'No-show';

  @override
  String get res_action_confirm => 'Confirm';

  @override
  String get res_action_seat => 'Seat';

  @override
  String get res_action_complete => 'Complete';

  @override
  String get res_action_remind => 'Send reminder';

  @override
  String get res_action_edit => 'Edit';

  @override
  String get res_action_cancel => 'Cancel booking';

  @override
  String get res_action_no_show => 'No-show';

  @override
  String get res_deposit_none => 'None';

  @override
  String res_deposit_paid(String amount) {
    return '$amount paid';
  }

  @override
  String res_deposit_applied(String amount) {
    return '$amount applied';
  }

  @override
  String res_deposit_refunded(String amount) {
    return '$amount refunded';
  }

  @override
  String res_deposit_forfeited(String amount) {
    return '$amount kept';
  }

  @override
  String res_deposit_due(String amount) {
    return '$amount due';
  }

  @override
  String get res_method_cash => 'Cash';

  @override
  String get res_method_upi => 'UPI';

  @override
  String get res_method_card => 'Card';

  @override
  String res_wa_replied(String text) {
    return 'Replied “$text”';
  }

  @override
  String res_wa_message(String kind, String status) {
    return '$kind · $status';
  }

  @override
  String get res_wa_not_sent => 'Not sent';

  @override
  String get res_wa_no_consent => 'No WhatsApp consent';

  @override
  String get res_msg_confirmation => 'Confirmation';

  @override
  String get res_msg_reminder => 'Reminder';

  @override
  String get res_msg_cancellation => 'Cancellation';

  @override
  String get res_msg_no_show => 'No-show notice';

  @override
  String get res_msg_ack => 'Reply acknowledged';

  @override
  String get res_msg_queued => 'Queued';

  @override
  String get res_msg_sent => 'Sent';

  @override
  String get res_msg_delivered => 'Delivered';

  @override
  String get res_msg_read => 'Read';

  @override
  String get res_msg_failed => 'Failed';

  @override
  String res_confirmed_toast(String name) {
    return '$name confirmed.';
  }

  @override
  String res_seated_toast(String name, String tables) {
    return '$name seated at $tables.';
  }

  @override
  String res_completed_toast(String name) {
    return '$name marked complete.';
  }

  @override
  String res_reminded_toast(String name) {
    return 'Reminder sent to $name.';
  }

  @override
  String res_cancelled_toast(String name) {
    return 'Booking for $name cancelled.';
  }

  @override
  String res_no_show_toast(String name) {
    return '$name marked as no-show.';
  }

  @override
  String res_saved_toast(String name) {
    return 'Booking for $name saved.';
  }

  @override
  String res_cancel_title(String name) {
    return 'Cancel booking for $name?';
  }

  @override
  String get res_cancel_message =>
      'The table is released and the guest is told on WhatsApp.';

  @override
  String res_no_show_title(String name) {
    return 'Mark $name as no-show?';
  }

  @override
  String get res_no_show_message =>
      'The table is released and the booking is closed.';

  @override
  String res_close_deposit_label(String amount) {
    return 'Deposit ($amount)';
  }

  @override
  String get res_close_deposit_refund => 'Refund the deposit';

  @override
  String get res_close_deposit_keep => 'Keep the deposit';

  @override
  String get res_close_reason => 'Reason (optional)';

  @override
  String get res_close_back => 'Keep booking';

  @override
  String get res_form_title_new => 'New reservation';

  @override
  String get res_form_title_edit => 'Edit reservation';

  @override
  String get res_form_name => 'Guest name';

  @override
  String get res_form_phone => 'Mobile';

  @override
  String res_form_phone_keep(String masked) {
    return 'Leave empty to keep $masked';
  }

  @override
  String get res_form_party => 'Guests';

  @override
  String get res_form_area => 'Area';

  @override
  String get res_form_time => 'Time';

  @override
  String get res_form_tables => 'Tables';

  @override
  String get res_form_tables_hint => 'Pick more than one to join tables.';

  @override
  String get res_form_tables_none =>
      'No table fits this time. Pick tables yourself, or save and assign later.';

  @override
  String get res_form_slots_hint => 'Struck-out times are full.';

  @override
  String get res_form_slots_need_party =>
      'Enter the number of guests to see times.';

  @override
  String get res_form_slots_none => 'No times on this day.';

  @override
  String get res_form_occasion => 'Occasion (optional)';

  @override
  String get res_form_notes => 'Notes (optional)';

  @override
  String get res_form_consent =>
      'Guest agrees to WhatsApp confirmation and reminders';

  @override
  String get res_form_status => 'Status';

  @override
  String get res_form_create => 'Create booking';

  @override
  String get res_form_save => 'Save changes';

  @override
  String get res_form_cancel => 'Cancel';

  @override
  String get res_form_err_name => 'Enter the guest’s name';

  @override
  String get res_form_err_phone => 'Enter a 10-digit mobile number';

  @override
  String get res_form_err_consent_phone => 'WhatsApp needs a mobile number';

  @override
  String get res_form_err_party => 'Enter 1 to 50 guests';

  @override
  String get res_form_err_deposit => 'Enter the deposit amount';

  @override
  String res_table_chip(String name, int seats) {
    return '$name · $seats';
  }

  @override
  String res_table_chip_busy(String name, int seats) {
    return '$name · $seats (booked)';
  }

  @override
  String get res_deposit_title => 'Deposit';

  @override
  String res_deposit_required(String amount) {
    return 'This party size asks for $amount.';
  }

  @override
  String get res_deposit_received => 'Deposit received now';

  @override
  String get res_deposit_amount => 'Amount (₹)';

  @override
  String get res_deposit_reference => 'Reference (optional)';

  @override
  String get res_err_generic => 'Something went wrong. Try again.';

  @override
  String get res_err_network => 'Can’t reach the server. Check the connection.';

  @override
  String get res_err_slot_closed => 'The venue is closed at that time.';

  @override
  String res_err_table_conflict(String tables) {
    return '$tables is already booked at that time.';
  }

  @override
  String get res_err_table_conflict_generic =>
      'A chosen table is already booked at that time.';

  @override
  String res_err_table_occupied(String tables) {
    return '$tables is occupied right now.';
  }

  @override
  String get res_err_table_occupied_generic =>
      'A table of this booking is occupied right now.';

  @override
  String get res_err_phone_invalid => 'Enter a valid 10-digit mobile number.';

  @override
  String get res_err_consent_required =>
      'WhatsApp needs a mobile number and the guest’s consent.';

  @override
  String get res_err_party_invalid => 'The number of guests is not allowed.';

  @override
  String get res_err_closed => 'This booking is already closed.';

  @override
  String get res_err_not_found => 'We couldn’t find that booking.';

  @override
  String get res_err_deposit_paid => 'The deposit is already recorded.';

  @override
  String get res_err_online_off => 'Online booking is switched off.';

  @override
  String get res_err_slot_unavailable =>
      'That time was just taken. Please pick another time.';

  @override
  String get res_err_party_too_large =>
      'That is too many guests to book online. Please call us.';

  @override
  String get res_err_too_far_ahead =>
      'That date is too far ahead to book online.';

  @override
  String get res_err_booking_limit =>
      'You already have the most bookings we allow online.';

  @override
  String get res_floor_seat_reservation => 'Seat reservation';

  @override
  String get res_settings_title => 'Reservations';

  @override
  String get res_settings_breadcrumb => 'Settings';

  @override
  String get res_settings_no_access => 'You can’t see reservation settings.';

  @override
  String get res_settings_save => 'Save changes';

  @override
  String get res_settings_saved => 'Reservation settings saved.';

  @override
  String get res_set_section_booking => 'Booking';

  @override
  String get res_set_enabled => 'Reservations';

  @override
  String get res_set_enabled_hint => 'Turn bookings on or off for this outlet.';

  @override
  String get res_set_online => 'Online booking';

  @override
  String get res_set_online_hint =>
      'Guests can request a table on the public booking page.';

  @override
  String get res_set_section_slots => 'Times and tables';

  @override
  String get res_set_section_slots_hint =>
      'Applies to new bookings as soon as you save.';

  @override
  String get res_set_slot => 'Time slot every';

  @override
  String res_set_minutes(int minutes) {
    return '$minutes minutes';
  }

  @override
  String get res_set_duration => 'Booking length (minutes)';

  @override
  String get res_set_duration_hint =>
      'How long a table is held for one booking. 30 to 360.';

  @override
  String get res_set_hold => 'Hold time (minutes)';

  @override
  String get res_set_hold_hint =>
      'After this long past the booking time the host is alerted.';

  @override
  String get res_set_auto => 'Auto no-show after (minutes)';

  @override
  String get res_set_auto_hint =>
      'Counted from the booking time. 0 turns it off, otherwise at least the hold time.';

  @override
  String get res_set_reserve_before => 'Show Reserved before (minutes)';

  @override
  String get res_set_reserve_before_hint =>
      'A free table turns Reserved this long before the booking.';

  @override
  String get res_set_protect => 'Protect from walk-ins (minutes)';

  @override
  String get res_set_protect_hint =>
      'The walk-in queue does not offer a table booked within this time.';

  @override
  String get res_set_section_hours => 'Opening hours';

  @override
  String get res_set_section_hours_hint =>
      'A closing time before the opening time means after midnight.';

  @override
  String get res_set_hours_closed => 'Closed';

  @override
  String res_set_hours_open(String time) {
    return 'Opens $time';
  }

  @override
  String res_set_hours_close(String time) {
    return 'Closes $time';
  }

  @override
  String get res_set_hours_next_day => 'next day';

  @override
  String get res_day_mon => 'Mon';

  @override
  String get res_day_tue => 'Tue';

  @override
  String get res_day_wed => 'Wed';

  @override
  String get res_day_thu => 'Thu';

  @override
  String get res_day_fri => 'Fri';

  @override
  String get res_day_sat => 'Sat';

  @override
  String get res_day_sun => 'Sun';

  @override
  String get res_set_section_online => 'Online booking limits';

  @override
  String get res_set_last_booking => 'Last booking before closing (minutes)';

  @override
  String get res_set_last_booking_hint =>
      'The last time offered is this long before closing.';

  @override
  String get res_set_max_party => 'Largest online party';

  @override
  String get res_set_max_party_hint =>
      'Bigger groups are asked to call. 1 to 50.';

  @override
  String get res_set_max_days => 'Book up to (days ahead)';

  @override
  String get res_set_max_days_hint =>
      'How far ahead guests can book online. 1 to 365.';

  @override
  String get res_set_free_cancel => 'Free cancellation (hours before)';

  @override
  String get res_set_free_cancel_hint =>
      'Shown to guests. For information only.';

  @override
  String get res_set_section_deposit => 'Deposits and reminders';

  @override
  String get res_set_deposit_from => 'Deposit from party of';

  @override
  String get res_set_deposit_from_hint => '0 means never ask for a deposit.';

  @override
  String get res_set_deposit_per => 'Deposit per person (₹)';

  @override
  String get res_set_deposit_per_hint => 'Multiplied by the party size.';

  @override
  String get res_set_reminder => 'Reminder (hours before)';

  @override
  String get res_set_reminder_hint =>
      'WhatsApp reminder to guests who agreed. 0 turns it off.';

  @override
  String res_set_err_range(int min, int max) {
    return 'Enter a number from $min to $max';
  }

  @override
  String get res_set_err_auto =>
      'Enter 0 to turn it off, or at least the hold time';

  @override
  String get res_set_err_hours => 'Opening and closing time can’t be the same';

  @override
  String get res_pub_title => 'Book a table';

  @override
  String get res_pub_off_title => 'Online booking is not available';

  @override
  String get res_pub_off_body =>
      'Please call us to book a table. Walk-ins are welcome too.';

  @override
  String get res_pub_date => 'Date';

  @override
  String get res_pub_guests => 'Guests';

  @override
  String res_pub_party_option(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '1 person',
    );
    return '$_temp0';
  }

  @override
  String get res_pub_no_slots =>
      'No times are available on this day. Try another date.';

  @override
  String get res_pub_slots_hint =>
      'Struck-out times are full. We keep your table for a short while after your time.';

  @override
  String get res_pub_name => 'Name';

  @override
  String get res_pub_phone => 'Mobile (WhatsApp)';

  @override
  String get res_pub_occasion => 'Occasion (optional)';

  @override
  String get res_pub_occ_none => 'None';

  @override
  String get res_pub_occ_birthday => 'Birthday';

  @override
  String get res_pub_occ_anniversary => 'Anniversary';

  @override
  String get res_pub_occ_celebration => 'Celebration';

  @override
  String get res_pub_consent => 'Send my booking and reminders on WhatsApp';

  @override
  String get res_pub_book => 'Request booking';

  @override
  String res_pub_deposit_note(String amount) {
    return 'A deposit of $amount is payable at the venue. It is taken off your bill.';
  }

  @override
  String res_pub_free_cancel(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'Free cancellation up to $_temp0 before.';
  }

  @override
  String get res_pub_good_to_know => 'Good to know';

  @override
  String res_pub_group_note(int max) {
    return 'Groups of more than $max: please call us for packages.';
  }

  @override
  String res_pub_fix_things(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fix $count things to request your booking',
      one: 'Fix 1 thing to request your booking',
    );
    return '$_temp0';
  }

  @override
  String get res_pub_err_name => 'Enter your name (first name is enough)';

  @override
  String get res_pub_err_phone => 'Enter a 10-digit mobile number';

  @override
  String get res_pub_err_slot => 'Pick a time';

  @override
  String get res_pub_err_consent =>
      'Please agree to get your booking on WhatsApp';

  @override
  String get res_pub_not_found_title => 'We can’t find this booking';

  @override
  String get res_pub_not_found_body =>
      'Check the link in your WhatsApp message.';

  @override
  String get res_pub_cancel_button => 'Cancel booking';

  @override
  String get res_pub_cancel_title => 'Cancel this booking?';

  @override
  String get res_pub_cancel_body => 'Your table will be released.';

  @override
  String get res_pub_cancel_keep => 'Keep booking';

  @override
  String get res_pub_cancel_confirm => 'Cancel booking';

  @override
  String get res_pub_status_unconfirmed_title => 'Request received';

  @override
  String get res_pub_status_unconfirmed_body =>
      'The venue will confirm your table. You can also reply CONFIRM on WhatsApp.';

  @override
  String get res_pub_status_confirmed_title => 'Your table is confirmed';

  @override
  String get res_pub_status_confirmed_body => 'We look forward to seeing you.';

  @override
  String get res_pub_status_seated_title => 'Enjoy your visit';

  @override
  String get res_pub_status_seated_body => 'You are seated.';

  @override
  String get res_pub_status_completed_title => 'Thank you for visiting';

  @override
  String get res_pub_status_completed_body => 'We hope to see you again.';

  @override
  String get res_pub_status_cancelled_title => 'Booking cancelled';

  @override
  String get res_pub_status_cancelled_body =>
      'Your table has been released. You can book again any time.';

  @override
  String get res_pub_status_no_show_title => 'Marked as no-show';

  @override
  String get res_pub_status_no_show_body =>
      'The table was released because we did not see you. Please call us if this is a mistake.';

  @override
  String get acc_title => 'Accounting & day close';

  @override
  String get acc_breadcrumb => 'People & money';

  @override
  String get acc_no_access => 'You can’t see accounting on this device.';

  @override
  String get acc_tab_day_close => 'Day close';

  @override
  String get acc_tab_expenses => 'Expenses';

  @override
  String get acc_tab_ledger => 'Ledger';

  @override
  String get acc_tab_payables => 'Payables';

  @override
  String get acc_tab_receivables => 'Receivables & house accounts';

  @override
  String get acc_tab_bank => 'Bank reconciliation';

  @override
  String get acc_tab_chart => 'Chart of accounts';

  @override
  String get acc_tab_pnl => 'P&L';

  @override
  String get acc_export => 'Export to Tally / Xero';

  @override
  String get acc_export_title => 'Export to Tally / Xero';

  @override
  String get acc_export_body =>
      'The export dialog is being finished and will open here.';

  @override
  String get acc_xreport => 'X-report (shift)';

  @override
  String get acc_record_expense => 'Record expense';

  @override
  String get acc_placeholder_title => 'This tab is coming together';

  @override
  String get acc_placeholder_body => 'It will appear here once it is merged.';

  @override
  String get acc_cancel => 'Cancel';

  @override
  String get acc_save => 'Save';

  @override
  String get acc_edit => 'Edit';

  @override
  String get acc_close => 'Close';

  @override
  String get acc_refresh => 'Refresh';

  @override
  String get acc_err_generic => 'Something went wrong. Please try again.';

  @override
  String get acc_err_network =>
      'Can’t reach the server. Check the connection and try again.';

  @override
  String get acc_err_forbidden => 'You don’t have permission to do that.';

  @override
  String get acc_err_day_locked =>
      'This day is locked, so it can’t be changed.';

  @override
  String get acc_err_reason_required =>
      'Give a reason for the cash difference.';

  @override
  String get acc_err_pin_invalid => 'That manager PIN is not valid.';

  @override
  String get acc_err_overpayment => 'That is more than is owed on the bills.';

  @override
  String get acc_err_allocation =>
      'The amounts per bill don’t add up to the payment.';

  @override
  String get acc_err_bill_below_paid =>
      'The bill can’t be less than what is already paid.';

  @override
  String get acc_err_house_limit =>
      'That would take the house account over its credit limit.';

  @override
  String get acc_method_cash => 'Cash';

  @override
  String get acc_method_card => 'Card (EDC batch)';

  @override
  String get acc_method_upi => 'UPI';

  @override
  String get acc_method_house => 'House accounts';

  @override
  String get acc_paid_from_drawer => 'Cash drawer';

  @override
  String get acc_paid_from_petty => 'Petty cash';

  @override
  String get acc_paid_from_bank => 'Bank';

  @override
  String get acc_mode_neft => 'NEFT';

  @override
  String get acc_mode_upi => 'UPI';

  @override
  String get acc_mode_cheque => 'Cheque';

  @override
  String get acc_mode_cash => 'Cash';

  @override
  String get acc_settle_mode_bank => 'Bank transfer';

  @override
  String get acc_settle_mode_card => 'Card';

  @override
  String get acc_bill_open => 'Open';

  @override
  String get acc_bill_partly => 'Partly paid';

  @override
  String get acc_bill_paid => 'Paid';

  @override
  String get acc_bill_cancelled => 'Cancelled';

  @override
  String get acc_entry_charge => 'Charge';

  @override
  String get acc_entry_settlement => 'Settlement';

  @override
  String get acc_entry_adjustment => 'Adjustment';

  @override
  String get acc_reason_change => 'Change given wrongly';

  @override
  String get acc_reason_payout => 'Unrecorded payout';

  @override
  String get acc_reason_other => 'Other';

  @override
  String get acc_age_current => 'Current';

  @override
  String get acc_age_1_30 => '1–30 days';

  @override
  String get acc_age_31_60 => '31–60 days';

  @override
  String get acc_age_61_90 => '61–90 days';

  @override
  String get acc_age_90_plus => '90+ days';

  @override
  String acc_z_title(String date) {
    return 'Z-report · $date';
  }

  @override
  String get acc_z_not_closed => 'Not closed';

  @override
  String get acc_z_locked => 'Locked';

  @override
  String get acc_z_col_method => 'Payment method';

  @override
  String get acc_z_col_expected => 'Expected';

  @override
  String get acc_z_col_counted => 'Counted / settled';

  @override
  String get acc_z_col_difference => 'Difference';

  @override
  String get acc_z_total => 'Total';

  @override
  String get acc_z_on_credit => 'On credit';

  @override
  String acc_z_voids(String amount, int count) {
    return 'Voids $amount ($count)';
  }

  @override
  String acc_z_discounts(String amount, int count) {
    return 'Discounts $amount ($count)';
  }

  @override
  String acc_z_comps(String amount, int count) {
    return 'Comps $amount ($count)';
  }

  @override
  String acc_z_refunds(String amount, int count) {
    return 'Refunds $amount ($count)';
  }

  @override
  String acc_z_paid_ins(String amount) {
    return 'Paid in $amount';
  }

  @override
  String acc_z_paid_outs(String amount) {
    return 'Paid out $amount';
  }

  @override
  String acc_z_drawer_expenses(String amount) {
    return 'Drawer expenses $amount';
  }

  @override
  String get acc_dc_title => 'Close the day';

  @override
  String get acc_dc_intro =>
      'Count the cash drawer, then lock the day. Locked days can’t be edited.';

  @override
  String get acc_dc_change_date => 'Change date';

  @override
  String get acc_dc_col_note => 'Note';

  @override
  String get acc_dc_col_count => 'Count';

  @override
  String get acc_dc_col_amount => 'Amount';

  @override
  String get acc_dc_coins => 'Coins';

  @override
  String acc_dc_notes_semantic(int face) {
    return 'Number of $face notes';
  }

  @override
  String get acc_dc_coins_semantic => 'Coins total in rupees';

  @override
  String get acc_dc_counted => 'Counted';

  @override
  String get acc_dc_difference => 'Difference';

  @override
  String get acc_dc_opening_float => 'Opening float';

  @override
  String acc_dc_carried(String amount) {
    return '$amount carried forward';
  }

  @override
  String acc_dc_reason_label(String amount) {
    return 'Reason for $amount difference';
  }

  @override
  String acc_dc_reason_optional(String amount) {
    return 'A reason is optional within $amount.';
  }

  @override
  String get acc_dc_note_required => 'Note (required for Other)';

  @override
  String get acc_dc_note_optional => 'Note (optional)';

  @override
  String get acc_dc_next_float => 'Opening float for the next day (₹)';

  @override
  String get acc_dc_pin => 'Manager PIN';

  @override
  String get acc_dc_pin_hint => 'Required to lock';

  @override
  String get acc_dc_need_reason =>
      'Choose a reason for the difference to lock the day.';

  @override
  String get acc_dc_need_note => 'Add a note to explain the difference.';

  @override
  String get acc_dc_need_pin => 'Enter the manager PIN to lock the day.';

  @override
  String get acc_dc_view_only =>
      'You can view the Z-report but not lock the day.';

  @override
  String get acc_dc_save_count => 'Save count';

  @override
  String get acc_dc_lock => 'Lock day & print Z';

  @override
  String get acc_dc_count_saved => 'Count saved on this device.';

  @override
  String get acc_dc_locked_title => 'Day locked';

  @override
  String get acc_dc_locked_body =>
      'This day is locked and can’t be edited. An admin can unlock it with a reason.';

  @override
  String acc_lock_confirm_title(String date) {
    return 'Lock $date?';
  }

  @override
  String get acc_lock_confirm_body =>
      'Sales, payments, expenses and cash movements for this day can’t be changed after locking. The Z-report prints.';

  @override
  String get acc_lock_confirm_action => 'Lock day';

  @override
  String get acc_lock_done => 'Day locked. The Z-report is printing.';

  @override
  String get acc_exp_list_title => 'Expenses';

  @override
  String get acc_exp_week_title => 'Expenses this week';

  @override
  String get acc_exp_search => 'Search expenses';

  @override
  String get acc_exp_range => 'Period';

  @override
  String get acc_exp_range_week => 'This week';

  @override
  String get acc_exp_range_last_week => 'Last week';

  @override
  String get acc_exp_range_month => 'This month';

  @override
  String get acc_exp_all_categories => 'All categories';

  @override
  String get acc_exp_col_date => 'Date';

  @override
  String get acc_exp_col_category => 'Category';

  @override
  String get acc_exp_col_paid_to => 'Paid to';

  @override
  String get acc_exp_col_amount => 'Amount';

  @override
  String get acc_exp_col_paid_from => 'Paid from';

  @override
  String get acc_exp_col_receipt => 'Receipt';

  @override
  String get acc_exp_col_actions => 'Actions';

  @override
  String get acc_exp_attached => 'Attached';

  @override
  String get acc_exp_missing => 'Missing';

  @override
  String acc_exp_total(String amount) {
    return 'Total $amount';
  }

  @override
  String get acc_exp_empty_title => 'No expenses in this period';

  @override
  String get acc_exp_empty_body => 'Use Record expense to add one.';

  @override
  String get acc_exp_delete => 'Delete';

  @override
  String get acc_exp_delete_title => 'Delete this expense?';

  @override
  String acc_exp_delete_body(String name, String amount) {
    return '$name for $amount will be removed and its journal reversed.';
  }

  @override
  String get acc_exp_deleted => 'Expense deleted.';

  @override
  String get acc_exp_saved => 'Expense saved.';

  @override
  String get acc_exp_title => 'Record expense';

  @override
  String get acc_exp_edit_title => 'Edit expense';

  @override
  String get acc_exp_subtitle => 'Each expense posts to the ledger.';

  @override
  String get acc_exp_record => 'Record expense';

  @override
  String get acc_exp_date => 'Date';

  @override
  String get acc_exp_category => 'Category';

  @override
  String get acc_exp_paid_to => 'Paid to';

  @override
  String get acc_exp_amount => 'Amount incl. GST (₹)';

  @override
  String get acc_exp_gst => 'GST included (₹, optional)';

  @override
  String acc_exp_net(String amount) {
    return 'Net of GST $amount';
  }

  @override
  String get acc_exp_paid_from => 'Paid from';

  @override
  String get acc_exp_reference => 'Reference (optional)';

  @override
  String get acc_exp_notes => 'Notes (optional)';

  @override
  String get acc_exp_receipt => 'Receipt';

  @override
  String get acc_exp_attach => 'Attach receipt photo or PDF';

  @override
  String get acc_exp_replace => 'Replace receipt';

  @override
  String get acc_exp_remove => 'Remove';

  @override
  String get acc_exp_receipt_none =>
      'No receipt yet. The expense shows as Missing in the list.';

  @override
  String get acc_exp_receipt_attached => 'Receipt attached.';

  @override
  String acc_exp_receipt_named(String name) {
    return 'Attached: $name';
  }

  @override
  String get acc_exp_err_required => 'This is required.';

  @override
  String get acc_exp_err_amount => 'Enter an amount above zero, such as 1800.';

  @override
  String get acc_exp_err_gst => 'GST can’t be more than the amount.';

  @override
  String get acc_ap_ageing_title => 'Payables ageing';

  @override
  String acc_ap_outstanding(String amount) {
    return 'Outstanding $amount';
  }

  @override
  String get acc_ap_bills_title => 'Vendor bills';

  @override
  String get acc_ap_status => 'Status';

  @override
  String get acc_ap_status_all => 'All bills';

  @override
  String get acc_ap_pay_bills => 'Pay bills';

  @override
  String get acc_ap_empty_title => 'No bills yet';

  @override
  String get acc_ap_empty_body => 'A posted goods receipt creates a bill here.';

  @override
  String get acc_bill_col_number => 'Bill';

  @override
  String get acc_bill_col_vendor => 'Vendor';

  @override
  String get acc_bill_col_date => 'Bill date';

  @override
  String get acc_bill_col_due => 'Due';

  @override
  String get acc_bill_col_total => 'Total';

  @override
  String get acc_bill_col_outstanding => 'Outstanding';

  @override
  String get acc_bill_col_status => 'Status';

  @override
  String get acc_bill_col_actions => 'Actions';

  @override
  String get acc_bill_view => 'View';

  @override
  String get acc_bill_due_today => 'Due today';

  @override
  String acc_bill_due_in(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return 'Due in $_temp0';
  }

  @override
  String acc_bill_overdue(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days overdue',
      one: '1 day overdue',
    );
    return '$_temp0';
  }

  @override
  String acc_bill_card_due(String date) {
    return 'Due $date';
  }

  @override
  String get acc_bill_title => 'Vendor bill';

  @override
  String acc_bill_dialog_title(String number) {
    return 'Bill $number';
  }

  @override
  String acc_bill_grn(String grn) {
    return 'From $grn';
  }

  @override
  String get acc_bill_invoice_no => 'Vendor invoice no.';

  @override
  String get acc_bill_date => 'Bill date';

  @override
  String get acc_bill_due_date => 'Due date';

  @override
  String get acc_bill_taxable => 'Taxable value';

  @override
  String get acc_bill_gst => 'GST';

  @override
  String get acc_bill_total => 'Total';

  @override
  String get acc_bill_debit_notes => 'Debit notes';

  @override
  String get acc_bill_outstanding => 'Outstanding';

  @override
  String get acc_bill_debit_notes_title => 'Debit notes';

  @override
  String get acc_bill_payments_title => 'Payments';

  @override
  String get acc_bill_edit => 'Edit amounts';

  @override
  String get acc_bill_edit_hint =>
      'Enter the GST and amounts from the paper invoice. The ledger entry is reversed and posted again.';

  @override
  String get acc_bill_pay => 'Pay this bill';

  @override
  String get acc_bill_saved => 'Bill updated.';

  @override
  String get acc_bill_err_amount => 'Enter a taxable value above zero.';

  @override
  String get acc_bill_err_gst => 'Enter GST as zero or more.';

  @override
  String get acc_bill_err_due => 'The due date can’t be before the bill date.';

  @override
  String get acc_pay_title => 'Pay bills';

  @override
  String get acc_pay_subtitle =>
      'Spread one payment over a vendor’s open bills.';

  @override
  String get acc_pay_vendor => 'Vendor';

  @override
  String get acc_pay_amount => 'Amount to pay (₹)';

  @override
  String get acc_pay_amount_hint =>
      'Fills the oldest due bills first. You can change each bill below.';

  @override
  String get acc_pay_allocations => 'Allocation per bill';

  @override
  String acc_pay_row_due(String date, String amount) {
    return 'Due $date · owes $amount';
  }

  @override
  String acc_pay_row_overdue(String date, String amount) {
    return 'Overdue since $date · owes $amount';
  }

  @override
  String acc_pay_alloc_semantic(String number) {
    return 'Amount to pay against $number';
  }

  @override
  String get acc_pay_from => 'Paid from';

  @override
  String get acc_pay_mode => 'Mode';

  @override
  String get acc_pay_reference => 'Reference (NEFT ref, cheque no.)';

  @override
  String get acc_pay_date => 'Payment date';

  @override
  String acc_pay_submit(String amount) {
    return 'Pay $amount';
  }

  @override
  String get acc_pay_err_amount => 'Enter an amount to pay.';

  @override
  String acc_pay_err_over(String amount) {
    return 'That is more than the $amount owed to this vendor.';
  }

  @override
  String get acc_pay_none_title => 'Nothing to pay';

  @override
  String get acc_pay_none_body => 'There are no open bills.';

  @override
  String get acc_pay_done => 'Payment recorded.';

  @override
  String get acc_ar_title => 'House accounts';

  @override
  String get acc_ar_add => 'Add house account';

  @override
  String acc_ar_total(String amount) {
    return 'Receivable $amount';
  }

  @override
  String get acc_ar_empty_title => 'No house accounts yet';

  @override
  String get acc_ar_empty_body =>
      'Give a customer a house account so they can charge a bill to it.';

  @override
  String get acc_ar_col_customer => 'Customer';

  @override
  String get acc_ar_col_limit => 'Limit';

  @override
  String get acc_ar_col_balance => 'Balance';

  @override
  String get acc_ar_col_oldest => 'Oldest unpaid';

  @override
  String get acc_ar_col_ageing => 'Ageing';

  @override
  String get acc_ar_col_status => 'Status';

  @override
  String get acc_ar_col_actions => 'Actions';

  @override
  String get acc_ar_active => 'Active';

  @override
  String get acc_ar_disabled => 'Disabled';

  @override
  String get acc_ar_over_limit => 'Over limit';

  @override
  String get acc_ar_no_limit => 'No limit';

  @override
  String acc_ar_available(String amount) {
    return '$amount available';
  }

  @override
  String acc_ar_over_by(String amount) {
    return '$amount over';
  }

  @override
  String acc_ar_card_limit(String limit, String headroom) {
    return 'Limit $limit · $headroom';
  }

  @override
  String get acc_ar_statement => 'Statement';

  @override
  String get acc_ar_settle => 'Settle';

  @override
  String get acc_ar_limit => 'Limit';

  @override
  String acc_stmt_title(String name) {
    return 'Statement · $name';
  }

  @override
  String get acc_stmt_col_date => 'Date';

  @override
  String get acc_stmt_col_entry => 'Entry';

  @override
  String get acc_stmt_col_amount => 'Amount';

  @override
  String get acc_stmt_col_balance => 'Balance';

  @override
  String get acc_stmt_closing => 'Balance due';

  @override
  String get acc_stmt_empty_title => 'No entries';

  @override
  String get acc_stmt_empty_body => 'Charges and settlements appear here.';

  @override
  String get acc_settle_title => 'Record settlement';

  @override
  String acc_settle_subtitle(String name, String amount) {
    return '$name · balance $amount';
  }

  @override
  String get acc_settle_amount => 'Amount received (₹)';

  @override
  String get acc_settle_mode => 'Received by';

  @override
  String get acc_settle_reference => 'Reference (optional)';

  @override
  String get acc_settle_date => 'Date received';

  @override
  String get acc_settle_record => 'Record settlement';

  @override
  String get acc_settle_done => 'Settlement recorded.';

  @override
  String get acc_settle_err_amount => 'Enter an amount above zero.';

  @override
  String acc_settle_err_exceeds(String amount) {
    return 'That is more than the balance of $amount.';
  }

  @override
  String get acc_limit_title => 'House account';

  @override
  String get acc_limit_enabled => 'House account enabled';

  @override
  String get acc_limit_enabled_hint =>
      'The customer can charge a bill to their account.';

  @override
  String get acc_limit_amount => 'Credit limit (₹)';

  @override
  String get acc_limit_amount_hint => 'Leave empty for no limit.';

  @override
  String get acc_limit_err => 'Enter a limit above zero, or leave it empty.';

  @override
  String get acc_limit_saved => 'House account saved.';

  @override
  String get acc_pick_title => 'Add house account';

  @override
  String get acc_pick_subtitle => 'Find the customer by name or phone digits.';

  @override
  String get acc_pick_search => 'Search customers';

  @override
  String get acc_pick_go => 'Search';

  @override
  String get acc_pick_none => 'No customer found.';

  @override
  String get acc_x_title => 'X-report (shift)';

  @override
  String get acc_x_subtitle => 'Live totals so far. Nothing is saved.';

  @override
  String acc_x_date(String date) {
    return 'Business date $date';
  }

  @override
  String get acc_x_orders => 'Orders';

  @override
  String acc_x_orders_value(int paid, int open) {
    return '$paid paid · $open open';
  }

  @override
  String get acc_x_gross => 'Gross sales';

  @override
  String get acc_x_discounts => 'Discounts';

  @override
  String get acc_x_net => 'Net sales';

  @override
  String get acc_x_tips => 'Tips';

  @override
  String get acc_x_by_payment => 'By payment method';

  @override
  String acc_x_payment_row(String method, int count) {
    return '$method ($count)';
  }

  @override
  String get acc_x_cash_expected => 'Expected cash in drawer';

  @override
  String acc_x_voids(int count) {
    return 'Voids ($count)';
  }

  @override
  String acc_x_refunds(int count) {
    return 'Refunds ($count)';
  }

  @override
  String get acc_pos_cash_in_out => 'Cash in / out';

  @override
  String get acc_cash_title => 'Cash in / out';

  @override
  String get acc_cash_subtitle =>
      'Money into or out of the drawer outside sales.';

  @override
  String get acc_cash_in => 'Paid in';

  @override
  String get acc_cash_out => 'Paid out';

  @override
  String get acc_cash_amount => 'Amount (₹)';

  @override
  String get acc_cash_reason => 'Reason';

  @override
  String get acc_cash_reason_hint_in => 'Reservation deposit · guest name';

  @override
  String get acc_cash_reason_hint_out => 'Courier, petty payout';

  @override
  String get acc_cash_deposit_chip => 'Reservation deposit';

  @override
  String get acc_cash_deposit_hint =>
      'Books the cash as a customer deposit until it is used on the bill.';

  @override
  String get acc_cash_record => 'Record';

  @override
  String get acc_cash_recorded => 'Cash movement recorded.';

  @override
  String get acc_cash_err_amount => 'Enter an amount above zero.';

  @override
  String get acc_cash_err_reason => 'Give a reason of at least 3 characters.';

  @override
  String get acc_pay_house_title => 'House account';

  @override
  String acc_pay_house_chip(String balance, String limit) {
    return 'House account · $balance of $limit';
  }

  @override
  String acc_pay_house_chip_nolimit(String balance) {
    return 'House account · balance $balance';
  }

  @override
  String get acc_pay_house_over =>
      'Over the credit limit. The account must be settled first.';

  @override
  String get acc_pay_house_amount => 'Charge to house account (₹)';

  @override
  String acc_pay_house_hint(String amount) {
    return 'Up to $amount can be charged.';
  }

  @override
  String get acc_pay_house_hint_nolimit => 'No credit limit is set.';

  @override
  String acc_pay_house_applied(String amount) {
    return 'Charged to house account: $amount';
  }

  @override
  String get acc_warn_unbalanced =>
      'Day locked, but the ledger entry was posted to suspense because it did not balance. Ask an accountant to review it.';

  @override
  String get acc_l_apply => 'Apply';

  @override
  String get acc_l_cancel => 'Cancel';

  @override
  String get acc_l_save => 'Save';

  @override
  String get acc_l_close => 'Close';

  @override
  String get acc_l_prev => 'Previous';

  @override
  String get acc_l_next => 'Next';

  @override
  String get acc_l_from => 'From';

  @override
  String get acc_l_to => 'To';

  @override
  String get acc_l_total => 'Total';

  @override
  String get acc_l_date_hint => 'YYYY-MM-DD';

  @override
  String get acc_l_date_invalid => 'Enter a date as YYYY-MM-DD';

  @override
  String get acc_l_range_order => 'The start date is after the end date';

  @override
  String get acc_l_pick_date => 'Pick a date';

  @override
  String acc_l_page_of(int page, int pages) {
    return 'Page $page of $pages';
  }

  @override
  String get acc_l_col_account => 'Account';

  @override
  String get acc_l_col_balance => 'Balance';

  @override
  String get acc_l_col_credit => 'Credit';

  @override
  String get acc_l_col_date => 'Date';

  @override
  String get acc_l_col_debit => 'Debit';

  @override
  String get acc_l_col_journal => 'Journal';

  @override
  String get acc_l_col_narration => 'Narration';

  @override
  String get acc_l_col_party => 'Party';

  @override
  String acc_l_card_balance(String amount) {
    return 'Balance $amount';
  }

  @override
  String acc_l_card_credit(String amount) {
    return 'Credit $amount';
  }

  @override
  String acc_l_card_debit(String amount) {
    return 'Debit $amount';
  }

  @override
  String get acc_l_err_generic => 'Something went wrong. Try again.';

  @override
  String get acc_l_err_network =>
      'Couldn’t reach the server. Check your connection.';

  @override
  String get acc_l_err_forbidden => 'You don’t have permission to do that';

  @override
  String get acc_l_err_unbalanced => 'Debits and credits must be equal';

  @override
  String get acc_l_err_day_locked =>
      'That day is locked, so it can’t be changed';

  @override
  String get acc_l_err_code_exists => 'That account code is already used';

  @override
  String get acc_l_err_system_account =>
      'System accounts keep their type and can’t be deleted';

  @override
  String get acc_l_err_has_postings =>
      'An account with postings can’t change type';

  @override
  String get acc_l_err_has_balance =>
      'An account with a balance can’t be switched off';

  @override
  String get acc_l_err_match_mismatch =>
      'The selected lines don’t add up to the bank amount';

  @override
  String get acc_l_err_csv_unrecognised =>
      'That file isn’t a bank statement CSV we recognise';

  @override
  String get acc_l_err_already_reversed =>
      'This journal can’t be reversed again';

  @override
  String get acc_l_type_asset => 'Assets';

  @override
  String get acc_l_type_liability => 'Liabilities';

  @override
  String get acc_l_type_equity => 'Equity';

  @override
  String get acc_l_type_income => 'Income';

  @override
  String get acc_l_type_expense => 'Expenses';

  @override
  String get acc_l_src_manual => 'Manual';

  @override
  String get acc_l_src_day_close => 'Day close';

  @override
  String get acc_l_src_cogs => 'Cost of goods';

  @override
  String get acc_l_src_wastage => 'Wastage';

  @override
  String get acc_l_src_bill => 'Vendor bill';

  @override
  String get acc_l_src_debit_note => 'Debit note';

  @override
  String get acc_l_src_vendor_payment => 'Vendor payment';

  @override
  String get acc_l_src_expense => 'Expense';

  @override
  String get acc_l_src_cash_movement => 'Cash in/out';

  @override
  String get acc_l_src_house_settlement => 'House account settlement';

  @override
  String get acc_l_src_bank_match => 'Bank settlement';

  @override
  String get acc_l_src_opening => 'Opening balances';

  @override
  String get acc_l_ledger_account => 'Account';

  @override
  String get acc_l_ledger_party => 'Party (vendor or customer ID)';

  @override
  String get acc_l_ledger_new_journal => 'New journal';

  @override
  String get acc_l_ledger_opening => 'Opening balance';

  @override
  String get acc_l_ledger_closing => 'Closing balance';

  @override
  String get acc_l_ledger_empty => 'No postings in this period';

  @override
  String get acc_l_ledger_no_accounts => 'No accounts yet';

  @override
  String get acc_l_jr_reverse => 'Reverse';

  @override
  String acc_l_jr_reverse_title(String number) {
    return 'Reverse $number';
  }

  @override
  String get acc_l_jr_reverse_hint =>
      'This posts a new journal with debits and credits swapped. The original stays on the books.';

  @override
  String get acc_l_jr_reason => 'Reason';

  @override
  String get acc_l_jr_reason_short => 'Enter a reason (at least 3 characters)';

  @override
  String acc_l_jr_reversal_of(String number) {
    return 'Reversal of $number';
  }

  @override
  String get acc_l_jr_reversed => 'This journal has been reversed';

  @override
  String acc_l_jr_reversed_toast(String number) {
    return '$number reversed';
  }

  @override
  String get acc_l_mj_title => 'New manual journal';

  @override
  String get acc_l_mj_date => 'Date';

  @override
  String get acc_l_mj_narration => 'Narration';

  @override
  String get acc_l_mj_post => 'Post journal';

  @override
  String get acc_l_mj_add_line => 'Add line';

  @override
  String get acc_l_mj_remove_line => 'Remove line';

  @override
  String acc_l_mj_line_account(int n) {
    return 'Line $n account';
  }

  @override
  String acc_l_mj_total_debit(String amount) {
    return 'Total debit $amount';
  }

  @override
  String acc_l_mj_total_credit(String amount) {
    return 'Total credit $amount';
  }

  @override
  String get acc_l_mj_balanced => 'Balanced';

  @override
  String acc_l_mj_out_by(String amount) {
    return 'Out by $amount';
  }

  @override
  String acc_l_mj_posted(String number) {
    return 'Journal $number posted';
  }

  @override
  String get acc_l_coa_empty => 'No accounts yet';

  @override
  String get acc_l_coa_system => 'System';

  @override
  String get acc_l_coa_inactive => 'Inactive';

  @override
  String get acc_l_coa_add_sub => 'Add sub-account';

  @override
  String get acc_l_coa_edit => 'Edit account';

  @override
  String get acc_l_coa_expand => 'Expand';

  @override
  String get acc_l_coa_collapse => 'Collapse';

  @override
  String acc_l_coa_add_title(String parent) {
    return 'Add sub-account under $parent';
  }

  @override
  String acc_l_coa_edit_title(String code) {
    return 'Edit account $code';
  }

  @override
  String get acc_l_coa_code => 'Account code';

  @override
  String get acc_l_coa_name => 'Name';

  @override
  String get acc_l_coa_tally_name => 'Tally ledger name';

  @override
  String get acc_l_coa_tally_hint => 'Leave empty to use the account name';

  @override
  String acc_l_coa_tally_line(String name) {
    return 'Tally: $name';
  }

  @override
  String get acc_l_coa_type => 'Type';

  @override
  String acc_l_coa_type_line(String type) {
    return 'Type: $type';
  }

  @override
  String get acc_l_coa_system_note =>
      'This is a system account. You can rename it, but its type is fixed and it can’t be deleted.';

  @override
  String get acc_l_coa_active => 'Active';

  @override
  String get acc_l_coa_has_balance_note =>
      'An account with a balance can’t be switched off.';

  @override
  String get acc_l_coa_code_required => 'Enter a code without spaces';

  @override
  String get acc_l_coa_name_required => 'Enter a name';

  @override
  String acc_l_coa_added(String name) {
    return 'Added $name';
  }

  @override
  String acc_l_coa_saved(String name) {
    return 'Saved $name';
  }

  @override
  String get acc_l_pl_view_pl => 'Profit & loss';

  @override
  String get acc_l_pl_view_trial => 'Trial balance';

  @override
  String get acc_l_pl_this_month => 'This month';

  @override
  String get acc_l_pl_last_month => 'Last month';

  @override
  String get acc_l_pl_fy_to_date => 'Financial year to date';

  @override
  String get acc_l_pl_custom => 'Custom';

  @override
  String acc_l_pl_period(String from, String to) {
    return '$from to $to';
  }

  @override
  String acc_l_pl_compare(String from, String to) {
    return 'Compared with $from to $to';
  }

  @override
  String get acc_l_pl_this_period => 'This period';

  @override
  String get acc_l_pl_previous => 'Previous period';

  @override
  String get acc_l_pl_income => 'Income';

  @override
  String get acc_l_pl_total_income => 'Total income';

  @override
  String get acc_l_pl_cogs => 'Cost of goods sold';

  @override
  String get acc_l_pl_total_cogs => 'Total cost of goods sold';

  @override
  String get acc_l_pl_gross_profit => 'Gross profit';

  @override
  String acc_l_pl_margin(String pct) {
    return 'Gross margin $pct%';
  }

  @override
  String acc_l_pl_margin_previous(String pct) {
    return 'Previous $pct%';
  }

  @override
  String get acc_l_pl_expenses => 'Expenses by category';

  @override
  String get acc_l_pl_total_expenses => 'Total expenses';

  @override
  String get acc_l_pl_net_profit => 'Net profit';

  @override
  String get acc_l_pl_as_of => 'As of';

  @override
  String acc_l_tb_as_of(String date) {
    return 'Trial balance as of $date';
  }

  @override
  String get acc_l_tb_balanced => 'Debits equal credits';

  @override
  String acc_l_tb_out_by(String amount) {
    return 'Out of balance by $amount';
  }

  @override
  String get acc_l_bank_import => 'Import bank CSV';

  @override
  String get acc_l_bank_import_hint =>
      'Import your bank statement as a CSV file. Lines are matched to the ledger automatically.';

  @override
  String acc_l_bank_import_result(int imported, int duplicates) {
    return 'Imported $imported lines, skipped $duplicates duplicates.';
  }

  @override
  String acc_l_bank_import_errors(String errors) {
    return 'Rejected rows: $errors.';
  }

  @override
  String acc_l_bank_filter(String label, int count) {
    return '$label ($count)';
  }

  @override
  String get acc_l_bank_unmatched => 'Unmatched';

  @override
  String get acc_l_bank_matched => 'Matched';

  @override
  String get acc_l_bank_ignored => 'Ignored';

  @override
  String get acc_l_bank_all => 'All';

  @override
  String get acc_l_bank_none =>
      'No bank lines yet. Import a statement to start.';

  @override
  String get acc_l_bank_none_filter => 'No lines here';

  @override
  String acc_l_bank_ref(String ref) {
    return 'Ref $ref';
  }

  @override
  String acc_l_bank_money_in(String amount) {
    return 'In $amount';
  }

  @override
  String acc_l_bank_money_out(String amount) {
    return 'Out $amount';
  }

  @override
  String acc_l_bank_suggested(String narration, int score) {
    return 'Suggested: $narration ($score% match)';
  }

  @override
  String acc_l_bank_fee_line(String fee) {
    return 'Settlement fee $fee goes to Bank charges';
  }

  @override
  String acc_l_bank_matched_to(String summary) {
    return 'Matched to $summary';
  }

  @override
  String get acc_l_bank_match => 'Match';

  @override
  String get acc_l_bank_unmatch => 'Unmatch';

  @override
  String get acc_l_bank_ignore => 'Ignore';

  @override
  String get acc_l_bank_create_expense => 'Create expense';

  @override
  String get acc_l_bank_matched_toast => 'Matched';

  @override
  String get acc_l_bank_unmatched_toast => 'Unmatched';

  @override
  String get acc_l_bank_ignored_toast => 'Ignored';

  @override
  String get acc_l_bank_expense_toast => 'Expense created and matched';

  @override
  String get acc_l_match_title => 'Match bank line';

  @override
  String acc_l_match_bank_amount(String amount) {
    return 'Bank amount: $amount';
  }

  @override
  String get acc_l_match_pick =>
      'Pick the ledger lines this bank line settles. Several lines must add up to the bank amount.';

  @override
  String get acc_l_match_none => 'No ledger lines to match near this date';

  @override
  String acc_l_match_score(int score) {
    return '$score% match';
  }

  @override
  String get acc_l_match_selected => 'Selected';

  @override
  String get acc_l_match_received => 'Received in bank';

  @override
  String get acc_l_match_fee_label => 'Settlement fee';

  @override
  String get acc_l_match_select => 'Select at least one line';

  @override
  String get acc_l_match_exact => 'Amounts match';

  @override
  String acc_l_match_fee(String fee) {
    return 'Settlement fee $fee posts to Bank charges';
  }

  @override
  String acc_l_match_off_by(String amount) {
    return 'Off by $amount';
  }

  @override
  String get acc_l_expense_title => 'Create expense from bank line';

  @override
  String get acc_l_expense_category => 'Category';

  @override
  String get acc_l_expense_paid_to => 'Paid to';

  @override
  String get acc_l_expense_paid_to_required => 'Enter who was paid';

  @override
  String get acc_l_expense_create => 'Create expense';

  @override
  String acc_l_expense_summary(String amount, String date) {
    return '$amount paid on $date. This books an expense paid from Bank and matches the line.';
  }

  @override
  String get acc_l_export_title => 'Export to Tally / Xero';

  @override
  String get acc_l_export_format => 'Format';

  @override
  String get acc_l_export_tally => 'Tally XML';

  @override
  String get acc_l_export_csv => 'CSV journal';

  @override
  String get acc_l_export_tally_hint =>
      'Sales, Purchase, Payment, Receipt and Journal vouchers for import into Tally Prime.';

  @override
  String get acc_l_export_csv_hint =>
      'One row per journal line, for Xero, Zoho or a spreadsheet.';

  @override
  String get acc_l_export_run => 'Export';

  @override
  String acc_l_export_saved(String file) {
    return 'Exported $file';
  }

  @override
  String get acc_l_set_title => 'Accounting settings';

  @override
  String get acc_l_set_breadcrumb => 'Settings';

  @override
  String get acc_l_set_no_access => 'You can’t see accounting settings';

  @override
  String get acc_l_set_saved => 'Accounting settings saved';

  @override
  String get acc_l_set_rev_title => 'Revenue accounts';

  @override
  String get acc_l_set_rev_hint =>
      'Which income account each tax class posts its sales to.';

  @override
  String acc_l_set_rev_class(String name) {
    return 'Revenue account for $name';
  }

  @override
  String get acc_l_set_rev_default => 'Default (Other sales)';

  @override
  String get acc_l_set_rev_none =>
      'No tax classes yet. Add them under Tax settings.';

  @override
  String get acc_l_set_cat_title => 'Expense categories';

  @override
  String get acc_l_set_cat_hint =>
      'Each category posts its expenses to a ledger account. Existing expenses keep their category.';

  @override
  String get acc_l_set_cat_name => 'Category name';

  @override
  String get acc_l_set_cat_account => 'Ledger account';

  @override
  String get acc_l_set_cat_add => 'Add category';

  @override
  String get acc_l_set_cat_remove => 'Remove category';

  @override
  String get acc_l_set_general_title => 'Payables, cash and year';

  @override
  String get acc_l_set_fy => 'Financial year starts in';

  @override
  String get acc_l_set_terms => 'Default payment terms (days)';

  @override
  String get acc_l_set_terms_hint =>
      'Used for vendor bills when the vendor has no terms.';

  @override
  String get acc_l_set_tolerance => 'Cash difference tolerance (₹)';

  @override
  String get acc_l_set_tolerance_hint =>
      'A reason is needed at day close when the difference is more than this.';

  @override
  String get acc_l_set_lock_pin => 'Day lock needs a manager PIN';

  @override
  String get acc_l_set_lock_pin_hint => 'Ask for a PIN when locking a day.';

  @override
  String get acc_l_set_tally_title => 'Tally export';

  @override
  String get acc_l_set_tally_hint => 'Names used in the Tally XML.';

  @override
  String get acc_l_set_tally_company => 'Company name';

  @override
  String get acc_l_set_tally_company_hint =>
      'Optional. Leave empty to import into the open company.';

  @override
  String get acc_l_set_tally_sales => 'Sales voucher type';

  @override
  String get acc_l_set_tally_purchase => 'Purchase voucher type';

  @override
  String acc_l_set_err_range(int min, int max) {
    return 'Enter a number from $min to $max';
  }

  @override
  String get acc_l_set_err_tolerance => 'Enter an amount of 0 or more';

  @override
  String get acc_l_set_err_required => 'This is required';

  @override
  String get acc_l_set_err_cat_name => 'Enter a category name';

  @override
  String get acc_l_set_err_cat_duplicate => 'Two categories can’t share a name';

  @override
  String get acc_l_set_err_cat_account => 'Pick a ledger account';

  @override
  String get acc_l_month_1 => 'January';

  @override
  String get acc_l_month_2 => 'February';

  @override
  String get acc_l_month_3 => 'March';

  @override
  String get acc_l_month_4 => 'April';

  @override
  String get acc_l_month_5 => 'May';

  @override
  String get acc_l_month_6 => 'June';

  @override
  String get acc_l_month_7 => 'July';

  @override
  String get acc_l_month_8 => 'August';

  @override
  String get acc_l_month_9 => 'September';

  @override
  String get acc_l_month_10 => 'October';

  @override
  String get acc_l_month_11 => 'November';

  @override
  String get acc_l_month_12 => 'December';

  @override
  String get hr_title => 'Staff & shifts';

  @override
  String get hr_breadcrumb => 'People & money';

  @override
  String get hr_no_access => 'You can’t see staff and shifts on this device.';

  @override
  String get hr_tab_roster => 'Roster';

  @override
  String get hr_tab_attendance => 'Attendance';

  @override
  String get hr_tab_leave => 'Leave';

  @override
  String get hr_tab_templates => 'Shift templates';

  @override
  String get hr_tab_tips => 'Tips & service charge';

  @override
  String get hr_tab_payroll => 'Payroll export';

  @override
  String get hr_copy_last_week => 'Copy last week';

  @override
  String get hr_publish_roster => 'Publish roster';

  @override
  String get hr_add_shift => 'Add shift';

  @override
  String get hr_cancel => 'Cancel';

  @override
  String get hr_save => 'Save';

  @override
  String get hr_close => 'Close';

  @override
  String get hr_edit => 'Edit';

  @override
  String get hr_apply => 'Apply';

  @override
  String get hr_remove => 'Remove';

  @override
  String get hr_active => 'Active';

  @override
  String get hr_inactive => 'Inactive';

  @override
  String get hr_activate => 'Activate';

  @override
  String get hr_deactivate => 'Deactivate';

  @override
  String get hr_from => 'From';

  @override
  String get hr_to => 'To';

  @override
  String get hr_off => 'Off';

  @override
  String get hr_col_staff => 'Staff';

  @override
  String get hr_col_hours => 'Hours';

  @override
  String get hr_col_actions => 'Actions';

  @override
  String get hr_col_status => 'Status';

  @override
  String hr_minutes_short(int minutes) {
    return '$minutes min';
  }

  @override
  String get hr_err_generic => 'Something went wrong. Please try again.';

  @override
  String get hr_err_network =>
      'Couldn’t reach the server. Check your connection.';

  @override
  String get hr_err_forbidden => 'You don’t have permission to do that.';

  @override
  String get hr_err_shift_overlap =>
      'This overlaps another shift for the same person.';

  @override
  String get hr_err_on_leave => 'This person is on approved leave that day.';

  @override
  String get hr_err_over_weekly_hours =>
      'This takes the person over their weekly hours limit.';

  @override
  String get hr_err_tip_unallocated =>
      'Nobody has worked hours this week, so the pool can’t be split yet. Check Attendance first.';

  @override
  String get hr_err_tip_locked =>
      'This week is already locked and can’t be changed.';

  @override
  String get hr_err_payroll_blocked =>
      'Payroll can’t be exported while clock-outs are missing. Fix them in Attendance first.';

  @override
  String get hr_err_staff_exists =>
      'This user already has a staff profile at this outlet.';

  @override
  String get hr_err_reason_required => 'Enter a reason';

  @override
  String get hr_err_insufficient_balance =>
      'There isn’t enough leave balance for this.';

  @override
  String get hr_err_leave_overlap =>
      'This overlaps other leave for the same person.';

  @override
  String get hr_err_config_invalid =>
      'These HR settings aren’t valid. Check the fields and try again.';

  @override
  String get hr_err_date_invalid => 'Enter a date as YYYY-MM-DD';

  @override
  String get hr_err_range_order => 'The start date is after the end date';

  @override
  String get hr_err_number => 'Enter a valid number';

  @override
  String get hr_err_required => 'This is required';

  @override
  String hr_roster_week(String range) {
    return 'Week of $range';
  }

  @override
  String get hr_week_prev => 'Previous week';

  @override
  String get hr_week_next => 'Next week';

  @override
  String get hr_week_this => 'This week';

  @override
  String get hr_roster_draft => 'Draft changes';

  @override
  String get hr_roster_published => 'Published';

  @override
  String get hr_roster_empty_badge => 'No shifts yet';

  @override
  String hr_roster_labour(String percent) {
    return 'Labour cost $percent% of sales';
  }

  @override
  String get hr_roster_labour_none => 'Labour cost: no sales forecast yet';

  @override
  String hr_roster_uncosted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count staff without an hourly cost are left out.',
      one: '1 staff member without an hourly cost is left out.',
    );
    return '$_temp0';
  }

  @override
  String get hr_roster_no_staff => 'No staff profiles yet';

  @override
  String get hr_roster_no_staff_hint =>
      'Add staff profiles under Shift templates, then build the week here.';

  @override
  String hr_roster_hours_short(String hours) {
    return '$hours h';
  }

  @override
  String get hr_shift_add_title => 'Add shift';

  @override
  String get hr_shift_edit_title => 'Edit shift';

  @override
  String get hr_shift_staff => 'Staff';

  @override
  String get hr_shift_date => 'Date';

  @override
  String get hr_shift_template => 'Shift';

  @override
  String get hr_shift_custom => 'Custom times';

  @override
  String get hr_shift_station => 'Station';

  @override
  String get hr_shift_no_station => 'No station';

  @override
  String get hr_shift_start => 'Start';

  @override
  String get hr_shift_end => 'End';

  @override
  String get hr_shift_break => 'Break';

  @override
  String hr_shift_break_minutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get hr_shift_overtime => 'Overtime after';

  @override
  String hr_shift_overtime_hours(int hours) {
    return '$hours hours';
  }

  @override
  String get hr_shift_overtime_hint => 'Set in HR settings';

  @override
  String get hr_shift_note => 'Note for staff';

  @override
  String get hr_shift_note_hint => 'e.g. Match night, extra cover';

  @override
  String get hr_shift_delete => 'Delete shift';

  @override
  String get hr_shift_delete_title => 'Delete this shift?';

  @override
  String hr_shift_delete_message(String name, String date) {
    return 'Delete the shift of $name on $date?';
  }

  @override
  String get hr_shift_delete_confirm => 'Delete';

  @override
  String get hr_shift_deleted => 'Shift deleted';

  @override
  String get hr_shift_saved => 'Shift saved';

  @override
  String get hr_shift_save_anyway => 'Save anyway';

  @override
  String get hr_shift_err_staff => 'Pick a staff member';

  @override
  String get hr_shift_err_time => 'Enter a time as HH:mm';

  @override
  String get hr_shift_footer =>
      'Staff get the published roster on WhatsApp and in the app.';

  @override
  String get hr_copy_title => 'Copy last week';

  @override
  String hr_copy_created(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shifts copied as drafts.',
      one: '1 shift copied as a draft.',
      zero: 'No shifts were copied.',
    );
    return '$_temp0';
  }

  @override
  String hr_copy_skipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shifts were skipped:',
      one: '1 shift was skipped:',
    );
    return '$_temp0';
  }

  @override
  String get hr_copy_skip_on_leave => 'on approved leave';

  @override
  String get hr_copy_skip_inactive => 'no longer active';

  @override
  String hr_publish_title(String week) {
    return 'Publish the week of $week?';
  }

  @override
  String get hr_publish_confirm => 'Publish';

  @override
  String hr_publish_notified(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people get their week on WhatsApp and in the app: $names.',
      one: '1 person gets their week on WhatsApp and in the app: $names.',
    );
    return '$_temp0';
  }

  @override
  String get hr_publish_nobody =>
      'Nobody gets a WhatsApp message. Staff see the roster in the app.';

  @override
  String hr_publish_app_only(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count people have no WhatsApp consent or number and see the roster in the app only.',
      one:
          '1 person has no WhatsApp consent or number and sees the roster in the app only.',
    );
    return '$_temp0';
  }

  @override
  String hr_publish_done(int published, int notified) {
    return 'Published $published shifts · $notified notified';
  }

  @override
  String get hr_att_today_title => 'Today’s attendance';

  @override
  String get hr_att_today_hint => 'Clock-in by PIN on the POS';

  @override
  String get hr_att_today_empty => 'Nobody is rostered today.';

  @override
  String get hr_att_col_scheduled => 'Scheduled';

  @override
  String get hr_att_col_in => 'Clocked in';

  @override
  String get hr_att_col_out => 'Clocked out';

  @override
  String get hr_att_col_break => 'Break';

  @override
  String get hr_att_col_status => 'Status';

  @override
  String get hr_att_col_date => 'Date';

  @override
  String get hr_att_col_worked => 'Worked';

  @override
  String get hr_att_col_overtime => 'Overtime';

  @override
  String get hr_att_col_flags => 'Flags';

  @override
  String get hr_staff_col_name => 'Name';

  @override
  String get hr_att_scheduled => 'Scheduled';

  @override
  String get hr_att_on_shift => 'On shift';

  @override
  String get hr_att_on_break => 'On break';

  @override
  String hr_att_late(int minutes) {
    return 'Late $minutes min';
  }

  @override
  String get hr_att_absent => 'Absent';

  @override
  String get hr_att_done => 'Done';

  @override
  String get hr_att_missing_out => 'Missing clock-out';

  @override
  String get hr_att_on_leave => 'On leave';

  @override
  String get hr_att_mark_leave => 'Mark leave';

  @override
  String get hr_att_find_cover => 'Find cover';

  @override
  String get hr_att_range_title => 'Attendance by date';

  @override
  String get hr_att_range_empty => 'No attendance in this range.';

  @override
  String get hr_att_staff_filter => 'Staff';

  @override
  String get hr_att_everyone => 'Everyone';

  @override
  String get hr_flag_missing_out => 'Missing clock-out';

  @override
  String get hr_flag_late => 'Late';

  @override
  String get hr_flag_absent => 'Absent';

  @override
  String get hr_flag_edited => 'Edited';

  @override
  String hr_events_title(String name, String date) {
    return '$name · $date';
  }

  @override
  String get hr_events_add => 'Add event';

  @override
  String get hr_events_empty => 'No clock events this day.';

  @override
  String get hr_event_in => 'Clock in';

  @override
  String get hr_event_break_start => 'Break start';

  @override
  String get hr_event_break_end => 'Break end';

  @override
  String get hr_event_out => 'Clock out';

  @override
  String get hr_event_voided => 'Replaced';

  @override
  String get hr_event_type => 'Event';

  @override
  String get hr_event_time => 'Time';

  @override
  String get hr_event_reason => 'Reason';

  @override
  String get hr_event_add_title => 'Add clock event';

  @override
  String get hr_event_edit_title => 'Edit clock event';

  @override
  String get hr_event_saved => 'Saved. The change is kept in the audit trail.';

  @override
  String hr_markleave_title(String name) {
    return 'Mark $name on leave';
  }

  @override
  String get hr_markleave_confirm => 'Mark on leave';

  @override
  String hr_markleave_done(String name) {
    return '$name marked on leave';
  }

  @override
  String hr_cover_title(String name) {
    return 'Cover for $name';
  }

  @override
  String get hr_cover_none =>
      'No one is free: same role, not rostered, not on leave and under the hours limit.';

  @override
  String hr_cover_hours(String hours) {
    return '$hours h this week';
  }

  @override
  String get hr_cover_assign => 'Assign';

  @override
  String hr_cover_assigned(String name, String time) {
    return '$name now covers the $time shift';
  }

  @override
  String get hr_leave_title => 'Leave requests';

  @override
  String hr_leave_title_waiting(int count) {
    return 'Leave requests · $count waiting';
  }

  @override
  String get hr_leave_policy => 'Leave policy';

  @override
  String get hr_leave_filter_pending => 'Waiting';

  @override
  String get hr_leave_filter_approved => 'Approved';

  @override
  String get hr_leave_filter_declined => 'Declined';

  @override
  String get hr_leave_filter_all => 'All';

  @override
  String get hr_leave_empty => 'No leave requests here.';

  @override
  String get hr_leave_col_type => 'Type';

  @override
  String get hr_leave_col_dates => 'Dates';

  @override
  String get hr_leave_col_days => 'Days';

  @override
  String get hr_leave_col_balance => 'Balance after';

  @override
  String get hr_leave_col_clash => 'Clash';

  @override
  String hr_leave_clash_left(int remaining, String role) {
    return '$remaining $role left';
  }

  @override
  String hr_leave_cover_found(String names) {
    return 'Cover found: $names';
  }

  @override
  String get hr_leave_no_clash => 'No clash';

  @override
  String get hr_leave_approve => 'Approve';

  @override
  String get hr_leave_decline => 'Decline';

  @override
  String hr_leave_approved(String name) {
    return 'Leave approved for $name';
  }

  @override
  String hr_leave_declined(String name) {
    return 'Leave declined for $name';
  }

  @override
  String hr_leave_cancelled_shifts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shifts were cancelled. Find cover for them?',
      one: '1 shift was cancelled. Find cover for it?',
    );
    return '$_temp0';
  }

  @override
  String get hr_bal_title => 'Leave balances';

  @override
  String get hr_bal_empty => 'No leave balances yet.';

  @override
  String hr_bal_cell(String available, String total) {
    return '$available of $total';
  }

  @override
  String get hr_bal_adjust => 'Adjust';

  @override
  String hr_bal_adjust_title(String name) {
    return 'Adjust balance · $name';
  }

  @override
  String get hr_bal_adjust_amount => 'Manual adjustment (days)';

  @override
  String get hr_bal_adjust_hint =>
      'Use a minus to take days away. This replaces the earlier adjustment.';

  @override
  String hr_bal_saved(String name) {
    return 'Balance updated for $name';
  }

  @override
  String get hr_swap_title => 'Shift swaps';

  @override
  String get hr_swap_empty => 'No swaps waiting.';

  @override
  String hr_swap_line(String from, String shift, String to) {
    return '$from offers $shift to $to';
  }

  @override
  String get hr_swap_accepted => 'Accepted by the colleague, waiting for you';

  @override
  String get hr_swap_offered => 'Offered, waiting for the colleague';

  @override
  String get hr_swap_approved => 'Swap approved. The roster is updated.';

  @override
  String get hr_swap_declined => 'Swap declined';

  @override
  String get hr_tpl_title => 'Shift templates';

  @override
  String get hr_tpl_add => 'Add template';

  @override
  String get hr_tpl_edit => 'Edit template';

  @override
  String get hr_tpl_empty => 'No shift templates yet.';

  @override
  String get hr_tpl_col_name => 'Name';

  @override
  String get hr_tpl_col_times => 'Times';

  @override
  String get hr_tpl_col_break => 'Break (min)';

  @override
  String get hr_tpl_col_colour => 'Colour';

  @override
  String get hr_tpl_next_day => '(next day)';

  @override
  String get hr_tpl_overnight_hint =>
      'The shift ends the next day and belongs to its start date.';

  @override
  String get hr_tpl_saved => 'Template saved';

  @override
  String get hr_station_title => 'Stations';

  @override
  String get hr_station_empty => 'No stations yet.';

  @override
  String get hr_station_new => 'New station';

  @override
  String get hr_station_add => 'Add station';

  @override
  String get hr_staff_title => 'Staff profiles';

  @override
  String get hr_staff_add => 'Add staff profile';

  @override
  String get hr_staff_edit => 'Edit staff profile';

  @override
  String get hr_staff_empty => 'No staff profiles yet.';

  @override
  String get hr_staff_user => 'User';

  @override
  String get hr_staff_col_role => 'Role';

  @override
  String get hr_staff_col_station => 'Default station';

  @override
  String get hr_staff_col_cost => 'Hourly cost (₹)';

  @override
  String get hr_staff_cost_hint =>
      'Only for the labour cost estimate, not salary.';

  @override
  String get hr_staff_col_max => 'Max hours a week';

  @override
  String get hr_staff_col_whatsapp => 'WhatsApp';

  @override
  String get hr_staff_designation => 'Designation';

  @override
  String get hr_staff_joined => 'Joined on';

  @override
  String get hr_staff_whatsapp => 'WhatsApp consent';

  @override
  String get hr_staff_whatsapp_hint =>
      'Send this person their published roster on WhatsApp.';

  @override
  String get hr_staff_consent_yes => 'Consent given';

  @override
  String get hr_staff_consent_no => 'No consent';

  @override
  String get hr_staff_saved => 'Staff profile saved';

  @override
  String hr_tips_week(String week) {
    return 'Week of $week';
  }

  @override
  String hr_tips_title(String week) {
    return 'Tips & service charge · $week';
  }

  @override
  String get hr_tips_status_draft => 'Not paid out yet';

  @override
  String get hr_tips_status_locked => 'Locked and added to payroll';

  @override
  String get hr_tips_pool => 'Pool this week';

  @override
  String get hr_tips_tips => 'Tips';

  @override
  String get hr_tips_service => 'Service charge';

  @override
  String get hr_tips_house => 'House keeps';

  @override
  String get hr_tips_split_by => 'Split by';

  @override
  String get hr_tips_method_points => 'Hours worked × role points';

  @override
  String get hr_tips_method_equal => 'Equal shares';

  @override
  String get hr_tips_method_hours => 'Hours only';

  @override
  String get hr_tips_empty => 'No worked hours this week yet.';

  @override
  String get hr_tips_col_points => 'Role points';

  @override
  String get hr_tips_col_share => 'Share';

  @override
  String get hr_tips_col_amount => 'Amount';

  @override
  String get hr_tips_col_adjust => 'Adjustment';

  @override
  String get hr_tips_adjust => 'Adjust';

  @override
  String hr_tips_adjust_title(String name) {
    return 'Adjust · $name';
  }

  @override
  String get hr_tips_adjust_amount => 'Adjustment (₹)';

  @override
  String get hr_tips_adjust_hint =>
      'Use a minus to take money away. A reason is kept with the line.';

  @override
  String hr_tips_adjusted(String name) {
    return 'Adjustment saved for $name';
  }

  @override
  String get hr_tips_lock => 'Lock & add to payroll';

  @override
  String hr_tips_lock_title(String week) {
    return 'Lock $week and add to payroll?';
  }

  @override
  String hr_tips_lock_message(String amount) {
    return 'This adds payout lines for $amount to payroll and posts the journal. The week can’t be changed after that.';
  }

  @override
  String get hr_tips_locked_toast => 'Locked and added to payroll';

  @override
  String get hr_tips_locked_note =>
      'This week is locked. Its payout lines went to payroll.';

  @override
  String hr_pay_title(String period) {
    return 'Payroll export · $period';
  }

  @override
  String get hr_pay_format => 'Format';

  @override
  String get hr_pay_format_xlsx => 'Excel (generic)';

  @override
  String get hr_pay_format_tally => 'Tally payroll';

  @override
  String get hr_pay_format_zoho => 'Zoho Payroll';

  @override
  String get hr_pay_outlets => 'Outlet';

  @override
  String get hr_pay_staff => 'Staff';

  @override
  String get hr_pay_hours => 'Hours · overtime';

  @override
  String get hr_pay_tips => 'Tips & service to pay';

  @override
  String hr_pay_blocked(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count staff have missing clock-outs ($names). Fix them in Attendance before exporting.',
      one:
          '1 staff member has a missing clock-out ($names). Fix it in Attendance before exporting.',
    );
    return '$_temp0';
  }

  @override
  String get hr_pay_fix => 'Fix attendance';

  @override
  String get hr_pay_export => 'Export';

  @override
  String hr_pay_saved(String filename) {
    return 'Exported $filename';
  }

  @override
  String get hr_pay_boundary =>
      'Bank account and salary details stay in your payroll software. This app sends hours, overtime and tips only.';

  @override
  String get hr_set_title => 'HR settings';

  @override
  String get hr_set_breadcrumb => 'Settings';

  @override
  String get hr_set_no_access => 'You can’t see HR settings on this device.';

  @override
  String get hr_set_view_only =>
      'You can view these settings but not change them.';

  @override
  String get hr_set_saved => 'HR settings saved';

  @override
  String get hr_set_err_fix => 'Fix the highlighted fields first.';

  @override
  String get hr_set_roles_title => 'Roles';

  @override
  String get hr_set_roles_hint =>
      'Points weigh the tips split. The minimum is how many people of that role must work each day before leave raises a clash.';

  @override
  String get hr_set_role_name => 'Role';

  @override
  String get hr_set_role_points => 'Role points';

  @override
  String get hr_set_role_min => 'Minimum per day';

  @override
  String get hr_set_role_add => 'Add role';

  @override
  String get hr_set_leave_title => 'Leave types';

  @override
  String get hr_set_leave_name => 'Leave type';

  @override
  String get hr_set_leave_days => 'Days a year';

  @override
  String get hr_set_leave_paid => 'Paid';

  @override
  String get hr_set_leave_add => 'Add leave type';

  @override
  String get hr_set_year_start => 'Leave year starts in';

  @override
  String get hr_set_att_title => 'Attendance and overtime';

  @override
  String get hr_set_late => 'Late after (min)';

  @override
  String get hr_set_late_hint => 'A clock-in after this is shown as late.';

  @override
  String get hr_set_absent => 'Absent after (min)';

  @override
  String get hr_set_absent_hint =>
      'No clock-in by then raises an absent alert.';

  @override
  String get hr_set_daily_ot => 'Daily overtime after (hours)';

  @override
  String get hr_set_daily_ot_hint =>
      'Worked time beyond this in a day is overtime.';

  @override
  String get hr_set_weekly_ot => 'Weekly overtime after (hours)';

  @override
  String get hr_set_weekly_ot_hint =>
      'Counted as the greater of daily and weekly, never both.';

  @override
  String get hr_set_tips_title => 'Tips and service charge';

  @override
  String get hr_set_house => 'House keeps (% of service charge)';

  @override
  String get hr_set_house_hint =>
      'The rest of the service charge joins the tips pool.';

  @override
  String get hr_set_cash_tips => 'Include cash tips';

  @override
  String get hr_set_cash_tips_hint =>
      'Cash tips recorded on payments join the pool.';

  @override
  String get hr_set_publish_title => 'Publishing';

  @override
  String get hr_set_whatsapp => 'Send the roster on WhatsApp';

  @override
  String get hr_set_whatsapp_hint =>
      'Only people with WhatsApp consent and a number get a message.';

  @override
  String get hr_err_tip_empty =>
      'There is nothing in the pool this week to pay out.';

  @override
  String get hr_err_adjustment_too_low =>
      'This adjustment would take the person’s amount below zero.';

  @override
  String get hr_err_pin_ambiguous =>
      'More than one person has this PIN. Ask them to clock in from their own sign-in.';

  @override
  String get hr_me_title => 'My shifts';

  @override
  String hr_me_greeting(String name) {
    return 'Hi $name';
  }

  @override
  String hr_me_today_at(String station) {
    return 'Today · $station';
  }

  @override
  String get hr_me_today => 'Today';

  @override
  String get hr_me_no_shift_today => 'No shift today';

  @override
  String get hr_me_off => 'Off';

  @override
  String get hr_me_status_scheduled => 'Not clocked in yet';

  @override
  String hr_me_status_clocked_in(String time) {
    return 'Clocked in $time · on time';
  }

  @override
  String hr_me_status_clocked_in_late(String time, int minutes) {
    return 'Clocked in $time · late $minutes min';
  }

  @override
  String get hr_me_status_on_break => 'On break';

  @override
  String hr_me_status_waiting_late(int minutes) {
    return 'Late $minutes min · not clocked in';
  }

  @override
  String get hr_me_status_absent => 'Marked absent';

  @override
  String get hr_me_status_done => 'Shift done · clocked out';

  @override
  String get hr_me_status_missing_out => 'Clock-out missing';

  @override
  String get hr_me_status_on_leave => 'On leave';

  @override
  String get hr_me_clock_button => 'Clock in / out';

  @override
  String get hr_me_upcoming => 'Next shifts';

  @override
  String get hr_me_upcoming_empty => 'No shifts in the next two weeks';

  @override
  String hr_me_day_shift(String day, String shift) {
    return '$day · $shift';
  }

  @override
  String get hr_me_wd_1 => 'Mon';

  @override
  String get hr_me_wd_2 => 'Tue';

  @override
  String get hr_me_wd_3 => 'Wed';

  @override
  String get hr_me_wd_4 => 'Thu';

  @override
  String get hr_me_wd_5 => 'Fri';

  @override
  String get hr_me_wd_6 => 'Sat';

  @override
  String get hr_me_wd_7 => 'Sun';

  @override
  String get hr_me_swap_requested => 'Swap requested';

  @override
  String get hr_me_swap_accepted => 'Swap accepted · manager to approve';

  @override
  String hr_me_time_range(String start, String end) {
    return '$start – $end';
  }

  @override
  String get hr_me_tips_title => 'Tips this week';

  @override
  String get hr_me_tips_note => 'Added to payroll once the week is locked';

  @override
  String get hr_me_leave_title => 'Leave balance';

  @override
  String get hr_me_days_one => '1 day';

  @override
  String hr_me_days_other(String days) {
    return '$days days';
  }

  @override
  String hr_me_leave_row(String type, String days) {
    return '$type · $days';
  }

  @override
  String get hr_me_leave_pending_title => 'Pending requests';

  @override
  String hr_me_leave_pending_row(
      String type, String from, String to, String days) {
    return '$type · $from to $to · $days';
  }

  @override
  String get hr_me_cancel => 'Cancel request';

  @override
  String get hr_me_cancelled_toast => 'Leave request cancelled';

  @override
  String get hr_me_request_leave => 'Request leave';

  @override
  String get hr_me_swap_shift => 'Swap a shift';

  @override
  String get hr_me_incoming_title => 'Swap offers for you';

  @override
  String hr_me_incoming_row(String name, String shift) {
    return '$name offers $shift';
  }

  @override
  String hr_me_incoming_note(String note) {
    return '“$note”';
  }

  @override
  String get hr_me_accept => 'Accept';

  @override
  String get hr_me_decline => 'Decline';

  @override
  String get hr_me_accepted_toast =>
      'Accepted. Your manager approves the swap next.';

  @override
  String get hr_me_declined_toast => 'Offer declined';

  @override
  String get hr_me_no_profile_title => 'No staff profile';

  @override
  String get hr_me_no_profile_body =>
      'You aren\'t set up as staff at this outlet. Ask your manager to add you.';

  @override
  String get hr_me_load_error => 'Couldn\'t load your shifts';

  @override
  String get hr_me_leave_sheet_title => 'Request leave';

  @override
  String get hr_me_leave_type => 'Leave type';

  @override
  String get hr_me_leave_from => 'First day (YYYY-MM-DD)';

  @override
  String get hr_me_leave_to => 'Last day (YYYY-MM-DD)';

  @override
  String get hr_me_leave_to_hint => 'Same day if empty';

  @override
  String get hr_me_leave_pick_date => 'Pick a date';

  @override
  String get hr_me_leave_half => 'Half day';

  @override
  String get hr_me_leave_reason => 'Reason (optional)';

  @override
  String hr_me_leave_balance_line(String days) {
    return 'Balance: $days';
  }

  @override
  String hr_me_leave_calc(String request, String left) {
    return 'This request: $request · $left left';
  }

  @override
  String get hr_me_leave_send => 'Send request';

  @override
  String get hr_me_leave_sent => 'Leave request sent';

  @override
  String get hr_me_leave_err_type => 'Pick a leave type';

  @override
  String get hr_me_leave_err_from => 'Enter the first day';

  @override
  String get hr_me_leave_err_date => 'Use a real date like 2026-11-30';

  @override
  String get hr_me_leave_err_range => 'The last day is before the first day';

  @override
  String get hr_me_leave_err_half => 'A half day is a single day';

  @override
  String hr_me_leave_err_balance(String days) {
    return 'Not enough balance. You have $days.';
  }

  @override
  String get hr_me_err_insufficient =>
      'Not enough leave balance for this request.';

  @override
  String get hr_me_err_overlap =>
      'You already have leave on some of these days.';

  @override
  String get hr_me_swap_sheet_title => 'Swap a shift';

  @override
  String get hr_me_swap_pick_shift => 'Which shift?';

  @override
  String get hr_me_swap_pick_colleague => 'Offer it to';

  @override
  String get hr_me_swap_note => 'Note (optional)';

  @override
  String get hr_me_swap_send => 'Send offer';

  @override
  String hr_me_swap_sent(String name) {
    return 'Offer sent to $name';
  }

  @override
  String get hr_me_swap_no_shifts => 'You have no upcoming shifts to swap';

  @override
  String get hr_me_swap_err_shift => 'Choose a shift';

  @override
  String get hr_me_swap_err_colleague => 'Choose a colleague';

  @override
  String get hr_me_clock_title => 'Clock in / out';

  @override
  String get hr_me_clock_for_me => 'For me';

  @override
  String get hr_me_clock_for_other => 'Someone else (PIN)';

  @override
  String get hr_me_clock_state_notin => 'You\'re not clocked in';

  @override
  String hr_me_clock_state_in(String time) {
    return 'Clocked in since $time';
  }

  @override
  String get hr_me_clock_state_break => 'You are on a break';

  @override
  String get hr_me_clock_pin_prompt =>
      'Choose what to do, then enter the 4-digit PIN';

  @override
  String get hr_me_clock_pick_first => 'Choose an action first';

  @override
  String get hr_me_clock_close => 'Close';

  @override
  String get hr_me_action_in => 'Clock in';

  @override
  String get hr_me_action_break_start => 'Start break';

  @override
  String get hr_me_action_break_end => 'End break';

  @override
  String get hr_me_action_out => 'Clock out';

  @override
  String hr_me_toast_in_ok(String name) {
    return '$name clocked in · On time';
  }

  @override
  String hr_me_toast_in_late(String name, int minutes) {
    return '$name clocked in · Late $minutes min';
  }

  @override
  String hr_me_toast_break_start(String name) {
    return '$name is on a break';
  }

  @override
  String hr_me_toast_break_end(String name) {
    return '$name is back from the break';
  }

  @override
  String hr_me_toast_out(String name, String worked) {
    return '$name clocked out · Worked $worked';
  }

  @override
  String hr_me_worked_hm(int hours, int minutes) {
    return '$hours h $minutes m';
  }

  @override
  String hr_me_worked_m(int minutes) {
    return '$minutes m';
  }

  @override
  String get hr_me_err_sequence =>
      'That isn\'t possible right now. The order is clock in, breaks, clock out.';

  @override
  String get hr_me_err_pin_invalid => 'Wrong PIN.';

  @override
  String hr_me_err_pin_attempts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wrong PIN. $count attempts left.',
      one: 'Wrong PIN. 1 attempt left.',
    );
    return '$_temp0';
  }

  @override
  String hr_me_err_pin_locked(int minutes) {
    return 'Too many wrong PINs. Try again in $minutes min.';
  }

  @override
  String get hr_me_err_pin_locked_plain =>
      'Too many wrong PINs. Try again later.';

  @override
  String get hr_me_err_network =>
      'Couldn\'t reach the server. Check your connection.';

  @override
  String get hr_me_err_forbidden => 'You can\'t do that.';

  @override
  String get hr_me_err_generic => 'Something went wrong. Try again.';

  @override
  String get hr_me_clock_ambiguous =>
      'This PIN belongs to more than one person — pick your name';

  @override
  String get hr_me_clock_ambiguous_back => 'Use a different PIN';

  @override
  String get mo_cancel => 'Cancel';

  @override
  String get mo_save => 'Save';

  @override
  String get mo_outlets_title => 'Outlets';

  @override
  String get mo_outlets_breadcrumb => 'Settings';

  @override
  String get mo_outlets_new => 'New outlet';

  @override
  String get mo_outlets_edit => 'Edit';

  @override
  String get mo_outlets_empty_title => 'No outlets yet';

  @override
  String get mo_outlets_empty_message =>
      'Add your first outlet to assign staff and devices to it.';

  @override
  String mo_outlets_created(String name) {
    return '$name created.';
  }

  @override
  String get mo_outlets_saved => 'Outlet saved.';

  @override
  String get mo_outlet_kind_outlet => 'Outlet';

  @override
  String get mo_outlet_kind_ck => 'Central kitchen';

  @override
  String get mo_outlet_company => 'Company-owned';

  @override
  String get mo_outlet_franchise => 'Franchise';

  @override
  String get mo_outlet_inactive => 'Inactive';

  @override
  String get mo_outlet_no_gstin => 'No GSTIN';

  @override
  String mo_outlet_gstin(String gstin, String state) {
    return 'GSTIN $gstin · state $state';
  }

  @override
  String mo_outlet_invoice_prefix(String prefix) {
    return 'Invoice prefix $prefix';
  }

  @override
  String mo_outlet_counts(int users, int tables, int devices) {
    return '$users users · $tables tables · $devices devices';
  }

  @override
  String get mo_fr_terms_title => 'Franchise terms';

  @override
  String get mo_fr_terms => 'Terms';

  @override
  String mo_fr_terms_value(String royalty, String marketing, String markup) {
    return 'Royalty $royalty% · marketing $marketing% · supply markup $markup%';
  }

  @override
  String mo_fr_since(String date) {
    return 'Since $date';
  }

  @override
  String get mo_fr_franchisee => 'Franchisee (legal name)';

  @override
  String get mo_fr_contact => 'Contact person';

  @override
  String get mo_fr_phone => 'Contact phone';

  @override
  String get mo_fr_email => 'Contact email';

  @override
  String get mo_fr_start => 'Start date';

  @override
  String get mo_fr_royalty => 'Royalty (% of net sales)';

  @override
  String get mo_fr_marketing => 'Marketing fee (% of net sales)';

  @override
  String get mo_fr_markup => 'Supply markup (%)';

  @override
  String get mo_fr_markup_help =>
      'Added to cost when this outlet is supplied from the central kitchen.';

  @override
  String get mo_form_name => 'Name';

  @override
  String get mo_form_code => 'Code';

  @override
  String get mo_form_code_help => 'Short code shown on bills, for example ROOF';

  @override
  String get mo_form_prefix => 'Invoice prefix';

  @override
  String get mo_form_prefix_help =>
      'Capital letters and digits, up to 8. Each prefix has its own bill series.';

  @override
  String get mo_form_address => 'Address';

  @override
  String get mo_form_timezone => 'Timezone';

  @override
  String get mo_form_legal_name => 'Legal name';

  @override
  String get mo_form_legal_help =>
      'Printed on invoices. Leave empty to use the business name.';

  @override
  String get mo_form_gstin => 'GSTIN';

  @override
  String get mo_form_state_code => 'GST state code';

  @override
  String get mo_form_state_help =>
      'Two digits, for example 33. Taken from the GSTIN when empty.';

  @override
  String get mo_form_phone => 'Phone';

  @override
  String get mo_form_kind => 'Type';

  @override
  String get mo_form_kind_outlet_help => 'Sells to guests.';

  @override
  String get mo_form_kind_ck_help =>
      'Produces and supplies other outlets. It does not sell over the POS.';

  @override
  String get mo_form_ownership => 'Ownership';

  @override
  String get mo_form_own_company_help =>
      'Owned by the company. Its sales and books are part of the company\'s.';

  @override
  String get mo_form_own_franchise_help =>
      'Run by a franchisee under an agreement. It keeps its own books and cannot open head office.';

  @override
  String get mo_form_active => 'Active';

  @override
  String get mo_form_active_help => 'Inactive outlets stop taking orders.';

  @override
  String get mo_form_err_name => 'Enter a name';

  @override
  String get mo_form_err_code => '2 to 10 letters, digits or dashes';

  @override
  String get mo_form_err_prefix => '1 to 8 capital letters or digits';

  @override
  String get mo_form_err_gstin =>
      'GSTIN must be 15 characters, for example 33AAAAA0000A1Z5';

  @override
  String get mo_form_err_state => 'Two digits';

  @override
  String get mo_form_err_franchisee => 'Enter the franchisee\'s name';

  @override
  String get mo_form_err_percent => 'Enter a valid percentage';

  @override
  String get mo_form_err_date => 'Use the date format YYYY-MM-DD';

  @override
  String get mo_wiz_title => 'New outlet';

  @override
  String mo_wiz_step_of(int step, int total, String label) {
    return 'Step $step of $total: $label';
  }

  @override
  String get mo_wiz_step_details => 'Details';

  @override
  String get mo_wiz_step_type => 'Type and ownership';

  @override
  String get mo_wiz_step_franchise => 'Franchise terms';

  @override
  String get mo_wiz_step_copy => 'Copy setup';

  @override
  String get mo_wiz_step_review => 'Review';

  @override
  String get mo_wiz_back => 'Back';

  @override
  String get mo_wiz_next => 'Next';

  @override
  String get mo_wiz_create => 'Create outlet';

  @override
  String get mo_wiz_copy_intro =>
      'Start from an existing outlet\'s setup. Devices, users, stock, orders and journals are never copied.';

  @override
  String get mo_wiz_copy_from => 'Copy setup from';

  @override
  String get mo_wiz_copy_none => 'Don\'t copy anything';

  @override
  String get mo_wiz_copy_never =>
      'Choose what to copy. You can change everything afterwards.';

  @override
  String mo_wiz_review_copy(String outlet, int count) {
    return 'From $outlet: $count parts';
  }

  @override
  String mo_wiz_copied(String parts) {
    return 'Copied: $parts';
  }

  @override
  String get mo_part_settings => 'Settings';

  @override
  String get mo_part_tax => 'Tax';

  @override
  String get mo_part_floor => 'Floor (areas and tables)';

  @override
  String get mo_part_printers => 'Printers and routing';

  @override
  String get mo_part_stock_locations => 'Stock locations';

  @override
  String get mo_part_menu => 'Menu prices and availability';

  @override
  String get mo_part_price_rules => 'Price rules';

  @override
  String get mo_part_hr_config => 'HR settings';

  @override
  String get mo_part_stations => 'Stations';

  @override
  String get mo_part_shift_templates => 'Shift templates';

  @override
  String mo_edit_title(String name) {
    return 'Edit $name';
  }

  @override
  String get mo_err_generic => 'Something went wrong. Try again.';

  @override
  String get mo_err_network =>
      'Couldn\'t reach the server. Check your connection.';

  @override
  String get mo_err_forbidden => 'You can\'t do that.';

  @override
  String get mo_err_franchise_scope =>
      'Signed in at a franchise outlet, you can only work on that outlet.';

  @override
  String get mo_err_outlet_scope => 'You can\'t see one of these outlets.';

  @override
  String get mo_err_ownership_locked =>
      'Ownership can\'t change once the outlet has journal entries.';

  @override
  String get mo_err_prefix_taken =>
      'Another outlet already uses this invoice prefix.';

  @override
  String get mo_err_gstin_invalid => 'That GSTIN isn\'t valid.';

  @override
  String get mo_err_franchise_terms =>
      'Franchise terms are required for a franchise outlet.';

  @override
  String get mo_err_approval_forbidden =>
      'You can\'t decide this request at that outlet.';

  @override
  String get mo_err_approval_not_pending =>
      'This request has already been decided.';

  @override
  String get mo_err_approval_not_found => 'This request no longer exists.';

  @override
  String mo_wiz_copied_floor(int areas, int tables) {
    return '$areas areas, $tables tables';
  }

  @override
  String get mo_err_bad_input =>
      'Check the dates, percentages and state code, then try again.';

  @override
  String get mo_op_tab => 'Outlet prices';

  @override
  String get mo_op_title => 'Outlet prices';

  @override
  String get mo_op_breadcrumb => 'Menu';

  @override
  String get mo_op_adjust => 'Adjust prices';

  @override
  String get mo_op_search => 'Search';

  @override
  String get mo_op_search_hint => 'Product name';

  @override
  String get mo_op_category => 'Category';

  @override
  String get mo_op_category_all => 'All categories';

  @override
  String get mo_op_col_product => 'Product';

  @override
  String get mo_op_combos => 'Combos';

  @override
  String get mo_op_variants => 'Show sizes';

  @override
  String mo_op_base(String price) {
    return 'Base $price';
  }

  @override
  String get mo_op_is86 => '86\'d at this outlet';

  @override
  String get mo_op_listed => 'Listed. Tap to hide it at this outlet.';

  @override
  String get mo_op_not_listed => 'Not listed. Tap to list it.';

  @override
  String get mo_op_apply_edit => 'Apply';

  @override
  String get mo_op_invalid_price => 'Enter a price';

  @override
  String mo_op_pending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pending changes',
      one: '1 pending change',
    );
    return '$_temp0';
  }

  @override
  String get mo_op_discard => 'Discard';

  @override
  String mo_op_saved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Saved $count changes',
      one: 'Saved 1 change',
    );
    return '$_temp0';
  }

  @override
  String mo_op_adjusted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Adjusted $count prices',
      one: 'Adjusted 1 price',
    );
    return '$_temp0';
  }

  @override
  String get mo_op_empty_title => 'Nothing to price yet';

  @override
  String get mo_op_empty_message => 'Add products to the menu first.';

  @override
  String get mo_op_no_match => 'No product matches';

  @override
  String get mo_op_pick_outlet => 'Outlet';

  @override
  String get mo_adj_title => 'Adjust prices';

  @override
  String get mo_adj_subtitle =>
      'Change prices for one outlet. Percent changes start from the base price.';

  @override
  String get mo_adj_outlet => 'Outlet';

  @override
  String get mo_adj_categories => 'Categories';

  @override
  String get mo_adj_mode_percent => 'Change by percent';

  @override
  String get mo_adj_mode_clear => 'Back to base prices';

  @override
  String get mo_adj_percent => 'Percent';

  @override
  String get mo_adj_percent_help => 'For example 10 for +10%, or -5 to reduce';

  @override
  String get mo_adj_rounding => 'Round to';

  @override
  String get mo_adj_round_none => 'No rounding';

  @override
  String get mo_adj_round_1 => 'Nearest ₹1';

  @override
  String get mo_adj_round_5 => 'Nearest ₹5';

  @override
  String get mo_adj_round_10 => 'Nearest ₹10';

  @override
  String get mo_adj_preview => 'Preview';

  @override
  String mo_adj_preview_title(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count prices will change',
      one: '1 price will change',
    );
    return '$_temp0';
  }

  @override
  String get mo_adj_preview_empty => 'Nothing would change.';

  @override
  String get mo_adj_apply => 'Apply';

  @override
  String get mo_adj_to_base => 'Base';

  @override
  String get mo_adj_err_percent => 'Enter a percentage between -100 and 1000';

  @override
  String get mo_adj_err_categories => 'Pick at least one category';

  @override
  String get mo_ho_title => 'Head office';

  @override
  String get mo_ho_breadcrumb => 'All outlets';

  @override
  String get mo_ho_refresh => 'Refresh';

  @override
  String get mo_ho_export => 'Export to Excel';

  @override
  String mo_ho_export_done(String filename) {
    return 'Saved $filename';
  }

  @override
  String get mo_ho_no_access => 'You don\'t have access to head office.';

  @override
  String get mo_ho_period_today => 'Today';

  @override
  String get mo_ho_period_yesterday => 'Yesterday';

  @override
  String get mo_ho_period_week => 'This week';

  @override
  String get mo_ho_period_month => 'This month';

  @override
  String get mo_ho_period_custom => 'Custom';

  @override
  String get mo_ho_custom_from => 'From';

  @override
  String get mo_ho_custom_to => 'To';

  @override
  String get mo_ho_custom_apply => 'Apply';

  @override
  String get mo_ho_custom_invalid => 'Use the date format YYYY-MM-DD';

  @override
  String get mo_ho_custom_order => 'The start date is after the end date';

  @override
  String get mo_ho_outlets_all => 'All outlets';

  @override
  String get mo_ho_kpi_net => 'Net sales';

  @override
  String get mo_ho_kpi_orders => 'Orders';

  @override
  String get mo_ho_kpi_covers => 'Covers';

  @override
  String get mo_ho_kpi_per_cover => 'Per cover';

  @override
  String get mo_ho_kpi_voids => 'Voids';

  @override
  String get mo_ho_kpi_labour => 'Labour %';

  @override
  String get mo_ho_kpi_vs_prev => 'vs previous period';

  @override
  String get mo_ho_table_title => 'Outlets compared';

  @override
  String get mo_ho_table_empty => 'No sales in this period';

  @override
  String get mo_ho_col_outlet => 'Outlet';

  @override
  String get mo_ho_col_net => 'Net sales';

  @override
  String get mo_ho_col_change => 'Change';

  @override
  String get mo_ho_col_orders => 'Orders';

  @override
  String get mo_ho_col_covers => 'Covers';

  @override
  String get mo_ho_col_per_cover => 'Per cover';

  @override
  String get mo_ho_col_voids => 'Voids';

  @override
  String get mo_ho_col_split => 'Food / liquor';

  @override
  String get mo_ho_col_labour => 'Labour';

  @override
  String mo_ho_split_value(int food, int liquor) {
    return '$food% food · $liquor% liquor';
  }

  @override
  String get mo_ho_hours_title => 'Sales by hour';

  @override
  String get mo_ho_hours_empty => 'No sales by hour yet';

  @override
  String get mo_ho_top_title => 'Top products';

  @override
  String get mo_ho_top_empty => 'No sales in this period';

  @override
  String mo_ho_top_qty_revenue(String qty, String revenue) {
    return '$qty sold · $revenue';
  }

  @override
  String get mo_ho_dayclose_title => 'Day close';

  @override
  String get mo_ho_dayclose_empty => 'No outlets';

  @override
  String mo_ho_dayclose_variance(String amount) {
    return 'Cash variance $amount';
  }

  @override
  String get mo_ho_day_locked => 'Day closed';

  @override
  String get mo_ho_day_open => 'Open';

  @override
  String get mo_ho_day_not_started => 'Not started';

  @override
  String get mo_ho_alerts_title => 'Alerts';

  @override
  String get mo_ho_alerts_empty => 'No alerts';

  @override
  String get mo_ho_appr_title => 'Approvals from every outlet';

  @override
  String get mo_ho_appr_empty => 'Nothing is waiting for approval';

  @override
  String get mo_ho_appr_approve => 'Approve';

  @override
  String get mo_ho_appr_decline => 'Decline';

  @override
  String mo_ho_appr_approved(String outlet) {
    return 'Approved at $outlet';
  }

  @override
  String mo_ho_appr_declined(String outlet) {
    return 'Declined at $outlet';
  }

  @override
  String mo_ho_appr_requested_by(String name) {
    return 'Requested by $name';
  }

  @override
  String get mo_ho_appr_view_only =>
      'You can see this request but not decide it.';

  @override
  String get mo_ho_appr_type_void => 'Void';

  @override
  String get mo_ho_appr_type_discount => 'Discount';

  @override
  String get mo_ho_appr_type_refund => 'Refund';

  @override
  String get mo_ho_appr_type_no_sale => 'No sale';

  @override
  String get mo_picker_ho_title => 'All outlets (head office)';

  @override
  String get mo_picker_ho_subtitle =>
      'Consolidated sales, approvals and alerts for every outlet you manage';

  @override
  String mo_live_open(int tables) {
    return 'Open · $tables tables occupied';
  }

  @override
  String get mo_live_closed => 'Day closed';

  @override
  String get mo_live_not_started => 'Day not started';

  @override
  String get mo_switch_tooltip => 'Switch outlet';

  @override
  String get mo_switch_all_outlets => 'All outlets';

  @override
  String get mo_switch_outlet => 'Outlet';

  @override
  String get mo_switch_done => 'Switched outlet';

  @override
  String get mo_switch_failed => 'Couldn\'t switch outlet.';

  @override
  String get mo_dash_all => 'All';

  @override
  String get mo_dash_all_today => 'Today, all outlets';

  @override
  String mo_dash_all_line(int orders, int covers, String change) {
    return '$orders orders · $covers covers · $change vs yesterday';
  }

  @override
  String mo_dash_all_approvals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count approvals are waiting',
      one: '1 approval is waiting',
    );
    return '$_temp0';
  }

  @override
  String get mo_dash_open_ho => 'Open head office';

  @override
  String get sup_title => 'Supply';

  @override
  String get sup_breadcrumb => 'Menu & stock';

  @override
  String get sup_no_access => 'You can’t see supply on this device.';

  @override
  String get sup_tab_requests => 'Requests';

  @override
  String get sup_tab_incoming => 'Incoming';

  @override
  String get sup_tab_board => 'Dispatch board';

  @override
  String get sup_tab_production => 'Production';

  @override
  String get sup_requests_hint =>
      'What this outlet has asked other outlets for.';

  @override
  String get sup_new_request => 'New request';

  @override
  String get sup_requests_empty => 'No requests yet';

  @override
  String get sup_requests_empty_hint =>
      'Raise a request to the central kitchen to restock.';

  @override
  String get sup_view => 'View';

  @override
  String get sup_edit => 'Edit';

  @override
  String get sup_submit => 'Submit';

  @override
  String get sup_save_draft => 'Save draft';

  @override
  String get sup_save => 'Save';

  @override
  String get sup_cancel => 'Cancel';

  @override
  String get sup_close => 'Close';

  @override
  String get sup_cancel_request => 'Cancel request';

  @override
  String sup_cancel_request_title(String number) {
    return 'Cancel $number?';
  }

  @override
  String get sup_cancel_request_message =>
      'The supplier will no longer see this request.';

  @override
  String get sup_cancel_request_confirm => 'Yes, cancel it';

  @override
  String get sup_franchise_badge => 'Franchise';

  @override
  String get sup_status_draft => 'Draft';

  @override
  String get sup_status_submitted => 'Submitted';

  @override
  String get sup_status_accepted => 'Accepted';

  @override
  String get sup_status_dispatched => 'On the way';

  @override
  String get sup_status_received => 'Received';

  @override
  String get sup_status_rejected => 'Rejected';

  @override
  String get sup_status_cancelled => 'Cancelled';

  @override
  String get sup_needed_by => 'Needed by';

  @override
  String sup_needed_by_on(String date) {
    return 'Needed by $date';
  }

  @override
  String sup_items_count(int count) {
    return 'Items: $count';
  }

  @override
  String sup_invoice_no(String number) {
    return 'Invoice $number';
  }

  @override
  String sup_rejected_reason(String reason) {
    return 'Rejected: $reason';
  }

  @override
  String sup_toast_submitted(String number) {
    return '$number submitted';
  }

  @override
  String sup_toast_draft_saved(String number) {
    return '$number saved as a draft';
  }

  @override
  String sup_toast_cancelled(String number) {
    return '$number cancelled';
  }

  @override
  String sup_toast_received(String number) {
    return '$number received';
  }

  @override
  String sup_toast_accepted(String number) {
    return '$number accepted';
  }

  @override
  String sup_toast_rejected(String number) {
    return '$number rejected';
  }

  @override
  String sup_toast_dispatched(String number) {
    return '$number dispatched';
  }

  @override
  String sup_toast_batch(String number, String qty, String cost) {
    return '$number recorded: $qty made for $cost';
  }

  @override
  String get sup_new_title => 'New request';

  @override
  String get sup_edit_title => 'Edit request';

  @override
  String get sup_supplier => 'Supplier';

  @override
  String get sup_receiving_location => 'Receiving location';

  @override
  String get sup_date_hint => 'YYYY-MM-DD';

  @override
  String get sup_lines => 'Items';

  @override
  String get sup_suggest_par => 'Suggest from par';

  @override
  String get sup_suggest_none => 'Nothing is below par.';

  @override
  String sup_item_n(int n) {
    return 'Item $n';
  }

  @override
  String sup_qty_label(String unit) {
    return 'Quantity ($unit)';
  }

  @override
  String get sup_remove_line => 'Remove item';

  @override
  String get sup_add_item => 'Add item';

  @override
  String get sup_note_optional => 'Note (optional)';

  @override
  String get sup_note => 'Note';

  @override
  String get sup_detail_title => 'Request';

  @override
  String get sup_from => 'From';

  @override
  String get sup_to => 'To';

  @override
  String get sup_col_requested => 'Requested';

  @override
  String get sup_col_approved => 'Approved';

  @override
  String get sup_col_dispatched => 'Dispatched';

  @override
  String get sup_col_received => 'Received';

  @override
  String get sup_supply_invoice => 'Supply invoice';

  @override
  String get sup_subtotal => 'Subtotal';

  @override
  String get sup_cgst => 'CGST';

  @override
  String get sup_sgst => 'SGST';

  @override
  String get sup_igst => 'IGST';

  @override
  String get sup_total => 'Total';

  @override
  String get sup_receive => 'Receive';

  @override
  String sup_receive_title(String number) {
    return 'Receive $number';
  }

  @override
  String get sup_receive_hint =>
      'Count what arrived. A short line needs a reason.';

  @override
  String get sup_receive_franchise_hint =>
      'Count what arrived. You are billed for the quantity you receive.';

  @override
  String get sup_confirm_receipt => 'Confirm receipt';

  @override
  String sup_sent_qty(String qty) {
    return 'Sent: $qty';
  }

  @override
  String sup_received_qty(String unit) {
    return 'Received ($unit)';
  }

  @override
  String get sup_short_reason => 'Reason for the shortage';

  @override
  String get sup_reason_damaged => 'Damaged';

  @override
  String get sup_reason_short_shipped => 'Short shipped';

  @override
  String get sup_reason_expired => 'Expired';

  @override
  String get sup_reason_other => 'Other';

  @override
  String get sup_incoming_hint =>
      'Requests other outlets have sent to this outlet.';

  @override
  String get sup_filter_action => 'Needs action';

  @override
  String get sup_filter_on_the_way => 'On the way';

  @override
  String get sup_filter_done => 'Done';

  @override
  String get sup_filter_all => 'All';

  @override
  String get sup_incoming_empty => 'Nothing waiting';

  @override
  String get sup_incoming_empty_hint =>
      'New requests from other outlets show up here.';

  @override
  String get sup_accept => 'Accept';

  @override
  String sup_accept_title(String number) {
    return 'Accept $number';
  }

  @override
  String sup_accept_hint(String name) {
    return 'Trim any quantity you can’t send. The rest isn’t back-ordered. Requested by $name.';
  }

  @override
  String sup_requested_qty(String qty) {
    return 'Requested: $qty';
  }

  @override
  String sup_approved_qty(String qty) {
    return 'Approved: $qty';
  }

  @override
  String sup_approve_qty(String unit) {
    return 'Approve ($unit)';
  }

  @override
  String sup_on_hand_qty(String qty) {
    return 'On hand: $qty';
  }

  @override
  String get sup_reject => 'Reject';

  @override
  String sup_reject_title(String number) {
    return 'Reject $number';
  }

  @override
  String get sup_reject_reason => 'Reason';

  @override
  String get sup_dispatch => 'Dispatch';

  @override
  String sup_dispatch_title(String number) {
    return 'Dispatch $number';
  }

  @override
  String sup_dispatch_hint(String name) {
    return 'Sending to $name. One request is one dispatch; what you don’t send isn’t back-ordered.';
  }

  @override
  String get sup_dispatch_from => 'Dispatch from';

  @override
  String sup_dispatch_qty(String unit) {
    return 'Send ($unit)';
  }

  @override
  String get sup_board_hint =>
      'Open requests by needed-by date, with what to pick for all of them.';

  @override
  String get sup_board_all_open => 'All open';

  @override
  String get sup_board_today => 'Today';

  @override
  String get sup_board_tomorrow => 'Tomorrow';

  @override
  String get sup_board_empty => 'No open requests';

  @override
  String get sup_board_empty_hint =>
      'Submitted and accepted requests appear here.';

  @override
  String get sup_pick_list => 'Pick list';

  @override
  String sup_pick_requests(int count) {
    return 'Requests: $count';
  }

  @override
  String sup_pick_short_by(String qty) {
    return 'Short by $qty';
  }

  @override
  String get sup_production_hint =>
      'Make prepared items from recipes. A batch costs what its inputs cost.';

  @override
  String get sup_recipe_new => 'New recipe';

  @override
  String get sup_batch_record => 'Record batch';

  @override
  String get sup_recipes => 'Recipes';

  @override
  String get sup_recipes_empty => 'No recipes yet';

  @override
  String get sup_recipes_empty_hint =>
      'Add a recipe to make a prepared item such as gravy base.';

  @override
  String sup_recipe_makes(String qty, int count) {
    return 'Makes $qty from $count inputs';
  }

  @override
  String get sup_recipe_make => 'Make a batch';

  @override
  String get sup_batches => 'Batches';

  @override
  String get sup_batches_empty => 'No batches yet';

  @override
  String sup_batch_cost_line(String cost) {
    return 'Cost $cost';
  }

  @override
  String sup_cost_per(String amount, String unit) {
    return '$amount / $unit';
  }

  @override
  String get sup_recipe_new_title => 'New recipe';

  @override
  String get sup_recipe_edit_title => 'Edit recipe';

  @override
  String get sup_recipe_output => 'Makes (stock item)';

  @override
  String sup_recipe_output_qty(String unit) {
    return 'Quantity made per batch ($unit)';
  }

  @override
  String get sup_recipe_inputs => 'Inputs per batch';

  @override
  String get sup_recipe_remove => 'Remove recipe';

  @override
  String get sup_recipe_remove_title => 'Remove this recipe?';

  @override
  String get sup_recipe_remove_message =>
      'It stops being offered for new batches. Past batches stay.';

  @override
  String get sup_recipe_remove_confirm => 'Remove';

  @override
  String get sup_toast_recipe_saved => 'Recipe saved';

  @override
  String get sup_batch_title => 'Record batch';

  @override
  String get sup_batch_recipe => 'Recipe';

  @override
  String get sup_batch_location => 'Make in';

  @override
  String get sup_batch_multiplier => 'Batches';

  @override
  String get sup_batch_inputs => 'Inputs used';

  @override
  String get sup_batch_output => 'Output';

  @override
  String get sup_batch_total_cost => 'Total cost';

  @override
  String get sup_batch_unit_cost => 'Cost per unit';

  @override
  String get sup_err_generic => 'Something went wrong. Please try again.';

  @override
  String get sup_err_network =>
      'Couldn’t reach the server. Check your connection.';

  @override
  String get sup_err_forbidden => 'You don’t have permission to do that.';

  @override
  String get sup_err_insufficient_stock => 'There isn’t enough stock for this.';

  @override
  String get sup_err_short_reason => 'Give a reason for each short line.';

  @override
  String get sup_err_over_dispatched => 'You can’t receive more than was sent.';

  @override
  String get sup_err_over_approved => 'That is more than was approved.';

  @override
  String get sup_err_over_requested => 'That is more than was requested.';

  @override
  String get sup_err_supplier_invalid => 'That outlet can’t supply you.';

  @override
  String get sup_err_location_invalid =>
      'That location doesn’t belong to the right outlet.';

  @override
  String get sup_err_liquor => 'Liquor can’t be moved to that outlet.';

  @override
  String get sup_err_production_liquor => 'Liquor can’t be a production input.';

  @override
  String get sup_err_invalid_status =>
      'This has changed since you opened it. Refresh and try again.';

  @override
  String get sup_err_recipe_exists => 'This item already has a recipe.';

  @override
  String get sup_err_franchise_scope =>
      'Signed in at a franchise outlet, you can only work on that outlet.';

  @override
  String sup_err_days_not_closed(String dates) {
    return 'These days aren’t closed yet: $dates. Lock them in Day close, then issue again.';
  }

  @override
  String get sup_err_statement_exists =>
      'A statement for this month already exists.';

  @override
  String get sup_err_amount_over_due => 'That is more than is due.';

  @override
  String get sup_err_indent_forbidden =>
      'That request belongs to the other outlet.';

  @override
  String get sup_err_nothing_to_dispatch =>
      'There is nothing to send. Set a quantity above zero on at least one line.';

  @override
  String get sup_err_statement_state =>
      'This statement can’t be changed in its current state.';

  @override
  String get sup_err_nothing_to_bill =>
      'There is nothing to bill for this month.';

  @override
  String get sup_err_statement_has_receipts =>
      'This statement has receipts and can’t be voided.';

  @override
  String get sup_err_receipt_target =>
      'That receipt can’t be matched to a statement or supply invoice.';

  @override
  String get sup_err_date => 'Enter a date as YYYY-MM-DD';

  @override
  String get sup_err_number => 'Enter a valid number';

  @override
  String get sup_err_duplicate_item => 'Each item can appear only once.';

  @override
  String get sup_err_line_incomplete =>
      'Pick an item and a quantity above zero for each line.';

  @override
  String get sup_err_no_lines => 'Add at least one item.';

  @override
  String get sup_err_no_inputs => 'Add at least one input.';

  @override
  String get sup_err_pick_supplier => 'Pick a supplier.';

  @override
  String get sup_err_pick_location => 'Pick a location.';

  @override
  String get sup_err_pick_reason => 'Choose a reason for the short line';

  @override
  String get sup_err_pick_output => 'Pick the item this recipe makes.';

  @override
  String get sup_err_output_qty => 'Enter how much one batch makes.';

  @override
  String get sup_err_multiplier => 'Enter how many batches.';

  @override
  String get sup_err_reason_required => 'Enter a reason.';

  @override
  String get sup_err_nothing_to_send =>
      'Enter a quantity to send for at least one item.';

  @override
  String get sup_fr_title => 'Franchise';

  @override
  String get sup_fr_breadcrumb => 'People & money';

  @override
  String get sup_fr_no_access =>
      'You can’t see franchise statements on this device.';

  @override
  String get sup_fr_tab_statements => 'Statements';

  @override
  String get sup_fr_tab_account => 'Statement of account';

  @override
  String get sup_fr_new_statement => 'New statement';

  @override
  String get sup_fr_statements_hint =>
      'Monthly royalty statements, one per franchise outlet.';

  @override
  String get sup_fr_outlet => 'Outlet';

  @override
  String get sup_fr_all_outlets => 'All outlets';

  @override
  String get sup_fr_status => 'Status';

  @override
  String get sup_fr_all_statuses => 'All statuses';

  @override
  String get sup_fr_status_draft => 'Draft';

  @override
  String get sup_fr_status_issued => 'Issued';

  @override
  String get sup_fr_status_paid => 'Paid';

  @override
  String get sup_fr_status_void => 'Void';

  @override
  String get sup_fr_statements_empty => 'No statements';

  @override
  String get sup_fr_statements_empty_hint => 'Create one for a finished month.';

  @override
  String sup_fr_row_net(String amount) {
    return 'Net sales $amount';
  }

  @override
  String sup_fr_row_total(String amount) {
    return 'Total $amount';
  }

  @override
  String sup_fr_row_paid(String amount) {
    return 'Paid $amount';
  }

  @override
  String get sup_fr_new_title => 'New royalty statement';

  @override
  String get sup_fr_new_hint =>
      'Pick the outlet and month, then preview before creating the draft.';

  @override
  String get sup_fr_month => 'Month';

  @override
  String get sup_fr_preview => 'Preview';

  @override
  String get sup_fr_create_draft => 'Create draft';

  @override
  String sup_fr_unlocked_warning(int count, String dates) {
    return '$count days of this month aren’t closed yet ($dates). You can create the draft, but it can’t be issued until they are locked.';
  }

  @override
  String get sup_fr_net_sales => 'Net sales';

  @override
  String sup_fr_royalty(String percent) {
    return 'Royalty ($percent%)';
  }

  @override
  String sup_fr_marketing(String percent) {
    return 'Marketing fee ($percent%)';
  }

  @override
  String get sup_fr_taxable => 'Taxable value';

  @override
  String sup_fr_cgst(String percent) {
    return 'CGST ($percent%)';
  }

  @override
  String sup_fr_sgst(String percent) {
    return 'SGST ($percent%)';
  }

  @override
  String sup_fr_igst(String percent) {
    return 'IGST ($percent%)';
  }

  @override
  String get sup_fr_supply_invoices => 'Supply invoices';

  @override
  String get sup_fr_invoice_open => 'Open';

  @override
  String get sup_fr_invoice_paid => 'Paid';

  @override
  String sup_fr_toast_draft(String number) {
    return '$number created as a draft';
  }

  @override
  String get sup_fr_statement => 'Statement';

  @override
  String get sup_fr_period => 'Period';

  @override
  String get sup_fr_paid => 'Paid';

  @override
  String get sup_fr_due => 'Due';

  @override
  String get sup_fr_receipts => 'Receipts';

  @override
  String get sup_fr_issue => 'Issue';

  @override
  String get sup_fr_record_receipt => 'Record receipt';

  @override
  String get sup_fr_void => 'Void';

  @override
  String get sup_fr_pdf => 'PDF';

  @override
  String sup_fr_void_title(String number) {
    return 'Void $number?';
  }

  @override
  String get sup_fr_void_message =>
      'The entries it posted are reversed. Only a statement with no receipts can be voided.';

  @override
  String get sup_fr_void_confirm => 'Void statement';

  @override
  String sup_fr_toast_issued(String number) {
    return '$number issued';
  }

  @override
  String sup_fr_toast_voided(String number) {
    return '$number voided';
  }

  @override
  String get sup_fr_toast_receipt => 'Receipt recorded';

  @override
  String sup_fr_toast_pdf(String filename) {
    return 'Saved $filename';
  }

  @override
  String get sup_fr_receipt_title => 'Record receipt';

  @override
  String sup_fr_receipt_for(String number, String due) {
    return 'Against $number, $due due';
  }

  @override
  String get sup_fr_receipt_on_account =>
      'On account, not against one statement';

  @override
  String get sup_fr_amount => 'Amount';

  @override
  String get sup_fr_method => 'Method';

  @override
  String get sup_fr_method_bank => 'Bank';

  @override
  String get sup_fr_method_cash => 'Cash';

  @override
  String get sup_fr_method_upi => 'UPI';

  @override
  String get sup_fr_receipt_date => 'Date';

  @override
  String get sup_fr_reference => 'Reference (optional)';

  @override
  String get sup_fr_receipt_save => 'Save receipt';

  @override
  String get sup_fr_err_amount => 'Enter an amount above zero.';

  @override
  String get sup_fr_account_hint =>
      'Supply invoices, royalty statements and receipts with a running balance.';

  @override
  String get sup_fr_account_empty => 'Nothing billed yet';

  @override
  String get sup_fr_balance => 'Balance due';

  @override
  String get sup_fr_kind_supply => 'Supply invoice';

  @override
  String get sup_fr_kind_statement => 'Royalty statement';

  @override
  String get sup_fr_kind_receipt => 'Receipt';

  @override
  String sup_fr_row_balance(String amount) {
    return 'Balance $amount';
  }

  @override
  String get sup_fr_no_outlets => 'No franchise outlets';

  @override
  String get sup_fr_no_outlets_hint =>
      'Franchise outlets appear here once they are set up.';

  @override
  String get sup_book_label => 'Book';

  @override
  String get sup_book_company => 'Company book';

  @override
  String get ord_food_veg => 'Vegetarian';

  @override
  String get ord_food_non_veg => 'Non-vegetarian';

  @override
  String get ord_food_egg => 'Contains egg';

  @override
  String get ord_add => 'Add';

  @override
  String ord_add_for(String amount) {
    return 'Add · $amount';
  }

  @override
  String get ord_qty_less => 'Remove one';

  @override
  String get ord_qty_more => 'Add one more';

  @override
  String get ord_call_outlet => 'Call the restaurant';

  @override
  String get ord_cancel_title => 'Cancel this order?';

  @override
  String get ord_cancel_body =>
      'The restaurant has not accepted it yet, so you can cancel it now.';

  @override
  String get ord_cancel_button => 'Cancel order';

  @override
  String get ord_cancel_keep => 'Keep order';

  @override
  String get ord_cancel_confirm => 'Yes, cancel';

  @override
  String ord_cart_bar_items(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get ord_view_cart => 'View cart';

  @override
  String get ord_cart_title => 'Your order';

  @override
  String get ord_cart_empty => 'Your cart is empty.';

  @override
  String get ord_checkout => 'Checkout';

  @override
  String get ord_checkout_title => 'Checkout';

  @override
  String get ord_choose_size => 'Choose a size';

  @override
  String get ord_closed_title => 'We are closed right now';

  @override
  String ord_closed_opens_at(String time) {
    return 'Closed right now. Opens at $time';
  }

  @override
  String get ord_closed_paused =>
      'Ordering is paused for a short while. Please try again soon.';

  @override
  String get ord_open_now => 'Open now';

  @override
  String get ord_consent => 'Send me offers and updates on WhatsApp (optional)';

  @override
  String get ord_subtotal => 'Subtotal';

  @override
  String get ord_packaging => 'Packaging';

  @override
  String get ord_delivery_fee => 'Delivery fee';

  @override
  String get ord_free => 'Free';

  @override
  String get ord_tax => 'GST';

  @override
  String get ord_total => 'Total';

  @override
  String get ord_empty_title => 'The menu is not ready yet';

  @override
  String get ord_empty_body => 'Please check back in a little while.';

  @override
  String get ord_off_title => 'Online ordering is not available';

  @override
  String get ord_off_body => 'Please call the restaurant to place your order.';

  @override
  String get ord_retry => 'Try again';

  @override
  String get ord_err_generic => 'Something went wrong. Please try again.';

  @override
  String get ord_err_network =>
      'Could not reach the server. Check your connection and try again.';

  @override
  String get ord_err_name => 'Enter your name';

  @override
  String get ord_err_address => 'Enter your address';

  @override
  String get ord_err_verify_phone =>
      'Verify your phone number with the code we send on WhatsApp';

  @override
  String get ord_err_pincode_format => 'Enter a 6-digit pincode';

  @override
  String ord_err_pincode(String pincode) {
    return 'We don\'t deliver to $pincode yet';
  }

  @override
  String ord_err_min_order(String amount) {
    return 'Minimum order is $amount';
  }

  @override
  String get ord_err_delivery_off => 'Delivery is not available right now';

  @override
  String get ord_err_pickup_off => 'Pickup is not available right now';

  @override
  String get ord_err_quote_other =>
      'Your order cannot be placed right now. Please check it and try again.';

  @override
  String get ord_err_quote_failed => 'Could not work out the total.';

  @override
  String get ord_err_quote_invalid =>
      'Your order changed. Please check the total and try again.';

  @override
  String get ord_err_line_unavailable =>
      'No longer available. Remove it to continue.';

  @override
  String get ord_err_token_expired =>
      'Your phone check has expired. Please verify your number again.';

  @override
  String ord_fix_things(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fix $count things to continue',
      one: 'Fix 1 thing to continue',
    );
    return '$_temp0';
  }

  @override
  String get ord_field_name => 'Your name';

  @override
  String get ord_field_phone => 'Mobile number';

  @override
  String get ord_field_otp => '6-digit code';

  @override
  String get ord_field_line1 => 'Address line 1';

  @override
  String get ord_field_line2 => 'Address line 2 (optional)';

  @override
  String get ord_field_landmark => 'Landmark (optional)';

  @override
  String get ord_field_pincode => 'Pincode';

  @override
  String get ord_field_note => 'Note for the restaurant (optional)';

  @override
  String ord_from_price(String price) {
    return 'From $price';
  }

  @override
  String get ord_group_required => 'Required';

  @override
  String get ord_group_optional => 'Optional';

  @override
  String get ord_pick_one => 'Choose 1';

  @override
  String ord_pick_up_to(int max) {
    return 'Choose up to $max';
  }

  @override
  String ord_pick_range(int min, int max) {
    return 'Choose $min to $max';
  }

  @override
  String ord_in_cart(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count in your cart',
      one: '1 in your cart',
    );
    return '$_temp0';
  }

  @override
  String get ord_sold_out => 'Sold out';

  @override
  String ord_info_min_order(String amount) {
    return 'Minimum order $amount';
  }

  @override
  String ord_info_delivery_fee(String fee) {
    return 'Delivery $fee';
  }

  @override
  String ord_info_delivery_free_above(String fee, String above) {
    return 'Delivery $fee, free above $above';
  }

  @override
  String ord_info_minutes(int minutes) {
    return 'About $minutes min';
  }

  @override
  String get ord_mode_pickup => 'Pickup';

  @override
  String get ord_mode_delivery => 'Delivery';

  @override
  String ord_order_number(String number) {
    return 'Order $number';
  }

  @override
  String get ord_otp_send => 'Send code on WhatsApp';

  @override
  String ord_otp_sent(String phone) {
    return 'We sent a 6-digit code on WhatsApp to $phone.';
  }

  @override
  String get ord_otp_verify => 'Verify';

  @override
  String get ord_otp_verified => 'Phone number verified';

  @override
  String get ord_otp_resend => 'Resend code';

  @override
  String ord_otp_resend_in(int seconds) {
    return 'Resend in ${seconds}s';
  }

  @override
  String get ord_otp_code_format => 'Enter the 6-digit code';

  @override
  String get ord_otp_wrong => 'That code didn\'t work. Check it and try again.';

  @override
  String get ord_otp_expired => 'That code has expired. Ask for a new one.';

  @override
  String get ord_otp_rate_limited =>
      'Too many codes requested. Please wait a few minutes and try again.';

  @override
  String get ord_otp_send_failed =>
      'Could not send the code. Please try again.';

  @override
  String get ord_pay_pickup => 'Pay at pickup';

  @override
  String get ord_pay_cod => 'Cash on delivery';

  @override
  String get ord_pay_upi => 'UPI on delivery';

  @override
  String get ord_place => 'Place order';

  @override
  String ord_place_for(String amount) {
    return 'Place order · $amount';
  }

  @override
  String ord_ready_by(String time) {
    return 'Ready by $time';
  }

  @override
  String ord_scheduled_for(String time) {
    return 'Scheduled for $time';
  }

  @override
  String ord_rider(String name) {
    return 'Your rider: $name';
  }

  @override
  String get ord_section_summary => 'Your order';

  @override
  String get ord_section_contact => 'Your details';

  @override
  String get ord_section_address => 'Delivery address';

  @override
  String get ord_section_slot => 'When do you want it?';

  @override
  String get ord_section_payment => 'Payment';

  @override
  String get ord_section_note => 'Anything else?';

  @override
  String get ord_slot_asap => 'As soon as possible';

  @override
  String get ord_status_placed_title => 'Order placed';

  @override
  String get ord_status_placed_body =>
      'Waiting for the restaurant to accept your order.';

  @override
  String get ord_status_accepted_title => 'Order accepted';

  @override
  String get ord_status_accepted_body =>
      'The restaurant is preparing your food.';

  @override
  String get ord_status_ready_title => 'Ready for pickup';

  @override
  String get ord_status_ready_body =>
      'Your order is ready. Please come and collect it.';

  @override
  String get ord_status_ready_delivery_title => 'Packed and ready';

  @override
  String get ord_status_ready_delivery_body =>
      'Your order is packed and waiting for the rider.';

  @override
  String get ord_status_on_the_way_title => 'On the way';

  @override
  String get ord_status_on_the_way_body => 'Your order is out for delivery.';

  @override
  String get ord_status_delivered_title => 'Delivered';

  @override
  String get ord_status_delivered_body => 'Enjoy your meal!';

  @override
  String get ord_status_picked_up_title => 'Picked up';

  @override
  String get ord_status_picked_up_body => 'Enjoy your meal!';

  @override
  String get ord_status_cancelled_title => 'Order cancelled';

  @override
  String get ord_status_cancelled_body => 'This order was cancelled.';

  @override
  String get ord_step_placed => 'Placed';

  @override
  String get ord_step_accepted => 'Accepted';

  @override
  String get ord_step_ready => 'Ready';

  @override
  String get ord_step_on_the_way => 'On the way';

  @override
  String get ord_step_delivered => 'Delivered';

  @override
  String get ord_step_picked_up => 'Picked up';

  @override
  String get ord_your_order => 'Your order';

  @override
  String get ord_track_not_found_title => 'We could not find this order';

  @override
  String get ord_track_not_found_body => 'Check the link you were sent.';

  @override
  String get onl_accept => 'Accept';

  @override
  String get onl_reject => 'Reject';

  @override
  String get onl_cancel => 'Cancel';

  @override
  String get onl_close => 'Close';

  @override
  String get onl_save => 'Save';

  @override
  String get onl_discard => 'Discard';

  @override
  String get onl_copy => 'Copy';

  @override
  String get onl_copied => 'Copied.';

  @override
  String get onl_refresh => 'Refresh';

  @override
  String get onl_mute => 'Mute alarm';

  @override
  String get onl_unmute => 'Unmute alarm';

  @override
  String get onl_no_access => 'You can’t open this page on this device.';

  @override
  String onl_minutes_short(int minutes) {
    return '$minutes min';
  }

  @override
  String get onl_prep_minutes => 'Prep time (minutes)';

  @override
  String get onl_breadcrumb_sales => 'Sales';

  @override
  String get onl_breadcrumb_menu => 'Menu & stock';

  @override
  String get onl_breadcrumb_settings => 'Settings';

  @override
  String get onl_breadcrumb_accounting => 'People & money';

  @override
  String get onl_err_generic => 'Something went wrong. Try again.';

  @override
  String get onl_err_network =>
      'Couldn’t reach the server. Check your connection.';

  @override
  String get onl_err_forbidden => 'You don’t have permission to do this.';

  @override
  String get onl_err_needs_attention =>
      'Map every item to a product first, or reject the order.';

  @override
  String get onl_err_transition =>
      'The order is no longer in a state where this is possible. Refresh and look again.';

  @override
  String get onl_err_rider_required =>
      'Enter the rider’s name and phone for our own delivery.';

  @override
  String get onl_err_tender_required => 'Pick how the money was collected.';

  @override
  String get onl_err_menu_problems => 'Some items have problems.';

  @override
  String get onl_err_settlement_overlap =>
      'Another settlement of this channel already covers part of this period.';

  @override
  String get onl_err_secret_key =>
      'The server has no key to store secrets with, so the API key can’t be saved. Ask your administrator to set CHANNEL_SECRET_KEY.';

  @override
  String get onl_err_simulator_disabled =>
      'The simulator only works on a channel that uses the Mock provider.';

  @override
  String get onl_err_auto_accept_user =>
      'Pick the cashier who is recorded on auto-accepted orders.';

  @override
  String get onl_err_hours => 'Opening hours must look like 11:00 to 23:30.';

  @override
  String get onl_err_pincode => 'A pincode has 6 digits.';

  @override
  String get onl_err_channel_exists => 'This channel is already set up.';

  @override
  String get onl_err_field_not_for_channel =>
      'One of these settings does not apply to this channel.';

  @override
  String get onl_kind_swiggy => 'Swiggy';

  @override
  String get onl_kind_zomato => 'Zomato';

  @override
  String get onl_kind_own => 'Own ordering';

  @override
  String get onl_channel_pos => 'POS';

  @override
  String get onl_channel_qr => 'QR menu';

  @override
  String get onl_channel_kiosk => 'Kiosk';

  @override
  String get onl_channel_delivery => 'Delivery apps';

  @override
  String get onl_status_placed => 'New';

  @override
  String get onl_status_acknowledged => 'Accepted';

  @override
  String get onl_status_food_ready => 'Ready';

  @override
  String get onl_status_dispatched => 'Out for delivery';

  @override
  String get onl_status_completed => 'Completed';

  @override
  String get onl_status_cancelled => 'Cancelled';

  @override
  String get onl_reason_item_out_of_stock => 'Item out of stock';

  @override
  String get onl_reason_store_closed => 'Store closed';

  @override
  String get onl_reason_store_busy => 'Store too busy';

  @override
  String get onl_reason_rider_not_available => 'No rider available';

  @override
  String get onl_reason_out_of_delivery_radius => 'Out of delivery area';

  @override
  String get onl_reason_connectivity_issue => 'Connectivity issue';

  @override
  String get onl_reason_total_mismatch => 'Total doesn’t match';

  @override
  String get onl_reason_invalid_item => 'Item not on our menu';

  @override
  String get onl_reason_option_out_of_stock => 'Option out of stock';

  @override
  String get onl_reason_invalid_option => 'Option not on our menu';

  @override
  String get onl_reason_unspecified => 'Other';

  @override
  String get onl_reason_hint =>
      'Pick the reason. The platform or the customer is told.';

  @override
  String get onl_reason_note => 'Note (optional)';

  @override
  String get onl_unmatched_unknown_item => 'Not on our menu';

  @override
  String get onl_unmatched_unknown_option => 'Option not on our menu';

  @override
  String get onl_unmatched_not_on_channel => 'Not listed for this channel';

  @override
  String get onl_unmatched_liquor => 'Liquor is never sold online';

  @override
  String get onl_pay_prepaid => 'Paid on the platform';

  @override
  String get onl_pay_at_pickup => 'Pay at pickup';

  @override
  String get onl_pay_cod => 'Cash on delivery';

  @override
  String get onl_pay_upi => 'UPI on delivery';

  @override
  String get onl_round_none => 'No rounding';

  @override
  String get onl_round_1 => 'Nearest ₹1';

  @override
  String get onl_round_5 => 'Nearest ₹5';

  @override
  String get onl_round_10 => 'Nearest ₹10';

  @override
  String get onl_problem_no_image => 'No image';

  @override
  String get onl_problem_no_food_type => 'No food type';

  @override
  String get onl_problem_no_category => 'No category';

  @override
  String get onl_problem_liquor => 'Liquor';

  @override
  String get onl_food_veg => 'Veg';

  @override
  String get onl_food_non_veg => 'Non-veg';

  @override
  String get onl_food_egg => 'Egg';

  @override
  String get onl_food_none => 'Not set';

  @override
  String get onl_provider_urbanpiper => 'UrbanPiper';

  @override
  String get onl_provider_mock => 'Mock (test)';

  @override
  String get onl_delivered_partner => 'Platform rider';

  @override
  String get onl_delivered_self => 'Our own rider';

  @override
  String get onl_fulfilment_delivery => 'Delivery';

  @override
  String get onl_fulfilment_pickup => 'Pickup';

  @override
  String get onl_day_mon => 'Mon';

  @override
  String get onl_day_tue => 'Tue';

  @override
  String get onl_day_wed => 'Wed';

  @override
  String get onl_day_thu => 'Thu';

  @override
  String get onl_day_fri => 'Fri';

  @override
  String get onl_day_sat => 'Sat';

  @override
  String get onl_day_sun => 'Sun';

  @override
  String get onl_board_title => 'Online orders';

  @override
  String get onl_simulate_order => 'Simulate order';

  @override
  String get onl_col_new => 'New';

  @override
  String get onl_col_preparing => 'Preparing';

  @override
  String get onl_col_ready => 'Ready';

  @override
  String get onl_col_out => 'Out';

  @override
  String get onl_col_done => 'Done today';

  @override
  String get onl_col_empty => 'Nothing here';

  @override
  String get onl_needs_attention => 'Needs attention';

  @override
  String onl_items_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get onl_mark_ready => 'Food ready';

  @override
  String get onl_dispatch => 'Dispatch';

  @override
  String get onl_handed_over => 'Handed over';

  @override
  String get onl_complete => 'Complete';

  @override
  String get onl_cancel_order => 'Cancel order';

  @override
  String get onl_map_item => 'Map item';

  @override
  String onl_toast_accepted(String number) {
    return '$number accepted. The kitchen has the ticket.';
  }

  @override
  String onl_toast_rejected(String number) {
    return '$number rejected.';
  }

  @override
  String onl_toast_cancelled(String number) {
    return '$number cancelled.';
  }

  @override
  String onl_toast_ready(String number) {
    return '$number marked ready.';
  }

  @override
  String onl_toast_dispatched(String number) {
    return '$number is out for delivery.';
  }

  @override
  String onl_toast_completed(String number) {
    return '$number completed.';
  }

  @override
  String get onl_toast_mapped => 'Item mapped.';

  @override
  String get onl_toast_simulated => 'Test order sent.';

  @override
  String get onl_accept_title => 'Accept order';

  @override
  String get onl_accept_hint =>
      'The kitchen gets the ticket now. The platform is told how long it will take.';

  @override
  String get onl_accept_minutes_error =>
      'Enter a whole number of minutes from 1 to 240.';

  @override
  String onl_reject_title(String number) {
    return 'Reject $number';
  }

  @override
  String onl_cancel_title(String number) {
    return 'Cancel $number';
  }

  @override
  String get onl_dispatch_title => 'Dispatch order';

  @override
  String get onl_dispatch_hint_self => 'Enter the rider who takes this order.';

  @override
  String get onl_dispatch_hint_partner =>
      'Confirm the platform’s rider has picked the order up.';

  @override
  String get onl_rider_name => 'Rider name';

  @override
  String get onl_rider_phone => 'Rider phone';

  @override
  String get onl_complete_title => 'Complete order';

  @override
  String get onl_complete_hint => 'How was the money collected?';

  @override
  String get onl_tender_cash => 'Cash';

  @override
  String get onl_tender_upi => 'UPI';

  @override
  String get onl_map_title => 'Map item';

  @override
  String onl_map_hint(String name) {
    return 'Which of our products is “$name”?';
  }

  @override
  String get onl_map_search => 'Search products';

  @override
  String get onl_map_variant => 'Variant';

  @override
  String get onl_map_confirm => 'Map';

  @override
  String get onl_sim_title => 'Simulate a platform order';

  @override
  String get onl_sim_hint =>
      'Sends a test order as if the platform had. Works on channels that use the Mock provider.';

  @override
  String get onl_sim_channel => 'Channel';

  @override
  String get onl_sim_delivered_by => 'Delivered by';

  @override
  String get onl_sim_instructions => 'Instructions';

  @override
  String get onl_sim_unknown_item => 'Include an item that is not on our menu';

  @override
  String get onl_sim_send => 'Send test order';

  @override
  String get onl_sim_rider => 'Platform: rider picked up';

  @override
  String get onl_sim_rider_name => 'Test rider';

  @override
  String get onl_sim_completed => 'Platform: completed';

  @override
  String get onl_sim_customer_cancel => 'Platform: customer cancelled';

  @override
  String get onl_drawer_items => 'Items';

  @override
  String get onl_drawer_totals => 'Totals';

  @override
  String get onl_drawer_customer => 'Customer and delivery';

  @override
  String get onl_drawer_timeline => 'Timeline';

  @override
  String get onl_drawer_simulator => 'Simulator';

  @override
  String onl_attention_banner(int count) {
    return '$count items aren’t matched to our menu. Map them, or reject the order.';
  }

  @override
  String get onl_subtotal => 'Items';

  @override
  String get onl_packaging => 'Packaging';

  @override
  String get onl_delivery_fee => 'Delivery fee';

  @override
  String get onl_discount => 'Discount';

  @override
  String get onl_tax => 'GST';

  @override
  String get onl_total => 'Total';

  @override
  String get onl_eco_tax_note =>
      'GST paid by e-commerce operator (§9(5)). No tax invoice from us.';

  @override
  String get onl_customer => 'Customer';

  @override
  String get onl_phone => 'Phone';

  @override
  String get onl_address => 'Address';

  @override
  String get onl_payment => 'Payment';

  @override
  String get onl_instructions => 'Instructions';

  @override
  String get onl_otp => 'Pickup OTP';

  @override
  String get onl_rider => 'Rider';

  @override
  String onl_banner_text(int count, String left) {
    return 'New online orders waiting: $count · oldest has $left left';
  }

  @override
  String get onl_banner_open => 'Open board';

  @override
  String onl_nav_badge_label(int count) {
    return '$count online orders waiting';
  }

  @override
  String get onl_settings_title => 'Online channels';

  @override
  String get onl_set_not_set_up => 'Not set up for this outlet yet.';

  @override
  String get onl_set_set_up => 'Set up';

  @override
  String onl_set_saved(String channel) {
    return '$channel saved.';
  }

  @override
  String get onl_set_enabled => 'Take orders from this channel';

  @override
  String get onl_set_enabled_hint =>
      'Off keeps the channel configured but ignores its orders.';

  @override
  String get onl_set_enabled_own_hint =>
      'Off turns the public ordering page off.';

  @override
  String get onl_set_provider => 'Provider';

  @override
  String get onl_set_store_ref => 'Store reference';

  @override
  String get onl_set_store_ref_hint =>
      'Your store id at the provider. Leave blank to use the outlet code.';

  @override
  String get onl_set_section_accept => 'Accepting orders';

  @override
  String get onl_set_auto_accept => 'Accept new orders automatically';

  @override
  String get onl_set_auto_accept_hint =>
      'Orders with an unknown item still wait for you.';

  @override
  String get onl_set_auto_user => 'Cashier recorded on auto-accepted orders';

  @override
  String get onl_set_auto_user_required => 'Pick a cashier.';

  @override
  String get onl_set_accept_within => 'Accept within (minutes)';

  @override
  String get onl_set_auto_ready =>
      'Mark ready when the kitchen bumps every ticket';

  @override
  String get onl_set_auto_ready_hint =>
      'Tells the platform food is ready without a tap.';

  @override
  String get onl_set_section_prices => 'Prices';

  @override
  String get onl_set_markup => 'Price markup (%)';

  @override
  String get onl_set_markup_hint =>
      'Added to the outlet price for this channel.';

  @override
  String get onl_set_rounding => 'Round prices to';

  @override
  String get onl_set_section_own => 'Own ordering';

  @override
  String get onl_set_pickup => 'Pickup';

  @override
  String get onl_set_delivery => 'Delivery';

  @override
  String get onl_set_pincodes => 'Delivery pincodes';

  @override
  String get onl_set_pincode_add => 'Add a pincode';

  @override
  String get onl_set_pincode_add_button => 'Add';

  @override
  String get onl_set_pincode_invalid => 'A pincode has 6 digits.';

  @override
  String get onl_set_pins_required => 'Add at least one delivery pincode.';

  @override
  String get onl_set_modes_required => 'Turn on pickup, delivery or both.';

  @override
  String get onl_set_free_above => 'Free delivery above';

  @override
  String get onl_set_free_above_hint => 'Leave blank to always charge.';

  @override
  String get onl_set_min_order => 'Minimum order';

  @override
  String get onl_set_packaging => 'Packaging charge';

  @override
  String get onl_set_packaging_hint => 'Per order.';

  @override
  String get onl_set_delivery_minutes => 'Delivery time (minutes)';

  @override
  String get onl_set_schedule_days => 'Schedule ahead (days)';

  @override
  String get onl_set_schedule_days_hint => '0 means ASAP only.';

  @override
  String get onl_set_public_link => 'Public ordering link';

  @override
  String get onl_set_section_hours => 'Opening hours';

  @override
  String get onl_set_hours_custom => 'Set opening hours';

  @override
  String get onl_set_hours_hint =>
      'Off means open whenever the channel is on. A closing time before the opening time runs past midnight.';

  @override
  String get onl_set_opens => 'Opens';

  @override
  String get onl_set_closes => 'Closes';

  @override
  String get onl_set_closed_day => 'Closed';

  @override
  String get onl_set_section_pause => 'Pause';

  @override
  String get onl_set_not_paused => 'Taking orders.';

  @override
  String onl_set_paused_until(String time) {
    return 'Paused until $time';
  }

  @override
  String onl_set_pause_for(int minutes) {
    return 'Pause $minutes min';
  }

  @override
  String onl_set_paused(int minutes) {
    return 'Paused for $minutes minutes.';
  }

  @override
  String get onl_set_resume => 'Resume now';

  @override
  String get onl_set_resumed => 'Taking orders again.';

  @override
  String get onl_set_err_amount => 'Enter an amount like 40 or 40.50.';

  @override
  String get onl_set_err_percent => 'Enter a percentage from 0 to 100.';

  @override
  String get onl_set_err_time => 'Use 24-hour time like 11:00.';

  @override
  String get onl_set_err_days => 'Enter a whole number of days from 0 to 14.';

  @override
  String onl_set_err_minutes(int min, int max) {
    return 'Enter whole minutes from $min to $max.';
  }

  @override
  String get onl_cred_title => 'UrbanPiper credentials';

  @override
  String get onl_cred_hint =>
      'One set for the whole company. Paste the webhook URL below into the UrbanPiper dashboard.';

  @override
  String get onl_cred_username => 'Username';

  @override
  String get onl_cred_api_key => 'API key';

  @override
  String get onl_cred_api_key_saved => 'Saved. Type to replace.';

  @override
  String get onl_cred_api_key_hint => 'Never shown again once saved.';

  @override
  String get onl_cred_biz_id => 'Business id';

  @override
  String get onl_cred_webhook => 'Webhook URL';

  @override
  String get onl_cred_rotate => 'Rotate URL';

  @override
  String get onl_cred_rotate_title => 'Rotate the webhook URL?';

  @override
  String get onl_cred_rotate_message =>
      'The old URL stops working. You must paste the new one into the UrbanPiper dashboard.';

  @override
  String get onl_cred_rotated =>
      'New webhook URL ready. Paste it into UrbanPiper.';

  @override
  String get onl_cred_saved => 'Credentials saved.';

  @override
  String get onl_menu_title => 'Channel menu';

  @override
  String get onl_menu_channel => 'Channel';

  @override
  String get onl_menu_tab_menu => 'Menu';

  @override
  String get onl_menu_tab_log => 'Sync log';

  @override
  String get onl_menu_no_channels => 'No channels yet';

  @override
  String get onl_menu_no_channels_hint =>
      'Set up Swiggy, Zomato or own ordering under Settings, Online channels.';

  @override
  String onl_menu_summary(int listed, int problems) {
    return 'Listed: $listed · With problems: $problems';
  }

  @override
  String get onl_menu_problems_only => 'Problems only';

  @override
  String get onl_menu_empty => 'No items on this channel.';

  @override
  String get onl_menu_no_problems =>
      'No problems. Every item is ready to publish.';

  @override
  String get onl_menu_col_item => 'Item';

  @override
  String get onl_menu_col_outlet_price => 'Outlet price';

  @override
  String get onl_menu_col_channel_price => 'Channel price';

  @override
  String get onl_menu_col_listed => 'Listed';

  @override
  String get onl_menu_col_problems => 'Problems';

  @override
  String onl_menu_outlet_price(String price) {
    return 'Outlet $price';
  }

  @override
  String onl_menu_pending(int count) {
    return '$count unsaved changes';
  }

  @override
  String get onl_menu_publish_hint =>
      'Publishing sends the saved menu to the platform.';

  @override
  String onl_menu_saved(int count) {
    return '$count changes saved.';
  }

  @override
  String get onl_menu_publish => 'Publish menu';

  @override
  String get onl_menu_published => 'Menu publish queued. Watch the Sync log.';

  @override
  String get onl_menu_force_title => 'Some items have problems';

  @override
  String onl_menu_force_message(int count) {
    return '$count items will be left out of the menu until they are fixed:';
  }

  @override
  String get onl_menu_force_confirm => 'Publish anyway';

  @override
  String get onl_sync_empty => 'No sync calls yet.';

  @override
  String get onl_sync_retry => 'Retry';

  @override
  String get onl_sync_retried => 'Queued to retry.';

  @override
  String onl_sync_attempts(int count) {
    return 'Attempts: $count';
  }

  @override
  String get onl_sync_kind_order_status => 'Order status';

  @override
  String get onl_sync_kind_menu_publish => 'Menu publish';

  @override
  String get onl_sync_kind_item_toggle => 'Item on or off';

  @override
  String get onl_sync_kind_store_toggle => 'Store on or off';

  @override
  String get onl_sync_pending => 'Waiting';

  @override
  String get onl_sync_sent => 'Sent';

  @override
  String get onl_sync_confirmed => 'Confirmed';

  @override
  String get onl_sync_failed => 'Failed';

  @override
  String get onl_st_title => 'Settlements';

  @override
  String get onl_st_new => 'New settlement';

  @override
  String get onl_st_empty => 'No settlements yet';

  @override
  String get onl_st_empty_hint =>
      'Enter a platform’s payout statement to match it against its orders.';

  @override
  String get onl_st_no_channels => 'Set up Swiggy or Zomato first.';

  @override
  String get onl_st_all_channels => 'All channels';

  @override
  String get onl_st_channel => 'Channel';

  @override
  String get onl_st_new_title => 'New settlement';

  @override
  String onl_st_edit_title(String number) {
    return 'Edit $number';
  }

  @override
  String get onl_st_hint =>
      'Pick the platform and the period on its payout statement, preview the orders, then enter the statement’s amounts.';

  @override
  String get onl_st_from => 'Period from';

  @override
  String get onl_st_to => 'Period to';

  @override
  String get onl_st_payout_date => 'Payout date';

  @override
  String get onl_st_reference => 'Reference';

  @override
  String get onl_st_reference_hint => 'UTR or statement id.';

  @override
  String get onl_st_preview => 'Preview orders';

  @override
  String onl_st_expected(int count, String amount) {
    return 'Expected from $count completed orders: $amount';
  }

  @override
  String get onl_st_amounts => 'From the payout statement';

  @override
  String get onl_st_commission => 'Commission';

  @override
  String get onl_st_commission_gst => 'GST on commission';

  @override
  String get onl_st_tds => 'TDS';

  @override
  String get onl_st_other => 'Other deductions';

  @override
  String get onl_st_other_note => 'Note on other deductions';

  @override
  String get onl_st_adjustments => 'Adjustments';

  @override
  String get onl_st_adjustments_hint => 'Extra paid by the platform.';

  @override
  String get onl_st_payout => 'Payout received';

  @override
  String get onl_st_difference => 'Difference';

  @override
  String get onl_st_difference_hint =>
      'The payout does not match the orders. Posting puts the difference in Suspense for you to clear.';

  @override
  String get onl_st_save_draft => 'Save as draft';

  @override
  String onl_st_saved(String number) {
    return '$number saved as a draft.';
  }

  @override
  String get onl_st_edit => 'Edit';

  @override
  String get onl_st_post => 'Post';

  @override
  String onl_st_post_title(String number) {
    return 'Post $number?';
  }

  @override
  String get onl_st_post_message => 'This writes the settlement to the books.';

  @override
  String onl_st_post_message_diff(String difference) {
    return 'This writes the settlement to the books. The difference of $difference goes to Suspense.';
  }

  @override
  String onl_st_posted(String number) {
    return '$number posted.';
  }

  @override
  String get onl_st_void => 'Void';

  @override
  String onl_st_void_title(String number) {
    return 'Void $number?';
  }

  @override
  String get onl_st_void_message => 'The settlement is cancelled.';

  @override
  String get onl_st_void_message_posted =>
      'The journal is reversed and the settlement is cancelled.';

  @override
  String onl_st_voided(String number) {
    return '$number voided.';
  }

  @override
  String get onl_st_err_date => 'Use a date like 2026-12-07.';

  @override
  String get onl_st_err_period =>
      'Enter a period where the end is not before the start.';

  @override
  String onl_st_row_orders(int count, String amount) {
    return 'Orders: $count · expected $amount';
  }

  @override
  String onl_st_row_commission(String amount) {
    return 'Commission $amount';
  }

  @override
  String onl_st_row_payout(String amount) {
    return 'Payout $amount';
  }

  @override
  String onl_st_row_difference(String amount) {
    return 'Difference $amount';
  }

  @override
  String get onl_settle_status_draft => 'Draft';

  @override
  String get onl_settle_status_posted => 'Posted';

  @override
  String get onl_settle_status_void => 'Void';

  @override
  String get onl_pe_title => 'Channels';

  @override
  String get onl_pe_hint =>
      'Where this product is sold. Liquor is never sold on delivery apps.';

  @override
  String get onl_pe_food_type => 'Food type';

  @override
  String get onl_pe_food_type_hint =>
      'Delivery apps need a food type (veg, non-veg or egg) before the menu can be published.';

  @override
  String get onl_mg_show_on => 'Show on';

  @override
  String get onl_mg_show_on_required =>
      'Pick at least one place to show this group.';

  @override
  String get onl_orders_badge_aggregator => 'Delivery app';

  @override
  String get onl_orders_badge_online => 'Online';

  @override
  String onl_orders_invoice_by(String platform) {
    return 'Invoice by $platform';
  }

  @override
  String get onl_orders_invoice_by_platform => 'Invoice by the platform';

  @override
  String get onl_report_title => 'Channels';

  @override
  String get onl_report_today => 'Today';

  @override
  String get onl_report_7d => 'Last 7 days';

  @override
  String get onl_report_30d => 'Last 30 days';

  @override
  String get onl_report_empty => 'No orders in this period.';

  @override
  String get onl_report_total => 'Total';

  @override
  String onl_report_orders(int count) {
    return 'Orders: $count';
  }

  @override
  String onl_report_net(String amount) {
    return 'Net sales $amount';
  }

  @override
  String onl_report_avg(String amount) {
    return 'Average $amount';
  }

  @override
  String onl_report_cancelled(int count, String value) {
    return 'Cancelled: $count ($value)';
  }

  @override
  String onl_report_commission(String percent) {
    return 'Commission $percent';
  }

  @override
  String onl_report_realisation(String percent) {
    return 'Realised $percent';
  }

  @override
  String get sub_err_generic => 'Something went wrong. Try again.';

  @override
  String get sub_err_network =>
      'Couldn’t reach the server. Check your connection.';

  @override
  String get sub_err_forbidden => 'You don’t have permission to do this.';

  @override
  String get sub_err_dependency =>
      'Other features need this one. Turn those off first.';

  @override
  String sub_err_dependency_with(String names) {
    return 'These features need it: $names. Turn them off first.';
  }

  @override
  String get sub_err_not_in_plan => 'This feature is not in your plan.';

  @override
  String get sub_err_read_only =>
      'Your subscription is read-only. Pay the open invoice to make changes.';

  @override
  String get sub_err_limit => 'You have reached a limit of your plan.';

  @override
  String get sub_upgrade => 'Upgrade';

  @override
  String sub_upgrade_to(String plan) {
    return 'Upgrade to $plan';
  }

  @override
  String get sub_cancel => 'Cancel';

  @override
  String get sub_close => 'Close';

  @override
  String get sub_no_access => 'You don’t have access to this page.';

  @override
  String get sub_locked_title => 'This feature is not in your plan';

  @override
  String get sub_locked_admin_body =>
      'Upgrade your plan to use it. The platform team approves upgrade requests.';

  @override
  String get sub_locked_staff_body =>
      'Ask an admin of your venue to upgrade the plan.';

  @override
  String get sub_locked_outlet_title => 'Switched off at this outlet';

  @override
  String get sub_locked_outlet_body =>
      'An admin can turn it on for this outlet in Settings, Subscription.';

  @override
  String get sub_locked_suspended_title => 'Subscription suspended';

  @override
  String get sub_locked_suspended_body =>
      'Only Subscription, invoices and data export are available. Your data is safe.';

  @override
  String get sub_locked_open_subscription => 'Open Subscription';

  @override
  String get sub_banner_action => 'Open Subscription';

  @override
  String get sub_banner_past_due => 'Your subscription payment is past due.';

  @override
  String get sub_banner_grace =>
      'Your subscription is in its grace period. Pay soon to avoid read-only mode.';

  @override
  String get sub_banner_read_only =>
      'Your subscription is read-only: no new orders or edits. Open orders can still be settled.';

  @override
  String get sub_banner_suspended =>
      'Your subscription is suspended. Only Subscription and data export are available.';

  @override
  String get sub_banner_generic => 'Check your subscription.';

  @override
  String sub_banner_due(String date) {
    return 'Due $date.';
  }

  @override
  String get sub_title => 'Subscription & features';

  @override
  String get sub_breadcrumb => 'Settings';

  @override
  String get sub_export_data => 'Export my data';

  @override
  String get sub_export_started =>
      'Export started. We will notify you when it is ready.';

  @override
  String sub_pending_requests(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count change requests are waiting for approval.',
      one: '1 change request is waiting for approval.',
    );
    return '$_temp0';
  }

  @override
  String get sub_plan_title => 'Plan';

  @override
  String get sub_cycle_monthly => 'Monthly';

  @override
  String get sub_cycle_yearly => 'Yearly';

  @override
  String get sub_billed_monthly => 'Billed monthly';

  @override
  String get sub_billed_yearly => 'Billed yearly';

  @override
  String sub_renews_on(String date) {
    return 'renews $date';
  }

  @override
  String get sub_plan_current => 'Current';

  @override
  String get sub_plan_downgrade => 'Downgrade';

  @override
  String get sub_plan_talk_to_sales => 'Talk to sales';

  @override
  String get sub_plan_custom_price => 'Custom pricing';

  @override
  String sub_plan_price(String price, String unit) {
    return '$price / $unit';
  }

  @override
  String get sub_per_month => 'month';

  @override
  String get sub_per_year => 'year';

  @override
  String get sub_unlimited => 'Unlimited';

  @override
  String get sub_features_title => 'Features';

  @override
  String get sub_outlet_label => 'Outlet';

  @override
  String sub_needs(String names) {
    return 'needs $names';
  }

  @override
  String get sub_status_included => 'Included';

  @override
  String get sub_status_addon_active => 'Add-on active';

  @override
  String get sub_status_override => 'Enabled by support';

  @override
  String get sub_status_not_in_plan => 'Not in plan';

  @override
  String get sub_usage_title => 'Usage this month';

  @override
  String get sub_usage_users => 'Users';

  @override
  String get sub_usage_screens => 'Screens';

  @override
  String get sub_usage_outlets => 'Outlets';

  @override
  String get sub_usage_whatsapp => 'WhatsApp messages';

  @override
  String get sub_usage_ai => 'AI credits';

  @override
  String get sub_usage_storage => 'Storage';

  @override
  String sub_limit_reached(String name) {
    return '$name limit reached. Add an add-on or upgrade to continue.';
  }

  @override
  String get sub_buy_addon => 'Buy add-on';

  @override
  String get sub_invoices_title => 'Invoices';

  @override
  String get sub_invoices_empty => 'No invoices yet.';

  @override
  String get sub_invoice_paid => 'Paid';

  @override
  String get sub_invoice_overdue => 'Overdue';

  @override
  String get sub_invoice_void => 'Void';

  @override
  String get sub_invoice_due => 'Due';

  @override
  String sub_invoice_due_on(String date) {
    return 'due $date';
  }

  @override
  String get sub_invoice_pdf => 'PDF';

  @override
  String sub_pdf_saved(String name) {
    return 'Saved $name';
  }

  @override
  String get sub_request_sent =>
      'Request sent. The platform team will review it.';

  @override
  String sub_request_title_upgrade(String plan) {
    return 'Request upgrade to $plan';
  }

  @override
  String sub_request_title_downgrade(String plan) {
    return 'Request downgrade to $plan';
  }

  @override
  String get sub_request_title_sales => 'Talk to sales';

  @override
  String get sub_request_title_addon => 'Request an add-on';

  @override
  String get sub_request_title_remove_addon => 'Remove an add-on';

  @override
  String get sub_request_title_cycle => 'Change billing cycle';

  @override
  String get sub_request_hint =>
      'The platform team approves requests. Billing follows, with the change prorated by days.';

  @override
  String get sub_request_hint_downgrade =>
      'Downgrades take effect at your next renewal.';

  @override
  String get sub_request_no_addons => 'Every add-on is already active.';

  @override
  String get sub_request_addon_label => 'Add-on';

  @override
  String get sub_request_note_label => 'Note (optional)';

  @override
  String get sub_request_send => 'Send request';

  @override
  String get sub_mon_title => 'Monitoring & support';

  @override
  String get sub_download_logs => 'Download my logs';

  @override
  String get sub_logs_saved => 'Logs saved.';

  @override
  String get sub_raise_ticket => 'Raise a ticket with logs';

  @override
  String get sub_consent_title => 'What can our support team see?';

  @override
  String get sub_consent_hint =>
      'You can change or revoke this at any time. Every change is logged.';

  @override
  String get sub_consent_saved => 'Support access updated.';

  @override
  String get sub_level_off => 'Off';

  @override
  String get sub_level_off_body => 'Nothing is sent';

  @override
  String get sub_level_errors => 'Errors only';

  @override
  String get sub_level_errors_body => 'Crashes and failed requests';

  @override
  String get sub_level_standard => 'Standard';

  @override
  String get sub_level_standard_body => 'Errors, speed and device health';

  @override
  String get sub_level_full => 'Full diagnostic';

  @override
  String get sub_level_full_body => 'Detailed logs for 24 hours';

  @override
  String get sub_level_live => 'Live support session';

  @override
  String get sub_level_live_body =>
      'Support views a device live, approved each time';

  @override
  String get sub_masking_note =>
      'Always masked before it leaves your venue: names, phone numbers, emails, card details, PINs and passwords.';

  @override
  String get sub_health_title => 'System health';

  @override
  String get sub_health_ok => 'All systems normal';

  @override
  String get sub_health_warn => 'Needs attention';

  @override
  String get sub_health_down => 'Something is down';

  @override
  String get sub_tile_pos_sync => 'POS sync';

  @override
  String get sub_tile_printers => 'Printers';

  @override
  String get sub_tile_payments => 'Payments';

  @override
  String get sub_tile_whatsapp => 'WhatsApp';

  @override
  String get sub_tile_screens => 'Screens';

  @override
  String get sub_tile_offline_queue => 'Offline queue';

  @override
  String get sub_tile_online => 'Online channels';

  @override
  String sub_app_version(String version) {
    return 'App version $version';
  }

  @override
  String get sub_issues_title => 'Recent issues';

  @override
  String get sub_issues_empty => 'No issues in the last day.';

  @override
  String get sub_issue_open => 'Open';

  @override
  String get sub_issue_auto_fixed => 'Auto-fixed';

  @override
  String get sub_issue_sent => 'Sent to support';

  @override
  String get sub_issue_resolved => 'Resolved';

  @override
  String get sub_issue_restart => 'Restart device';

  @override
  String get sub_issue_retry => 'Retry';

  @override
  String get sub_issue_action_sent => 'Done. It may take a minute to show.';

  @override
  String get sub_checks_title => 'Automatic checks';

  @override
  String get sub_checks_every => 'Every 10 minutes';

  @override
  String get sub_check_pass => 'Pass';

  @override
  String get sub_check_fail => 'Fail';

  @override
  String get sub_access_log_title => 'Support access log';

  @override
  String get sub_access_log_empty => 'Support has not accessed your data.';

  @override
  String get sub_end_all_button => 'End all support access';

  @override
  String get sub_end_all_title => 'End all support access?';

  @override
  String get sub_end_all_body =>
      'This ends every live session and sets sharing to Errors only. You can turn it back on at any time.';

  @override
  String get sub_end_all_confirm => 'End all access';

  @override
  String get sub_end_all_done => 'All support access ended.';

  @override
  String get sub_tickets_title => 'Support tickets';

  @override
  String get sub_tickets_empty => 'No tickets yet.';

  @override
  String get sub_ticket_title => 'Raise a ticket with logs';

  @override
  String get sub_ticket_hint =>
      'We attach the last hour of masked events, system health and app versions.';

  @override
  String get sub_ticket_subject => 'Subject';

  @override
  String get sub_ticket_details => 'What happened?';

  @override
  String get sub_ticket_send => 'Send ticket';

  @override
  String sub_ticket_sent(int number) {
    return 'Ticket #$number sent to support.';
  }

  @override
  String get sub_note_label => 'Reply';

  @override
  String get sub_note_send => 'Send reply';

  @override
  String get sub_note_you => 'You';

  @override
  String get sub_note_support => 'Support';

  @override
  String get sub_session_title => 'Support wants to view your venue';

  @override
  String sub_session_body(String who) {
    return '$who asked for a live support session. Everything they do is logged here.';
  }

  @override
  String get sub_session_support => 'Support';

  @override
  String get sub_session_whole_venue => 'Whole venue';

  @override
  String get sub_session_minutes => 'How long?';

  @override
  String sub_minutes(int count) {
    return '$count min';
  }

  @override
  String get sub_session_approve => 'Approve';

  @override
  String get sub_session_decline => 'Decline';

  @override
  String sub_session_banner(String who) {
    return '$who is asking for a live support session.';
  }

  @override
  String get sub_session_review => 'Review';

  @override
  String sub_session_chip(String time) {
    return 'Support session · $time';
  }

  @override
  String get sub_session_end => 'End session';

  @override
  String get sub_scope_logs => 'Logs';

  @override
  String get sub_scope_actions => 'Actions';

  @override
  String get sub_scope_view_as => 'View as venue (read-only)';

  @override
  String get ai_title => 'AI Assistant';

  @override
  String get ai_breadcrumb => 'Admin';

  @override
  String ai_credits_chip(int left, int limit) {
    return 'AI credits $left / $limit';
  }

  @override
  String get ai_credits_unlimited => 'AI credits · unlimited';

  @override
  String get ai_setup_checklist => 'Setup checklist';

  @override
  String ai_checklist_progress(int done, int total) {
    return '$done / $total';
  }

  @override
  String get ai_change_history => 'Change history';

  @override
  String get ai_close => 'Close';

  @override
  String get ai_dismiss => 'Dismiss';

  @override
  String get ai_done => 'Done';

  @override
  String get ai_thread_empty =>
      'Tell me what to set up, or attach a menu or staff file.';

  @override
  String get ai_msg_hint => 'Message the assistant';

  @override
  String get ai_send => 'Send';

  @override
  String get ai_attach => 'Attach file';

  @override
  String get ai_drop_hint => 'Attach Excel, CSV, PDF or photos of menus';

  @override
  String get ai_remove_file => 'Remove file';

  @override
  String ai_file_rows(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows',
      one: '1 row',
    );
    return '$_temp0';
  }

  @override
  String get ai_review_proposal => 'Review changes';

  @override
  String get ai_qa_floor => 'Create floor plan';

  @override
  String get ai_qa_theme => 'Theme from logo';

  @override
  String get ai_qa_soon => 'Coming soon';

  @override
  String get ai_qa_translate => 'Translate menu to Tamil';

  @override
  String get ai_qa_translate_msg => 'Translate my menu to Tamil';

  @override
  String get ai_qa_queue => 'Set up queue display';

  @override
  String ai_map_title(String file) {
    return 'Column mapping · $file';
  }

  @override
  String get ai_map_save => 'Save mapping for next time';

  @override
  String get ai_map_saved => 'Mapping saved';

  @override
  String get ai_map_col_file => 'Column in your file';

  @override
  String get ai_map_col_target => 'Maps to';

  @override
  String get ai_map_col_conf => 'Confidence';

  @override
  String get ai_map_col_sample => 'Sample';

  @override
  String get ai_map_build => 'Build preview';

  @override
  String get ai_conf_high => 'High';

  @override
  String get ai_conf_check => 'Check';

  @override
  String get ai_conf_low => 'Low';

  @override
  String get ai_kind_label => 'Import type';

  @override
  String get ai_kind_menu => 'Menu';

  @override
  String get ai_kind_staff => 'Staff';

  @override
  String get ai_kind_inventory => 'Inventory items';

  @override
  String get ai_kind_vendors => 'Vendors';

  @override
  String get ai_kind_price_rule => 'Price rule';

  @override
  String get ai_kind_translations => 'Translations';

  @override
  String get ai_t_item_name => 'Item name';

  @override
  String get ai_t_name => 'Name';

  @override
  String get ai_t_category => 'Category';

  @override
  String get ai_t_price => 'Price';

  @override
  String get ai_t_tax_class => 'Tax class';

  @override
  String get ai_t_food_type => 'Food type';

  @override
  String get ai_t_description => 'Description';

  @override
  String get ai_t_sku => 'SKU';

  @override
  String get ai_t_username => 'Username';

  @override
  String get ai_t_phone => 'Phone';

  @override
  String get ai_t_email => 'Email';

  @override
  String get ai_t_persona => 'Persona';

  @override
  String get ai_t_outlet => 'Outlet';

  @override
  String get ai_t_unit => 'Unit';

  @override
  String get ai_t_cost => 'Cost';

  @override
  String get ai_t_quantity => 'Opening stock';

  @override
  String get ai_t_contact => 'Contact person';

  @override
  String get ai_t_gstin => 'GSTIN';

  @override
  String get ai_t_address => 'Address';

  @override
  String get ai_t_ignore => 'Ignore';

  @override
  String ai_t_variant_price(String label) {
    return 'Variant price · $label';
  }

  @override
  String get ai_prev_title => 'Preview changes';

  @override
  String get ai_tab_new => 'New';

  @override
  String get ai_tab_update => 'Update';

  @override
  String get ai_tab_needs => 'Needs input';

  @override
  String get ai_tab_all => 'All';

  @override
  String ai_tab_count(String label, int count) {
    return '$label $count';
  }

  @override
  String get ai_col_row => 'Row';

  @override
  String get ai_col_item => 'Item';

  @override
  String get ai_col_category => 'Category';

  @override
  String get ai_col_price => 'Price';

  @override
  String get ai_col_30 => '30 ml';

  @override
  String get ai_col_bottle => 'Bottle';

  @override
  String get ai_col_tax => 'Tax';

  @override
  String get ai_col_detail => 'Detail';

  @override
  String get ai_col_result => 'Result';

  @override
  String get ai_res_ready => 'Ready';

  @override
  String get ai_res_update => 'Will update';

  @override
  String get ai_res_skip => 'Skipped';

  @override
  String get ai_issue_price_missing => 'Price missing';

  @override
  String get ai_issue_duplicate => 'Duplicate: update or skip?';

  @override
  String get ai_issue_unknown_category => 'Unknown category';

  @override
  String get ai_issue_not_a_number => 'Not a number';

  @override
  String get ai_issue_unknown_tax_class => 'Unknown tax class';

  @override
  String get ai_issue_unknown_persona => 'Unknown persona';

  @override
  String get ai_issue_over_limit => 'Over your plan limit';

  @override
  String get ai_edit => 'Edit';

  @override
  String get ai_edit_save => 'Save row';

  @override
  String get ai_field_name => 'Name';

  @override
  String get ai_field_category => 'Category';

  @override
  String get ai_field_price => 'Price';

  @override
  String get ai_row_update_existing => 'Update existing';

  @override
  String get ai_row_skip => 'Skip row';

  @override
  String get ai_create_cats => 'Create missing categories';

  @override
  String get ai_skip_issues => 'Skip rows with issues';

  @override
  String ai_apply(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return 'Apply $_temp0';
  }

  @override
  String ai_apply_blocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows need',
      one: '1 row needs',
    );
    return '$_temp0 your input. Fix them or skip rows with issues.';
  }

  @override
  String ai_over_limit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows are',
      one: '1 row is',
    );
    return '$_temp0 over your plan limit and can’t be added yet. Upgrade your plan to add them.';
  }

  @override
  String get ai_nothing_changes =>
      'Nothing changes until you apply. You can undo the whole import afterwards.';

  @override
  String ai_show_more(int count) {
    return 'Show $count more';
  }

  @override
  String get ai_rows_none => 'No rows here.';

  @override
  String get ai_result_title => 'Import applied';

  @override
  String get ai_result_title_partial => 'Import partly applied';

  @override
  String get ai_result_title_undone => 'Import undone';

  @override
  String ai_result_summary(int applied, int skipped, int failed) {
    return '$applied applied · $skipped skipped · $failed failed';
  }

  @override
  String get ai_result_undo => 'Undo the whole import';

  @override
  String get ai_result_undone =>
      'Undone. Everything this import created was removed.';

  @override
  String get ai_undo_title => 'Undo this import?';

  @override
  String get ai_undo_message =>
      'Everything it created is removed, and items it changed go back to how they were.';

  @override
  String get ai_undo_confirm => 'Undo import';

  @override
  String get ai_invite_title => 'Invite links';

  @override
  String get ai_invite_note =>
      'Staff set their own password from the link. No passwords were imported.';

  @override
  String get ai_copy => 'Copy';

  @override
  String get ai_copy_all => 'Copy all links';

  @override
  String get ai_copied => 'Copied';

  @override
  String get ai_hist_empty => 'No changes yet.';

  @override
  String get ai_hist_applied => 'Applied';

  @override
  String get ai_hist_partial => 'Partly applied';

  @override
  String get ai_hist_undone => 'Undone';

  @override
  String get ai_hist_discarded => 'Discarded';

  @override
  String get ai_hist_draft => 'Draft';

  @override
  String ai_hist_counts(int created, int update, int needs) {
    return '$created new · $update updated · $needs needing input';
  }

  @override
  String get ai_hist_undo => 'Undo';

  @override
  String get ai_hist_open => 'Open';

  @override
  String get ai_cl_menu => 'Menu';

  @override
  String get ai_cl_taxes => 'Taxes';

  @override
  String get ai_cl_staff => 'Staff';

  @override
  String get ai_cl_floor => 'Floor plan';

  @override
  String get ai_cl_printers => 'Printers';

  @override
  String get ai_cl_payments => 'Payment methods';

  @override
  String get ai_cl_theme => 'Theme & branding';

  @override
  String get ai_err_credits =>
      'You’ve used all your AI credits for this month. Buy an AI credits add-on, or wait for the next cycle.';

  @override
  String get ai_err_not_configured =>
      'The AI assistant isn’t set up on this server yet. Ask your platform admin to add an AI key.';

  @override
  String get ai_err_not_in_plan =>
      'The AI Assistant isn’t part of your plan. Upgrade or buy the add-on to use it.';

  @override
  String get ai_err_issues => 'Some rows still need your input.';

  @override
  String get ai_err_file_big => 'That file is too large (10 MB at most).';

  @override
  String get ai_err_network =>
      'Couldn’t reach the server. Check your connection.';

  @override
  String get ai_err_forbidden => 'You don’t have access to this.';

  @override
  String get ai_err_generic => 'Something went wrong. Try again.';

  @override
  String get ai_ins_yesterday => 'Yesterday at a glance';

  @override
  String get ai_ins_by_ai => 'Written by AI';

  @override
  String get ai_ins_forecast => 'Next 7 days';

  @override
  String get ai_ins_day => 'Day';

  @override
  String get ai_ins_net => 'Sales';

  @override
  String get ai_ins_covers => 'Covers';

  @override
  String get ai_ins_prep => 'Top items to prep';

  @override
  String ai_ins_qty(int qty) {
    return '$qty expected';
  }

  @override
  String get plt_dash => '—';

  @override
  String get plt_cancel => 'Cancel';

  @override
  String get plt_close => 'Close';

  @override
  String get plt_save => 'Save';

  @override
  String get plt_add => 'Add';

  @override
  String get plt_approve => 'Approve';

  @override
  String get plt_reject => 'Reject';

  @override
  String get plt_search => 'Search';

  @override
  String get plt_search_hint => 'Search name or city';

  @override
  String get plt_err_generic => 'Something went wrong. Try again.';

  @override
  String get plt_err_network =>
      'Couldn\'t reach the server. Check your connection.';

  @override
  String get plt_err_totp_invalid =>
      'That code didn\'t work. Check your device\'s clock and try the new code.';

  @override
  String get plt_err_too_many => 'Too many attempts. Try again in 15 minutes.';

  @override
  String get plt_err_credentials => 'Wrong email or password.';

  @override
  String get plt_err_credentials_missing =>
      'Enter your work email and password.';

  @override
  String get plt_err_challenge => 'That sign-in expired. Start again.';

  @override
  String get plt_err_ip =>
      'This network is not allowed. Connect to the company VPN.';

  @override
  String get plt_err_forbidden => 'Only a Super Admin can do this.';

  @override
  String get plt_err_consent =>
      'This tenant has not allowed log access. Ask for a live session.';

  @override
  String get plt_err_reason => 'A reason is required.';

  @override
  String get plt_err_session_inactive => 'The session is not active.';

  @override
  String get plt_err_code_format =>
      'Enter the 6-digit code from your authenticator app.';

  @override
  String get plt_err_required => 'Required';

  @override
  String get plt_err_trial_days => 'Enter 0 to 90 days (0 = paid now).';

  @override
  String get plt_err_limit_number => 'Limits must be whole numbers.';

  @override
  String get plt_err_price => 'Enter both prices as numbers.';

  @override
  String get plt_err_flag_required => 'Enter the feature flag to roll back.';

  @override
  String get plt_err_message_required =>
      'Write a message to the customer first.';

  @override
  String get plt_err_date => 'Use the date format yyyy-mm-dd.';

  @override
  String get plt_status_trial => 'Trial';

  @override
  String plt_status_trial_days(int days) {
    return 'Trial · $days d left';
  }

  @override
  String get plt_status_active => 'Active';

  @override
  String get plt_status_past_due => 'Past due';

  @override
  String get plt_status_grace => 'Grace';

  @override
  String get plt_status_read_only => 'Read-only';

  @override
  String get plt_status_suspended => 'Suspended';

  @override
  String get plt_status_cancelled => 'Cancelled';

  @override
  String get plt_health_ok => 'OK';

  @override
  String get plt_health_issues => 'Issues';

  @override
  String get plt_health_incident => 'Incident';

  @override
  String get plt_consent_off => 'Off';

  @override
  String get plt_consent_errors => 'Errors only';

  @override
  String get plt_consent_standard => 'Standard';

  @override
  String get plt_consent_full => 'Full diagnostic';

  @override
  String get plt_cycle_monthly => 'Monthly';

  @override
  String get plt_cycle_yearly => 'Yearly';

  @override
  String get plt_ago_now => 'Now';

  @override
  String plt_ago_minutes(int n) {
    return '$n min';
  }

  @override
  String plt_ago_hours(int n) {
    return '$n h';
  }

  @override
  String plt_ago_days(int n) {
    return '$n d';
  }

  @override
  String get plt_limit_users => 'Users';

  @override
  String get plt_limit_screens => 'Screens';

  @override
  String get plt_limit_outlets => 'Outlets';

  @override
  String get plt_limit_whatsapp => 'WhatsApp messages / month';

  @override
  String get plt_limit_ai => 'AI credits / month';

  @override
  String get plt_limit_storage => 'Storage (GB)';

  @override
  String get plt_stage_off => 'Off';

  @override
  String get plt_stage_internal => 'Internal';

  @override
  String get plt_stage_beta => 'Beta';

  @override
  String get plt_stage_25 => '25%';

  @override
  String get plt_stage_all => 'All';

  @override
  String get plt_inv_paid => 'Paid';

  @override
  String get plt_inv_overdue => 'Overdue';

  @override
  String get plt_inv_void => 'Void';

  @override
  String get plt_inv_draft => 'Draft';

  @override
  String get plt_inv_issued => 'Issued';

  @override
  String plt_req_upgrade(String plan) {
    return 'Upgrade to $plan';
  }

  @override
  String plt_req_downgrade(String plan) {
    return 'Downgrade to $plan';
  }

  @override
  String plt_req_add_addon(String addon) {
    return 'Add $addon';
  }

  @override
  String plt_req_remove_addon(String addon) {
    return 'Remove $addon';
  }

  @override
  String plt_req_cycle(String cycle) {
    return 'Change billing to $cycle';
  }

  @override
  String get plt_signin_kicker => 'PLATFORM CONSOLE · STAFF ONLY';

  @override
  String get plt_signin_title => 'Pub ERP platform';

  @override
  String get plt_signin_subtitle =>
      'For Super Admins and Support agents. Venue staff sign in at the venue app.';

  @override
  String get plt_signin_footer =>
      'Every platform sign-in is logged. Access needs company VPN or an approved IP.';

  @override
  String plt_step_of(int step, int total) {
    return 'Step $step of $total';
  }

  @override
  String get plt_signin_heading => 'Sign in';

  @override
  String get plt_email => 'Work email';

  @override
  String get plt_password => 'Password';

  @override
  String get plt_continue => 'Continue';

  @override
  String get plt_signin_sso =>
      'Single sign-on with your company account is also supported.';

  @override
  String get plt_enrol_heading => 'Set up your authenticator';

  @override
  String get plt_enrol_hint =>
      'Scan this QR code with an authenticator app, or type the secret in. Then enter the 6-digit code it shows.';

  @override
  String get plt_enrol_secret_label => 'Secret key';

  @override
  String get plt_code_heading => 'Enter your 6-digit code';

  @override
  String get plt_code_hint =>
      'From your authenticator app. Codes change every 30 seconds.';

  @override
  String get plt_code_label => '6-digit code';

  @override
  String get plt_trust_browser => 'Trust this browser for 12 hours';

  @override
  String get plt_verify => 'Verify & sign in';

  @override
  String get plt_use_other_account => 'Use a different account';

  @override
  String get plt_lost_device =>
      'Lost your device? Another Super Admin must reset your 2FA.';

  @override
  String get plt_console_title => 'Platform console';

  @override
  String get plt_tab_tenants => 'Tenants';

  @override
  String get plt_tab_plans => 'Plans & features';

  @override
  String get plt_tab_revenue => 'Usage & revenue';

  @override
  String get plt_tab_support => 'Support';

  @override
  String get plt_role_super_admin => 'Super Admin';

  @override
  String get plt_role_support => 'Support';

  @override
  String get plt_sign_out => 'Sign out';

  @override
  String get plt_tenants_title => 'Tenants';

  @override
  String plt_tenants_title_count(int count) {
    return 'Tenants · $count';
  }

  @override
  String get plt_new_tenant => 'New tenant';

  @override
  String get plt_tenants_empty => 'No tenants match these filters.';

  @override
  String plt_requests_title(int count) {
    return 'Plan requests · $count';
  }

  @override
  String get plt_filter_plan => 'Plan';

  @override
  String get plt_filter_status => 'Status';

  @override
  String get plt_filter_all_plans => 'All plans';

  @override
  String get plt_filter_all_statuses => 'All statuses';

  @override
  String get plt_col_tenant => 'Tenant';

  @override
  String get plt_col_plan => 'Plan';

  @override
  String get plt_col_outlets => 'Outlets';

  @override
  String get plt_col_mrr => 'MRR';

  @override
  String get plt_col_health => 'Health';

  @override
  String get plt_col_status => 'Status';

  @override
  String get plt_col_last_active => 'Last active';

  @override
  String plt_addons_count(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons',
      one: '1 add-on',
    );
    return '$_temp0';
  }

  @override
  String get plt_plan_trial_suffix => 'trial';

  @override
  String get plt_toast_tenant_created => 'Tenant created.';

  @override
  String get plt_toast_request_approved => 'Request approved.';

  @override
  String get plt_toast_request_rejected => 'Request rejected.';

  @override
  String get plt_detail_plan => 'Plan';

  @override
  String get plt_detail_billing => 'Billing';

  @override
  String plt_renews_on(String date) {
    return 'Renews $date';
  }

  @override
  String plt_since(String status, String date) {
    return '$status since $date';
  }

  @override
  String get plt_addons_heading => 'Add-ons';

  @override
  String get plt_effective => 'Apply';

  @override
  String get plt_effective_now => 'Now (prorated)';

  @override
  String get plt_effective_renewal => 'At renewal';

  @override
  String get plt_apply_plan => 'Apply plan change';

  @override
  String get plt_overrides_heading => 'Overrides for this tenant';

  @override
  String get plt_overrides_none => 'No feature overrides.';

  @override
  String plt_override_until(String date) {
    return 'Pilot until $date';
  }

  @override
  String get plt_add_override => 'Add a feature override';

  @override
  String get plt_limits_heading => 'Limit overrides';

  @override
  String plt_plan_limit(int limit) {
    return 'Plan: $limit';
  }

  @override
  String get plt_plan_limit_unlimited => 'Plan: unlimited';

  @override
  String get plt_overrides_reason => 'Reason for overrides';

  @override
  String get plt_flags_heading => 'Beta and feature flags';

  @override
  String get plt_beta_tenant => 'Beta tenant';

  @override
  String get plt_flag_follows_rollout => 'Follows the rollout stage';

  @override
  String plt_support_access(String level) {
    return 'Support access: $level (set by the tenant). Viewing as the tenant needs their approval each time.';
  }

  @override
  String get plt_reactivate => 'Reactivate';

  @override
  String get plt_suspend => 'Suspend';

  @override
  String get plt_ask_view_as => 'Ask to view as tenant';

  @override
  String get plt_save_overrides => 'Save overrides';

  @override
  String plt_suspend_title(String name) {
    return 'Suspend $name?';
  }

  @override
  String get plt_suspend_message =>
      'The tenant can sign in but only sees Subscription, invoices and data export. Data is never deleted.';

  @override
  String plt_view_as_title(String name) {
    return 'Ask to view as $name';
  }

  @override
  String get plt_view_as_message =>
      'The tenant admin must approve each time. The session is read-only and logged.';

  @override
  String get plt_view_as_send => 'Send request';

  @override
  String get plt_reason_label => 'Reason';

  @override
  String get plt_toast_plan_saved => 'Plan change applied.';

  @override
  String get plt_toast_overrides_saved => 'Overrides saved.';

  @override
  String get plt_toast_suspended => 'Tenant suspended.';

  @override
  String get plt_toast_reactivated => 'Tenant reactivated.';

  @override
  String get plt_toast_view_as_sent => 'Request sent to the tenant admin.';

  @override
  String get plt_nt_title => 'New tenant';

  @override
  String get plt_nt_create => 'Create tenant';

  @override
  String get plt_nt_name => 'Tenant name';

  @override
  String get plt_nt_city => 'City';

  @override
  String get plt_nt_state => 'State code';

  @override
  String get plt_nt_gstin => 'GSTIN (optional)';

  @override
  String get plt_nt_plan => 'Plan';

  @override
  String get plt_nt_cycle => 'Billing';

  @override
  String get plt_nt_trial_days => 'Trial days';

  @override
  String get plt_nt_trial_hint => '0 = paid from today';

  @override
  String get plt_nt_admin_heading => 'First admin';

  @override
  String get plt_nt_admin_name => 'Admin name';

  @override
  String get plt_nt_admin_username => 'Username';

  @override
  String get plt_nt_admin_email => 'Email (optional)';

  @override
  String get plt_nt_admin_phone => 'Phone (optional)';

  @override
  String get plt_nt_outlet_heading => 'First outlet';

  @override
  String get plt_nt_outlet_name => 'Outlet name';

  @override
  String get plt_nt_outlet_code => 'Outlet code';

  @override
  String get plt_nt_timezone => 'Time zone';

  @override
  String get plt_nt_created_title => 'Tenant created';

  @override
  String plt_nt_created_body(String name) {
    return '$name is ready. Send the admin this invite link; it works for 72 hours.';
  }

  @override
  String get plt_nt_invite_label => 'Invite link';

  @override
  String get plt_nt_invite_hint => 'The admin sets a password from this link.';

  @override
  String get plt_plans_title => 'Plans & features';

  @override
  String get plt_history => 'Version history';

  @override
  String get plt_publish => 'Publish plan changes';

  @override
  String get plt_plans_readonly =>
      'You can read plans and rollouts. Only a Super Admin can change them.';

  @override
  String get plt_publish_title => 'Publish plan changes?';

  @override
  String plt_publish_message(String plans) {
    return 'This publishes a new version of: $plans. Existing customers keep their version until renewal and get 30 days notice.';
  }

  @override
  String get plt_publish_confirm => 'Publish';

  @override
  String plt_toast_published(int version) {
    return 'Published. Latest version is $version.';
  }

  @override
  String get plt_toast_addon_saved => 'Add-on saved.';

  @override
  String get plt_custom => 'Custom';

  @override
  String get plt_unlimited => 'Unlimited';

  @override
  String get plt_col_feature_limit => 'Feature / limit';

  @override
  String get plt_price_month => 'Price per month';

  @override
  String get plt_price_year => 'Price per year';

  @override
  String get plt_mode_included => 'Included';

  @override
  String get plt_mode_addon => 'Add-on';

  @override
  String get plt_mode_none => '—';

  @override
  String get plt_price_note =>
      'Price changes apply to new subscriptions and renewals only. Existing customers get 30 days\' notice by email.';

  @override
  String get plt_addons_card => 'Add-ons';

  @override
  String get plt_per_month => 'per month';

  @override
  String get plt_per_year => 'per year';

  @override
  String get plt_history_title => 'Version history';

  @override
  String plt_version(int number) {
    return 'Version $number';
  }

  @override
  String get plt_rollout_title => 'Feature rollout';

  @override
  String get plt_rollout_empty => 'No feature flags yet.';

  @override
  String get plt_flag_label => 'Feature';

  @override
  String get plt_stage_label => 'Stage';

  @override
  String plt_flag_killed(String reason) {
    return 'Killed for everyone. Reason: $reason';
  }

  @override
  String get plt_beta_24h => 'Last 24 h on beta';

  @override
  String plt_beta_rates(String error, String normal, String events) {
    return 'Error rate $error (normal $normal) · $events events';
  }

  @override
  String plt_beta_threshold(String threshold) {
    return 'Auto-rollback if errors go above $threshold';
  }

  @override
  String get plt_unkill => 'Switch back on';

  @override
  String get plt_kill_switch => 'Kill switch';

  @override
  String plt_move_to(String stage) {
    return 'Move to $stage';
  }

  @override
  String plt_kill_title(String flag) {
    return 'Kill $flag for everyone?';
  }

  @override
  String get plt_kill_message =>
      'This turns the feature off for every tenant within 1 minute. It is logged and needs a reason.';

  @override
  String get plt_kill_confirm => 'Kill feature';

  @override
  String get plt_kill_note =>
      'The kill switch turns the feature off for every tenant within 1 minute. It\'s logged and needs a reason.';

  @override
  String plt_toast_stage(String stage) {
    return 'Moved to $stage.';
  }

  @override
  String get plt_toast_killed => 'Feature killed.';

  @override
  String get plt_toast_unkilled => 'Feature switched back on.';

  @override
  String get plt_revenue_title => 'Usage & revenue';

  @override
  String get plt_kpi_mrr => 'MRR';

  @override
  String plt_kpi_mrr_change(String change) {
    return '$change this month';
  }

  @override
  String get plt_kpi_paying => 'Paying tenants';

  @override
  String plt_kpi_paying_delta(String delta) {
    return '$delta this month';
  }

  @override
  String get plt_kpi_trials => 'Trials';

  @override
  String plt_kpi_trials_convert(String pct) {
    return '$pct convert';
  }

  @override
  String get plt_kpi_churn => 'Churn (logo)';

  @override
  String plt_kpi_churn_count(int count) {
    return '$count this month';
  }

  @override
  String get plt_kpi_outlets => 'Outlets live';

  @override
  String plt_kpi_outlets_per(String value) {
    return '$value per tenant';
  }

  @override
  String get plt_mrr_by_month => 'MRR by month';

  @override
  String get plt_mrr_chart_label => 'MRR by month, one bar per month';

  @override
  String get plt_feature_use => 'Feature use (share of tenants)';

  @override
  String get plt_pass_through =>
      'Pass-through costs vs add-on revenue · this month';

  @override
  String get plt_pt_service => 'Service';

  @override
  String get plt_pt_volume => 'Volume';

  @override
  String get plt_pt_cost => 'Our cost';

  @override
  String get plt_pt_billed => 'Billed to tenants';

  @override
  String get plt_pt_margin => 'Margin';

  @override
  String get plt_svc_whatsapp => 'WhatsApp messages';

  @override
  String get plt_svc_ai => 'AI Assistant credits';

  @override
  String get plt_svc_sms => 'SMS fallback';

  @override
  String get plt_invoices_title => 'SaaS invoices';

  @override
  String get plt_invoices_empty => 'No invoices match this filter.';

  @override
  String plt_inv_due(String date) {
    return 'Due $date';
  }

  @override
  String get plt_record_payment => 'Record payment';

  @override
  String get plt_pdf => 'PDF';

  @override
  String plt_toast_payment_recorded(String number) {
    return 'Payment recorded for $number.';
  }

  @override
  String plt_toast_pdf(String file) {
    return 'PDF ready: $file';
  }

  @override
  String plt_pay_title(String number) {
    return 'Record payment · $number';
  }

  @override
  String plt_pay_amount(String amount) {
    return 'Invoice total $amount';
  }

  @override
  String get plt_pay_date => 'Paid on (yyyy-mm-dd)';

  @override
  String get plt_pay_method => 'Method';

  @override
  String get plt_pay_reference => 'Reference (UTR, cheque no.)';

  @override
  String get plt_pay_save => 'Record payment';

  @override
  String get plt_method_bank => 'Bank transfer';

  @override
  String get plt_method_upi => 'UPI';

  @override
  String get plt_method_cheque => 'Cheque';

  @override
  String get plt_method_other => 'Other';

  @override
  String get plt_support_title => 'Tenant health';

  @override
  String plt_p1_incidents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count P1 incidents',
      one: '1 P1 incident',
    );
    return '$_temp0';
  }

  @override
  String plt_tickets_open(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tickets open',
      one: '1 ticket open',
    );
    return '$_temp0';
  }

  @override
  String get plt_support_search_hint => 'Search tenant or ticket';

  @override
  String get plt_support_empty => 'No tenants match.';

  @override
  String get plt_support_pick => 'Pick a tenant to see its health.';

  @override
  String get plt_tickets_heading => 'Ticket queue';

  @override
  String plt_panel_title(String name, String city, int outlets) {
    String _temp0 = intl.Intl.pluralLogic(
      outlets,
      locale: localeName,
      other: '$outlets outlets',
      one: '1 outlet',
    );
    return '$name · $city · $_temp0';
  }

  @override
  String plt_panel_subtitle(String plan, String version, String level) {
    return 'Plan $plan · app $version · access level $level (set by tenant)';
  }

  @override
  String get plt_request_session => 'Request live session';

  @override
  String get plt_sig_error_rate => 'Error rate';

  @override
  String get plt_sig_failed_payments => 'Failed payments';

  @override
  String get plt_sig_devices => 'Devices online';

  @override
  String get plt_sig_sync_backlog => 'Sync backlog';

  @override
  String get plt_live_logs => 'Live logs';

  @override
  String get plt_log_level => 'Level';

  @override
  String get plt_log_warn_error => 'Errors & warnings';

  @override
  String get plt_log_errors => 'Errors only';

  @override
  String get plt_log_all => 'Everything (info and up)';

  @override
  String get plt_log_filter => 'Filter';

  @override
  String get plt_log_filter_hint => 'Filter, e.g. payment';

  @override
  String get plt_logs_empty => 'Nothing to show yet.';

  @override
  String get plt_logs_note =>
      'Names, phone numbers and amounts are masked before they leave the venue. Card data never reaches logs.';

  @override
  String get plt_toast_session_requested => 'Live session requested.';

  @override
  String plt_session_title(String name) {
    return 'Live session for $name';
  }

  @override
  String get plt_session_message =>
      'The tenant admin approves each session. Say why you need it.';

  @override
  String get plt_session_minutes => 'Length';

  @override
  String plt_minutes(int count) {
    return '$count minutes';
  }

  @override
  String get plt_session_allow_actions =>
      'Allow actions (restart, clear print queue, flags)';

  @override
  String get plt_session_send => 'Send request';

  @override
  String plt_session_page_title(String name) {
    return 'Live session · $name';
  }

  @override
  String plt_session_ticket_title(int number, String subject) {
    return 'Ticket #$number · “$subject”';
  }

  @override
  String get plt_act_refresh => 'Refresh config';

  @override
  String get plt_act_refresh_hint => 'Reload printer routing from the server';

  @override
  String get plt_act_clear_queue => 'Clear print queue';

  @override
  String get plt_act_clear_queue_hint => 'Remove stuck or duplicate print jobs';

  @override
  String get plt_act_restart => 'Restart POS app';

  @override
  String get plt_act_restart_hint => 'Open orders are saved first';

  @override
  String get plt_act_verbose => 'Verbose logs for 1 hour';

  @override
  String get plt_act_verbose_hint => 'Allowed by this session';

  @override
  String get plt_act_rollback => 'Roll back feature flag';

  @override
  String get plt_act_rollback_hint => 'Turns the flag off for this tenant only';

  @override
  String get plt_act_run => 'Run';

  @override
  String get plt_act_turn_on => 'Turn on';

  @override
  String get plt_act_roll_back => 'Roll back';

  @override
  String plt_act_confirm_title(String action) {
    return 'Run “$action”?';
  }

  @override
  String get plt_act_confirm_message =>
      'This runs on the tenant’s device and is visible in their access log.';

  @override
  String get plt_flag_key => 'Feature flag';

  @override
  String plt_toast_action_done(String action) {
    return '$action: done.';
  }

  @override
  String get plt_what_happened => 'What happened';

  @override
  String get plt_timeline_empty => 'Nothing logged yet.';

  @override
  String get plt_note_label => 'Add a note';

  @override
  String get plt_note_add => 'Add note';

  @override
  String get plt_close_ticket_title => 'Close the ticket';

  @override
  String get plt_resolution => 'Resolution';

  @override
  String get plt_res_config => 'Fixed by config / flag change';

  @override
  String get plt_res_restart => 'Fixed by restart';

  @override
  String get plt_res_code => 'Needs a code fix';

  @override
  String get plt_customer_message => 'Message to the customer';

  @override
  String get plt_end_session_now => 'End live session now';

  @override
  String get plt_keep_open => 'Keep open';

  @override
  String get plt_close_notify => 'Close ticket & notify';

  @override
  String get plt_close_note =>
      'The customer sees this in Monitoring › Support access log.';

  @override
  String get plt_toast_ticket_closed =>
      'Ticket closed. The customer was notified.';

  @override
  String get plt_end_title => 'End the live session?';

  @override
  String get plt_end_message =>
      'Access stops right away for you and the tenant sees it ended.';

  @override
  String get plt_end_session => 'End session';

  @override
  String get plt_toast_session_ended => 'Session ended.';

  @override
  String plt_banner_waiting(String tenant) {
    return 'Waiting for $tenant to approve this session…';
  }

  @override
  String plt_banner_live(String approver, String device) {
    return 'Live session approved by $approver · $device · logs and actions';
  }

  @override
  String get plt_banner_declined => 'The tenant declined this session.';

  @override
  String get plt_banner_ended => 'This session has ended.';

  @override
  String plt_banner_ends_in(String time) {
    return 'Ends in $time · everything is logged';
  }

  @override
  String get bill_action => 'WhatsApp bill';

  @override
  String get bill_title => 'Send bill on WhatsApp';

  @override
  String get bill_phone => 'Guest\'s mobile number';

  @override
  String bill_phone_on_file(String phone) {
    return 'Leave empty to use the customer\'s number, $phone';
  }

  @override
  String get bill_consent => 'The guest asked for the bill on WhatsApp';

  @override
  String get bill_send => 'Send';

  @override
  String get bill_close => 'Close';

  @override
  String get bill_open_whatsapp => 'Open WhatsApp';

  @override
  String get bill_not_live =>
      'The venue\'s WhatsApp number is not connected yet. Open WhatsApp sends the bill from this device instead.';

  @override
  String get bill_open_failed => 'Could not open WhatsApp on this device.';

  @override
  String bill_sent(String phone) {
    return 'Sending the bill to $phone';
  }

  @override
  String bill_last(String phone, String status) {
    return 'Last sent to $phone: $status';
  }

  @override
  String get bill_status_queued => 'sending';

  @override
  String get bill_status_sent => 'sent';

  @override
  String get bill_status_delivered => 'delivered';

  @override
  String get bill_status_read => 'read';

  @override
  String get bill_status_failed => 'not delivered';

  @override
  String bill_pub_invoice(String number) {
    return 'Invoice $number';
  }

  @override
  String bill_pub_order(String number) {
    return 'Order $number';
  }

  @override
  String bill_pub_table(String name) {
    return 'Table $name';
  }

  @override
  String get bill_pub_paid => 'Paid';

  @override
  String get bill_pub_refunded => 'Refunded';

  @override
  String get bill_pub_cancelled => 'Cancelled';

  @override
  String get bill_pub_subtotal => 'Subtotal';

  @override
  String get bill_pub_discount => 'Discount';

  @override
  String get bill_pub_service => 'Service charge';

  @override
  String get bill_pub_round_off => 'Round off';

  @override
  String get bill_pub_total => 'Total';

  @override
  String get bill_pub_tip => 'Tip';

  @override
  String bill_pub_paid_by(String method) {
    return 'Paid by $method';
  }

  @override
  String get bill_pub_refund => 'Refund';

  @override
  String get bill_pub_cash => 'cash';

  @override
  String get bill_pub_card => 'card';

  @override
  String get bill_pub_other => 'other';

  @override
  String get bill_pub_not_found => 'Bill not found';

  @override
  String get bill_pub_not_found_body =>
      'Check the link in your WhatsApp message, or ask the venue to send it again.';

  @override
  String get bill_pub_error => 'Could not load the bill';

  @override
  String get bill_pub_retry => 'Try again';
}
