import 'package:material_ui/material_ui.dart';
import 'i18n.dart';

typedef Entry = ({DateTime date, double amount, bool income, String category});

String _l(String en, String ne) => appLang.value == 'ne' ? ne : en;
String _npr(double v) => 'NPR ${v.toStringAsFixed(0)}';

class WeeklyReport extends StatefulWidget {
  const WeeklyReport(this.entries, {super.key});
  final List<Entry> entries;
  @override
  State<WeeklyReport> createState() => _WeeklyReportState();
}

class _WeeklyReportState extends State<WeeklyReport> {
  int _back = 0; // weeks before this one
  int? _day;

  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final now = DateTime.now();
    // Weeks run Sunday to Saturday.
    final start = DateTime(now.year, now.month, now.day - now.weekday % 7 - 7 * _back);
    int offset(DateTime d) => DateTime.utc(d.year, d.month, d.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;
    final days = List<double>.filled(7, 0);
    final cats = <String, double>{};
    var income = 0.0, previous = 0.0;
    for (final e in widget.entries) {
      final i = offset(e.date);
      if (i >= 0 && i < 7) {
        if (e.income) {
          income += e.amount;
        } else {
          days[i] += e.amount;
          cats[e.category] = (cats[e.category] ?? 0) + e.amount;
        }
      } else if (i >= -7 && i < 0 && !e.income) {
        previous += e.amount;
      }
    }
    final spent = days.fold(0.0, (a, b) => a + b);
    final top = days.fold(1.0, (a, b) => a > b ? a : b);
    final elapsed = _back == 0 ? now.weekday % 7 + 1 : 7;
    final sorted = cats.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final change = previous == 0 ? null : (spent - previous) / previous * 100;
    final names = appLang.value == 'ne'
        ? ['आइत', 'सोम', 'मंगल', 'बुध', 'बिही', 'शुक्र', 'शनि']
        : ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    final end = DateTime(start.year, start.month, start.day + 6);

    Widget stat(String label, String value, Color color) => Expanded(
      child: Column(children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        FittedBox(child: Text(value, style: TextStyle(fontWeight: FontWeight.w800, color: color))),
      ]),
    );

    return Card(
      color: c.surfaceContainerLow,
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_l('Weekly analysis', 'साप्ताहिक विश्लेषण'),
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Row(children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => setState(() { _back++; _day = null; }),
            ),
            Expanded(child: Text('${start.day}/${start.month} - ${end.day}/${end.month}', textAlign: TextAlign.center)),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: _back == 0 ? null : () => setState(() { _back--; _day = null; }),
            ),
          ]),
          Text(_npr(_day == null ? spent : days[_day!]),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text(
            _day != null
                ? _l('Spent on ${names[_day!]}', '${names[_day!]} को खर्च')
                : change == null
                ? _l('Spent this week', 'यस हप्ताको खर्च')
                : _l('${change.abs().toStringAsFixed(0)}% ${change > 0 ? 'more' : 'less'} than the week before',
                    'अघिल्लो हप्ताभन्दा ${change.abs().toStringAsFixed(0)}% ${change > 0 ? 'बढी' : 'कम'}'),
            textAlign: TextAlign.center,
            style: TextStyle(color: change != null && change > 0 ? c.error : c.primary),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 140,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _day = _day == i ? null : i),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(
                        height: 4 + 108 * days[i] / top,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: _day == null || _day == i ? c.primary : c.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(names[i], style: theme.textTheme.labelSmall),
                    ]),
                  ),
                ),
            ]),
          ),
          const Divider(height: 28),
          Row(children: [
            stat(_l('Income', 'आम्दानी'), _npr(income), const Color(0xFF16A34A)),
            stat(_l('Daily average', 'दैनिक औसत'), _npr(spent / elapsed), c.onSurface),
            stat(_l('Saved', 'बचत'), _npr(income - spent), income >= spent ? c.primary : c.error),
          ]),
          const SizedBox(height: 16),
          if (sorted.isEmpty)
            Text(_l('No expenses in this week yet.', 'यस हप्ता कुनै खर्च छैन।'), textAlign: TextAlign.center)
          else ...[
            Text(_l('Where your money went', 'पैसा कहाँ खर्च भयो'),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final e in sorted) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text(tr(e.key))),
                Text('${_npr(e.value)} · ${(e.value / spent * 100).toStringAsFixed(0)}%'),
              ]),
              const SizedBox(height: 4),
              LinearProgressIndicator(value: e.value / spent, minHeight: 8, borderRadius: BorderRadius.circular(8)),
            ],
          ],
        ]),
      ),
    );
  }
}
