import 'package:flutter/material.dart';

/// A short swipeable guide. Shown automatically the first time the app is
/// opened, and afterwards from the ? button on the setup screen.
class HelpPage extends StatefulWidget {
  /// First run: the last button says "Get started" instead of "Done".
  final bool firstRun;

  const HelpPage({super.key, this.firstRun = false});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpCard {
  final IconData icon;
  final String title;
  final List<String> points;

  const _HelpCard(this.icon, this.title, this.points);
}

const _cards = [
  _HelpCard(Icons.timer, 'PaddlePacer', [
    'Audible pace feedback for sprint kayak, from an ordinary phone.',
    'Pick an event and a target time. During the run the phone sounds a '
        'tone at each checkpoint: on pace, or behind.',
    'Keep the phone in a dry bag on the deck. No need to look at it.',
  ]),
  _HelpCard(Icons.volume_up, 'The sounds', [
    'Countdown: a short bip at 4 s and 2 s to go, then a long beep: GO.',
    'Single chime: on pace or ahead at that checkpoint.',
    'Two harsh beeps: behind pace.',
    'Rising fanfare: finish. A bigger fanfare: new personal best.',
    'Pick Classic, Bells or Arcade sounds in setup. Try Practice mode '
        '(bottom of the setup screen) to hear them all on land.',
  ]),
  _HelpCard(Icons.tune, 'Setting up', [
    'Event, then pace profile: how your speed should change through the '
        'race. Edit it, or use a study or championship profile, race splits '
        'or one a coach sent you.',
    'Target time, or switch on "Chase my personal best" to race your own '
        'best run.',
    'Feedback every: how often you hear a tone.',
    'On-pace margin: a little leeway so GPS wobble doesn\'t flip the tone.',
    'Set: reps and rest for a hands-free session. Add wind and water '
        'conditions so you can compare later.',
  ]),
  _HelpCard(Icons.kayaking, 'On the water', [
    'Tap Ready to go, then wait for "GPS ready" — outdoors, give it a '
        'minute.',
    'Tap START, put the phone away and sit still on the line during the '
        'countdown.',
    'Moving more than about 3 m in the last 5 s before GO is a FALSE START: '
        'the run is flagged red and can\'t be a personal best.',
    'In a set, everything after the first START is hands-free: the button '
        'turns amber to count down the rest, then the next start runs by '
        'itself.',
    'Mute the pacing tones on the Ready screen to paddle unaided: the run '
        'is still timed and recorded, and you still hear the start and '
        'finish.',
    'The screen stays on while ready; tracking and tones keep going if it '
        'locks.',
  ]),
  _HelpCard(Icons.emoji_events, 'Afterwards', [
    'The trophy button shows the day\'s runs by set: times, a dot per '
        'checkpoint (green on pace, amber behind) and personal bests 🏆.',
    'Share a set as an image for quick review in a chat, or the data files '
        'for analysis.',
    'Send a pace plan or a challenge to a teammate or athlete; they open the '
        'file with PaddlePacer.',
  ]),
  _HelpCard(Icons.info_outline, 'Good to know', [
    'Phone GPS is good to about ±2–4 m: roughly ±0.5 s at race speed. '
        'Feedback every 50 m or more is most reliable; 10 m steps are best '
        'seen as encouragement.',
    'Sprint distances are measured in a straight line from where you '
        'started. 5 km and 10 km follow the path you paddle, or a saved '
        'course: long-press a run that started and finished at the same '
        'mark and choose Save as course. Share a course from setup to give '
        'the whole squad the same line and finish.',
    'Everything stays on your phone. Shared data files include your GPS '
        'track (where you paddled). A shared course is the course line, '
        'so it shows where you paddle, but no times. Images and pace plans '
        'include no location.',
  ]),
];

class _HelpPageState extends State<HelpPage> {
  final _pages = PageController();
  int _page = 0;

  bool get _last => _page == _cards.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_last) {
      Navigator.of(context).pop();
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.firstRun ? 'Welcome' : 'How it works'),
        automaticallyImplyLeading: !widget.firstRun,
        actions: [
          if (widget.firstRun && !_last)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Skip'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (p) => setState(() => _page = p),
                children: [
                  for (final c in _cards)
                    ListView(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                      children: [
                        Icon(
                          c.icon,
                          size: 64,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          c.title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 16),
                        for (final p in c.points)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 7),
                                  child: Icon(
                                    Icons.circle,
                                    size: 7,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    p,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _cards.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _page
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: _next,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: Text(
                  _last ? (widget.firstRun ? 'Get started' : 'Done') : 'Next',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
