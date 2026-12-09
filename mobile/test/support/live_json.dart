/// Live game payloads as the server sends them. The player under test is
/// kobe24 (id 1).
library;

Map<String, dynamic> player(int id, String name, {int level = 5}) => {
  'userId': id,
  'displayName': name,
  'level': level,
  'connected': true,
};

final me = player(1, 'kobe24', level: 23);
final shaq = player(2, 'shaq');
final duncan = player(3, 'duncan');

Map<String, dynamic> roomJson({
  int hostUserId = 1,
  String state = 'lobby',
  List<Map<String, dynamic>>? players,
}) => {
  'code': 'ABC234',
  'state': state,
  'hostUserId': hostUserId,
  'categoryId': 10,
  'sportName': 'NFL',
  'categoryName': 'Records & Stats',
  'questionCount': 10,
  'secondsPerQuestion': 15,
  'maxPlayers': 8,
  'players': players ?? [me, shaq],
};

Map<String, dynamic> questionJson({int number = 1}) => {
  'number': number,
  'total': 10,
  'text': 'Who has the most career passing touchdowns?',
  'options': ['Peyton Manning', 'Drew Brees', 'Tom Brady', 'Brett Favre'],
  'timeLimitMs': 15000,
};

Map<String, dynamic> standing(
  int rank,
  int prev,
  int id,
  String name,
  int points,
  int gained, {
  bool correct = true,
  int? picked = 2,
}) => {
  'rank': rank,
  'previousRank': prev,
  'userId': id,
  'displayName': name,
  'points': points,
  'gained': gained,
  'correct': correct,
  'selectedIndex': picked,
};

Map<String, dynamic> resultJson({int number = 1}) => {
  'number': number,
  'total': 10,
  'correctIndex': 2,
  'picks': [0, 1, 2, 0],
  'standings': [
    standing(1, 2, 1, 'kobe24', 186, 86),
    standing(2, 1, 3, 'duncan', 170, 70),
    standing(3, 3, 2, 'shaq', 100, 0, correct: false, picked: 1),
  ],
  'nextInMs': 5000,
};

Map<String, dynamic> final_(
  int rank,
  int id,
  String name,
  int points,
  int correct,
  int xp,
) => {
  'rank': rank,
  'userId': id,
  'displayName': name,
  'points': points,
  'correct': correct,
  'xpEarned': xp,
};

Map<String, dynamic> gameOverJson() => {
  'total': 10,
  'standings': [
    final_(1, 3, 'duncan', 744, 9, 110),
    final_(2, 1, 'kobe24', 700, 8, 100),
    final_(3, 2, 'shaq', 420, 5, 70),
  ],
};
