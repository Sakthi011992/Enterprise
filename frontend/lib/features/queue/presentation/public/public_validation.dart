/// Pure form rules for the public join page (copy from the MobileQueue board).

/// The digits of a mobile number as typed: spaces, dashes and a `+91` / `91` /
/// `0` prefix are dropped, so "+91 98765 43210" gives "9876543210".
String phoneDigits(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('91')) {
    d = d.substring(2);
  } else if (d.length == 11 && d.startsWith('0')) {
    d = d.substring(1);
  }
  return d;
}

bool isValidMobile(String raw) => phoneDigits(raw).length == 10;

bool isValidName(String raw) => raw.trim().isNotEmpty;

bool isValidPartySize(int size) => size >= 1 && size <= 30;

/// Which fields fail. Empty means the form can be sent.
enum JoinProblem { name, phone, party, consent }

List<JoinProblem> joinProblems({
  required String name,
  required String phone,
  required int partySize,
  required bool consent,
}) =>
    [
      if (!isValidName(name)) JoinProblem.name,
      if (!isValidMobile(phone)) JoinProblem.phone,
      if (!isValidPartySize(partySize)) JoinProblem.party,
      if (!consent) JoinProblem.consent,
    ];

/// Party group used for the quoted wait: A 1-2, B 3-4, C 5+.
String partyGroup(int size) => size <= 2 ? 'A' : (size <= 4 ? 'B' : 'C');
