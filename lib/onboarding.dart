import 'package:material_ui/material_ui.dart';
import 'i18n.dart';

String _l(String en, String ne) => appLang.value == 'ne' ? ne : en;

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    final theme = Theme.of(context);
    final steps = [
      (Icons.waving_hand_rounded, _l('Welcome to Pingo', 'Pingo मा स्वागत छ'),
          _l('Know where your money goes. First, pick your language.', 'आफ्नो पैसा कहाँ जान्छ थाहा पाउनुहोस्। पहिले भाषा छान्नुहोस्।')),
      (Icons.add_circle_rounded, _l('1. Add your income', '१. आम्दानी थप्नुहोस्'),
          _l('Tap "Add income" on Home and enter the money you have.', 'गृहमा "आम्दानी थप्नुहोस्" थिचेर रकम लेख्नुहोस्।')),
      (Icons.receipt_long_rounded, _l('2. Record expenses', '२. खर्च लेख्नुहोस्'),
          _l('Tap "Add expense", name it and pick a category. Use the pencil to edit or delete.', '"खर्च थप्नुहोस्" थिचेर नाम र वर्ग छान्नुहोस्। पेन्सिलले सच्याउन वा मेट्न सकिन्छ।')),
      (Icons.insights_rounded, _l('3. Budget and review', '३. बजेट र विश्लेषण'),
          _l('Set a monthly limit with "Budget". Open Insights to see your week.', '"बजेट" बाट मासिक सीमा तोक्नुहोस्। हप्ताको विवरण विश्लेषणमा हेर्नुहोस्।')),
    ];
    final last = _page == steps.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () => Navigator.pop(context), child: Text(_l('Skip', 'छोड्नुहोस्'))),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                for (var i = 0; i < steps.length; i++)
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: Column(children: [
                        CircleAvatar(
                          radius: 64,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(steps[i].$1, size: 64, color: theme.colorScheme.primary),
                        ),
                        const SizedBox(height: 32),
                        Text(steps[i].$2, textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        Text(steps[i].$3, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                        if (i == 0) ...[
                          const SizedBox(height: 24),
                          Wrap(spacing: 12, children: [
                            for (final l in const [('en', 'English'), ('ne', 'नेपाली')])
                              ChoiceChip(
                                label: Text(l.$2),
                                selected: appLang.value == l.$1,
                                onSelected: (_) => appLang.value = l.$1,
                              ),
                          ]),
                        ],
                      ]),
                    ),
                  ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < steps.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                height: 8,
                width: i == _page ? 24 : 8,
                decoration: BoxDecoration(
                  color: i == _page ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () => last
                  ? Navigator.pop(context)
                  : _pages.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
              child: Text(last ? _l('Start using Pingo', 'सुरु गर्नुहोस्') : _l('Next', 'अर्को')),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Home checklist that stays until all three first actions are done.
class GettingStarted extends StatelessWidget {
  const GettingStarted({super.key, required this.done, required this.actions});
  final List<bool> done;
  final List<VoidCallback> actions;

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    final labels = [
      _l('Add your first income', 'पहिलो आम्दानी थप्नुहोस्'),
      _l('Record your first expense', 'पहिलो खर्च लेख्नुहोस्'),
      _l('Set a budget', 'बजेट तोक्नुहोस्'),
    ];
    final count = done.where((d) => d).length;
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Column(children: [
        ListTile(
          title: Text(_l('Getting started ($count/3)', 'सुरुवात ($count/3)'),
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: LinearProgressIndicator(value: count / 3),
        ),
        for (var i = 0; i < 3; i++)
          ListTile(
            dense: true,
            leading: Icon(done[i] ? Icons.check_circle_rounded : Icons.radio_button_unchecked),
            title: Text(labels[i]),
            trailing: done[i] ? null : const Icon(Icons.chevron_right_rounded),
            onTap: done[i] ? null : actions[i],
          ),
      ]),
    );
  }
}
