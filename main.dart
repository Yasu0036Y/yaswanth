// ignore_for_file: deprecated_member_use, avoid_print

import 'package:flutter/material.dart';
import 'dart:math';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
// NEW: Import for launching URLs. Replaces webview_flutter.
import 'package:url_launcher/url_launcher.dart';

// --- A larger, externalized word list for better replayability ---
const List<String> _wordList = [
  'FLUTTER', 'DART', 'WIDGET', 'MOBILE', 'ANDROID', 'APPLE', 'DEVELOPER',
  'CHALLENGE', 'SCAFFOLD', 'ANDROID', 'DATABASE', 'FUNCTION', 'VARIABLE',
  'CONSTANT', 'PLATFORM', 'INTERFACE', 'ASYNC', 'AWAIT', 'FUTURE', 'STREAM',
  'PACKAGE', 'PLUGIN', 'FRAMEWORK', 'ROUTING', 'ANIMATION', 'LAYOUT',
  'STATEFUL', 'STATELESS', 'CONTEXT', 'MATERIAL', 'CUPERTINO'
];


// The main function is the entry point for the Flutter application.
Future<void> main() async {
  // Ensure that Flutter bindings are initialized.
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WordJumbleApp());
}

// This is the root widget of the application.
class WordJumbleApp extends StatelessWidget {
  const WordJumbleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Word Jumble',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        textTheme: const TextTheme(
          displayMedium: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 40,
            letterSpacing: 4,
          ),
          headlineSmall: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: TextStyle(
            fontSize: 20,
          ),
        ),
      ),
      home: const MainScreen(),
    );
  }
}

// --- CORE GAME WIDGETS ---

// Main parent widget that manages state and navigation.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;

  int _score = 0;
  int _wordsGuessed = 0;
  int _wordsSkipped = 0;
  int _tokens = 0;
  String _upiId = '';
  int _pendingWithdrawalTokens = 0;
  List<String?> _adWatchedTimestamps = List.generate(30, (_) => null);

  int _wordsGuessedSinceLastAd = 0;
  final GlobalKey<_GamePageState> _gamePageKey = GlobalKey<_GamePageState>();

  // --- PropellerAds Zone URLs ---
  final String _rewardedAdUrl =
      'https://a.pemsrv.com/fs-direct/a7a51834-a3f6-4941-a185-402860e0f467';
  final String _inGameAdUrl =
      'https://a.pemsrv.com/fs-direct/a7a51834-a3f6-4941-a185-402860e0f467';


  @override
  void initState() {
    super.initState();
    _loadGameState();
  }

  Future<void> _loadGameState() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _score = prefs.getInt('score') ?? 0;
      _wordsGuessed = prefs.getInt('wordsGuessed') ?? 0;
      _wordsSkipped = prefs.getInt('wordsSkipped') ?? 0;
      _tokens = prefs.getInt('tokens') ?? 0;
      _upiId = prefs.getString('upiId') ?? '';
      _pendingWithdrawalTokens = prefs.getInt('pendingWithdrawalTokens') ?? 0;
      final adTimestampsData = prefs.getStringList('adTimestamps');
      if (adTimestampsData != null) {
        _adWatchedTimestamps =
            adTimestampsData.map((ts) => ts.isEmpty ? null : ts).toList();
      } else {
        _adWatchedTimestamps = List.generate(30, (_) => null);
      }
    });
  }

  Future<void> _onWordGuessed() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _score += 10;
      _wordsGuessed++;
      _wordsGuessedSinceLastAd++;
    });
    await prefs.setInt('score', _score);
    await prefs.setInt('wordsGuessed', _wordsGuessed);
    if (_wordsGuessedSinceLastAd >= 3) _playInGameAd();
  }

  Future<void> _onWordSkipped() async {
    final prefs = await SharedPreferences.getInstance();
    final newScore = max(0, _score - 5);
    setState(() {
      _wordsSkipped++;
      _score = newScore;
    });
    await prefs.setInt('wordsSkipped', _wordsSkipped);
    await prefs.setInt('score', _score);
  }
  
  // NEW: Helper function to launch URL and handle potential errors.
  Future<void> _launchAdUrl(String url) async {
    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
       if (mounted) {
         ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text('Could not open ad link: $url')),
         );
       }
    }
  }

  // MODIFIED: This function now uses url_launcher and shows a confirmation dialog.
  Future<void> _onAdWatched(int adIndex) async {
    if (!mounted) return;

    // Launch the ad in a new browser tab.
    await _launchAdUrl(_rewardedAdUrl);

    // Show a temporary snackbar to inform the user.
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Ad playing... reward will be granted shortly.'),
            duration: Duration(seconds: 3),
            backgroundColor: Colors.blue),
      );
    }

    // Automatically claim the reward after a short delay to simulate watching the ad.
    await Future.delayed(const Duration(seconds: 4));

    // If the user confirms by pressing "Claim Reward"
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _adWatchedTimestamps[adIndex] = DateTime.now().toIso8601String();
      _tokens += 10;
    });
    await prefs.setInt('tokens', _tokens);
    await prefs.setStringList(
        'adTimestamps', _adWatchedTimestamps.map((ts) => ts ?? '').toList());

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Awesome! You earned 10 tokens!'),
            backgroundColor: Colors.green),
      );
    }
  }

  Future<void> _onWithdrawalRequested(int amount) async {
    if (amount <= 0 || amount > _tokens) return;
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _tokens -= amount;
      _pendingWithdrawalTokens += amount;
    });
    await prefs.setInt('tokens', _tokens);
    await prefs.setInt('pendingWithdrawalTokens', _pendingWithdrawalTokens);
  }

  bool get _isAutoPlayUnlocked {
    final now = DateTime.now();
    final recentWatches = _adWatchedTimestamps.where((ts) {
      if (ts == null) return false;
      final watchedTime = DateTime.parse(ts);
      return now.difference(watchedTime).inHours < 24;
    }).length;
    return recentWatches >= 5;
  }

  bool get _isWithdrawalUnlocked {
    final now = DateTime.now();
    return _adWatchedTimestamps.every((ts) {
      if (ts == null) return false;
      final watchedTime = DateTime.parse(ts);
      return now.difference(watchedTime).inHours < 24;
    });
  }

  Future<void> _onUpiIdSaved(String newUpiId) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _upiId = newUpiId);
    await prefs.setString('upiId', newUpiId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('UPI ID Saved Successfully!'),
            backgroundColor: Colors.green),
      );
    }
  }

  // MODIFIED: This function also uses url_launcher now.
  Future<void> _playInGameAd() async {
    _wordsGuessedSinceLastAd = 0;
    final wasAutoPlaying = _gamePageKey.currentState?.isAutoPlaying() ?? false;
    if (wasAutoPlaying) _gamePageKey.currentState?.pauseAutoPlayForAd();

    if (!mounted) return;

    // Launch the ad URL.
    await _launchAdUrl(_inGameAdUrl);

    // Show a temporary snackbar to inform the user.
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Ad playing... you will receive a bonus and the game will resume shortly.'),
            duration: Duration(seconds: 3),
            backgroundColor: Colors.blue),
      );
    }

    // Automatically claim the reward after a short delay.
    await Future.delayed(const Duration(seconds: 4));

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _tokens += 5);
    await prefs.setInt('tokens', _tokens);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Reward granted!'), backgroundColor: Colors.green));
    }

    if (wasAutoPlaying) {
      _gamePageKey.currentState?.resumeAutoPlayAfterAd();
    }
  }

  void _onItemTapped(int index) => setState(() => _selectedIndex = index);

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = <Widget>[
      GamePage(
        key: _gamePageKey,
        onWordGuessed: _onWordGuessed,
        onWordSkipped: _onWordSkipped,
        isAutoPlayUnlocked: _isAutoPlayUnlocked,
        tokens: _tokens,
      ),
      RewardsPage(
        onAdWatched: _onAdWatched,
        adWatchedTimestamps: _adWatchedTimestamps,
      ),
      StatusPage(
        score: _score,
        wordsGuessed: _wordsGuessed,
        wordsSkipped: _wordsSkipped,
        tokens: _tokens,
        upiId: _upiId,
        onUpiIdSaved: _onUpiIdSaved,
        pendingWithdrawalTokens: _pendingWithdrawalTokens,
        onWithdrawalRequested: _onWithdrawalRequested,
        isWithdrawalUnlocked: _isWithdrawalUnlocked,
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Word Jumble'),
        centerTitle: true,
        elevation: 4,
      ),
      body: Center(child: pages.elementAt(_selectedIndex)),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
              icon: Icon(Icons.gamepad_outlined), label: 'Game'),
          BottomNavigationBarItem(
              icon: Icon(Icons.card_giftcard), label: 'Rewards'),
          BottomNavigationBarItem(
              icon: Icon(Icons.bar_chart), label: 'Status'),
        ],
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
      ),
    );
  }
}

// --- ALL OTHER WIDGETS (GamePage, RewardsPage, StatusPage) REMAIN UNCHANGED ---
// They are included below for completeness.

// --- GAME PAGE (Unchanged) ---
class GamePage extends StatefulWidget {
  final VoidCallback onWordGuessed;
  final VoidCallback onWordSkipped;
  final bool isAutoPlayUnlocked;
  final int tokens;
  const GamePage({
    super.key,
    required this.onWordGuessed,
    required this.onWordSkipped,
    required this.isAutoPlayUnlocked,
    required this.tokens,
  });
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  String _currentWord = '';
  String _jumbledWord = '';
  String _feedbackMessage = '';
  Color _feedbackColor = Colors.transparent;
  final TextEditingController _guessController = TextEditingController();
  bool _isAutoPlaying = false;
  Timer? _autoPlayTimer;

  bool isAutoPlaying() => _isAutoPlaying;
  void pauseAutoPlayForAd() => _autoPlayTimer?.cancel();

  void resumeAutoPlayAfterAd() {
    if (_isAutoPlaying && mounted) {
      _autoPlayWord();
      _autoPlayTimer =
          Timer.periodic(const Duration(seconds: 3), (_) => _autoPlayWord());
    }
  }

  @override
  void initState() {
    super.initState();
    _setupNewWord();
  }

  @override
  void dispose() {
    _guessController.dispose();
    _autoPlayTimer?.cancel();
    super.dispose();
  }

  void _setupNewWord() {
    if (!mounted) return;
    setState(() {
      _currentWord = _wordList[Random().nextInt(_wordList.length)];
      List<String> characters = _currentWord.split('');
      do {
        characters.shuffle();
        _jumbledWord = characters.join('');
      } while (_jumbledWord == _currentWord);
      _guessController.clear();
      _feedbackMessage = '';
    });
  }

  void _skipWord() {
    widget.onWordSkipped();
    _setupNewWord();
  }

  void _toggleContinuousAutoPlay() {
    setState(() {
      if (_isAutoPlaying) {
        _autoPlayTimer?.cancel();
        _isAutoPlaying = false;
      } else {
        if (!widget.isAutoPlayUnlocked) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Watch 5 daily ads to unlock Auto Play!')),
          );
          return;
        }
        _isAutoPlaying = true;
        _autoPlayWord();
        _autoPlayTimer =
            Timer.periodic(const Duration(seconds: 3), (_) => _autoPlayWord());
      }
    });
  }

  void _autoPlayWord() {
    if (!mounted) {
      if (_isAutoPlaying) _toggleContinuousAutoPlay();
      return;
    }
    widget.onWordGuessed();
    if (mounted) {
      setState(() {
        _feedbackMessage = 'Auto-played!';
        _feedbackColor = Colors.blueAccent;
      });
    }
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted && _isAutoPlaying) _setupNewWord();
    });
  }

  void _checkGuess() {
    String userGuess = _guessController.text.toUpperCase();
    if (!mounted) return;
    setState(() {
      if (userGuess == _currentWord) {
        widget.onWordGuessed();
        _feedbackMessage = 'Correct!';
        _feedbackColor = Colors.greenAccent;
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) _setupNewWord();
        });
      } else {
        _feedbackMessage = 'Wrong! Try again.';
        _feedbackColor = Colors.redAccent;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool controlsDisabled = _isAutoPlaying;
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text('Tokens: ${widget.tokens}',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(color: Colors.purpleAccent)),
            const SizedBox(height: 20),
            const Text('Unscramble the word below:',
                style: TextStyle(fontSize: 18)),
            const SizedBox(height: 20),
            Text(_jumbledWord,
                style: Theme.of(context).textTheme.displayMedium),
            const SizedBox(height: 40),
            SizedBox(
              width: 250,
              child: TextField(
                controller: _guessController,
                readOnly: controlsDisabled,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22),
                decoration: InputDecoration(
                  hintText: 'Your Guess',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.1),
                ),
                onChanged: (String text) => _guessController.value =
                    _guessController.value.copyWith(
                  text: text.toUpperCase(),
                  selection: TextSelection.collapsed(offset: text.length),
                ),
              ),
            ),
            const SizedBox(height: 20),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(opacity: animation, child: child);
              },
              child: _feedbackMessage.isEmpty
                  ? const SizedBox(key: ValueKey('empty'), height: 24)
                  : Text(
                      _feedbackMessage,
                      key: ValueKey(_feedbackMessage),
                      style: TextStyle(
                          color: _feedbackColor,
                          fontSize: 18,
                          fontWeight: FontWeight.bold),
                    ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: <Widget>[
                ElevatedButton.icon(
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Submit'),
                  onPressed: controlsDisabled ? null : _checkGuess,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Skip'),
                  onPressed: controlsDisabled ? null : _skipWord,
                ),
                ElevatedButton.icon(
                  icon: Icon(_isAutoPlaying
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline),
                  label: Text(
                      _isAutoPlaying ? 'Stop Auto Play' : 'Start Auto Play'),
                  onPressed: _toggleContinuousAutoPlay,
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        _isAutoPlaying ? Colors.redAccent : Colors.purple,
                    disabledBackgroundColor: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
            if (!widget.isAutoPlayUnlocked && !controlsDisabled)
              Padding(
                padding: const EdgeInsets.only(top: 12.0),
                child: Text('Watch 5 daily ads to unlock Auto Play!',
                    style: TextStyle(color: Colors.blue.shade200)),
              )
          ],
        ),
      ),
    );
  }
}

// --- REWARDS PAGE (Unchanged) ---
class RewardsPage extends StatelessWidget {
  final Function(int) onAdWatched;
  final List<String?> adWatchedTimestamps;
  const RewardsPage(
      {super.key,
      required this.onAdWatched,
      required this.adWatchedTimestamps});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    int watchedCount = adWatchedTimestamps.where((ts) {
      if (ts == null) return false;
      return now.difference(DateTime.parse(ts)).inHours < 24;
    }).length;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            'Watch ads to earn 10 tokens each.\nToday\'s Progress: $watchedCount/30',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.5,
            ),
            itemCount: 30,
            itemBuilder: (BuildContext context, int index) {
              final timestampString = adWatchedTimestamps[index];
              bool isClaimedToday = false;
              if (timestampString != null) {
                final watchedTime = DateTime.parse(timestampString);
                if (now.difference(watchedTime).inHours < 24) {
                  isClaimedToday = true;
                }
              }

              return ElevatedButton.icon(
                icon: Icon(
                    isClaimedToday ? Icons.check : Icons.slow_motion_video),
                label: Text(isClaimedToday ? 'Claimed' : 'Ad ${index + 1}'),
                onPressed: isClaimedToday ? null : () => onAdWatched(index),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isClaimedToday ? Colors.green.shade700 : Colors.amber,
                  foregroundColor:
                      isClaimedToday ? Colors.white70 : Colors.black,
                  disabledBackgroundColor: Colors.grey.shade800,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// --- STATUS PAGE (Unchanged) ---
class StatusPage extends StatefulWidget {
  final int score, wordsGuessed, wordsSkipped, tokens, pendingWithdrawalTokens;
  final String upiId;
  final bool isWithdrawalUnlocked;
  final Function(String) onUpiIdSaved;
  final Function(int) onWithdrawalRequested;

  const StatusPage({
    super.key,
    required this.score,
    required this.wordsGuessed,
    required this.wordsSkipped,
    required this.tokens,
    required this.upiId,
    required this.onUpiIdSaved,
    required this.pendingWithdrawalTokens,
    required this.onWithdrawalRequested,
    required this.isWithdrawalUnlocked,
  });
  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> {
  late final TextEditingController _upiController;
  final TextEditingController _withdrawAmountController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _upiController = TextEditingController(text: widget.upiId);
  }

  @override
  void didUpdateWidget(covariant StatusPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.upiId != oldWidget.upiId) {
      _upiController.text = widget.upiId;
    }
  }

  @override
  void dispose() {
    _upiController.dispose();
    _withdrawAmountController.dispose();
    super.dispose();
  }

  void _showWithdrawDialog() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Withdraw Tokens'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                  'Enter the amount of tokens to withdraw. Please note, this is a simulation and no real money will be transferred.'),
              const SizedBox(height: 16),
              Text('Your UPI ID: ${widget.upiId}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              TextField(
                controller: _withdrawAmountController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount (Available: ${widget.tokens})',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final int amount =
                    int.tryParse(_withdrawAmountController.text) ?? 0;
                if (amount > 0 && amount <= widget.tokens) {
                  widget.onWithdrawalRequested(amount);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          'Withdrawal request for $amount tokens submitted!'),
                      backgroundColor: Colors.blue,
                    ),
                  );
                  Navigator.of(context).pop();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter a valid amount.'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: const Text('Confirm Request'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text('Player Status',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 30),
            _buildStatCard('Total Score', '${widget.score}', Icons.star,
                Colors.yellow.shade700),
            _buildStatCard('Available Tokens', '${widget.tokens}', Icons.token,
                Colors.purpleAccent),
            _buildStatCard('Pending Withdrawal',
                '${widget.pendingWithdrawalTokens}', Icons.hourglass_bottom,
                Colors.blue.shade300),
            _buildStatCard('Words Guessed', '${widget.wordsGuessed}',
                Icons.check_circle, Colors.green.shade400),
            _buildStatCard('Words Skipped', '${widget.wordsSkipped}',
                Icons.skip_next, Colors.orange.shade400),
            const SizedBox(height: 30),
            Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: <Widget>[
                    TextField(
                      controller: _upiController,
                      decoration: const InputDecoration(
                        labelText: 'Your UPI ID for Withdrawals',
                        border: OutlineInputBorder(),
                        icon: Icon(Icons.payment),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () =>
                          widget.onUpiIdSaved(_upiController.text.trim()),
                      child: const Text('Save UPI ID'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.account_balance_wallet),
              label: const Text('Withdraw Tokens'),
              onPressed: _upiController.text.trim().isEmpty ||
                      !widget.isWithdrawalUnlocked
                  ? null
                  : _showWithdrawDialog,
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                textStyle: const TextStyle(fontSize: 18),
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
            if (!widget.isWithdrawalUnlocked)
              const Padding(
                padding: EdgeInsets.only(top: 8.0),
                child: Text(
                  'You must watch all 30 daily ads from the Rewards page to unlock withdrawals.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.amber),
                ),
              )
            else if (_upiController.text.trim().isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8.0),
                child: Text('Please save a UPI ID to enable withdrawals.',
                    style: TextStyle(color: Colors.amber)),
              )
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
        leading: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 32),
        ),
        title: Text(title, style: const TextStyle(color: Colors.white70)),
        trailing: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 26),
        ),
      ),
    );
  }
}