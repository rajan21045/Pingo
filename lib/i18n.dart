import 'package:material_ui/material_ui.dart';

final appLang = ValueNotifier<String>('en');
const _ne = <String, String>{
  'Home': 'गृह',
  'Activity': 'गतिविधि',
  'Insights': 'विश्लेषण',
  'Profile': 'प्रोफाइल',
  'Quick actions': 'छिटो कार्य',
  'Add expense': 'खर्च थप्नुहोस्',
  'Add income': 'आम्दानी थप्नुहोस्',
  'Budget': 'बजेट',
  'Recent activity': 'हालको गतिविधि',
  'See all': 'सबै हेर्नुहोस्',
  'No recent activity': 'कुनै गतिविधि छैन',
  'Available balance': 'उपलब्ध रकम',
  'Notifications': 'सूचनाहरू',
  'Mark all as read': 'सबै पढिएको मान्नुहोस्',
  'Cancel': 'रद्द',
  'Save': 'सुरक्षित गर्नुहोस्',
  'Add': 'थप्नुहोस्',
  'Delete': 'मेट्नुहोस्',
  'Amount': 'रकम',
  'Expense name': 'खर्चको नाम',
  'Category': 'वर्ग',
  'Food': 'खाना',
  'Transport': 'यातायात',
  'Education': 'शिक्षा',
  'Shopping': 'किनमेल',
  'Bills': 'बिल',
  'Other': 'अन्य',
  'Income': 'आम्दानी',
  'Expenses': 'खर्च',
  'Account': 'खाता',
  'Preferences': 'प्राथमिकता',
  'Personal information': 'व्यक्तिगत विवरण',
  'Security': 'सुरक्षा',
  'Data & privacy': 'डाटा र गोपनीयता',
  'Appearance': 'रूप',
  'Help & support': 'सहायता',
  'Email support': 'इमेल सहायता',
  'Language': 'भाषा',
  'Sign out': 'साइन आउट',
  'Delete account': 'खाता मेट्नुहोस्',
  'Password': 'पासवर्ड',
  'Weekly analysis': 'साप्ताहिक विश्लेषण',
  'Good morning': 'शुभ प्रभात',
  'Good afternoon': 'शुभ दिन',
  'Good evening': 'शुभ सन्ध्या',
  'Income added': 'आम्दानी थपियो',
  'Set budget': 'बजेट तोक्नुहोस्',
  'Savings rate': 'बचत दर',
  'Budget overview': 'बजेट सारांश',
  'All': 'सबै',
  'Expense': 'खर्च',
};

String tr(String s) => appLang.value == 'ne' ? _ne[s] ?? s : s;

class LangScope extends InheritedNotifier<ValueNotifier<String>> {
  LangScope({super.key, required super.child}) : super(notifier: appLang);
  static void watch(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<LangScope>();
}

class T extends StatelessWidget {
  const T(this.s, {super.key, this.style, this.textAlign});
  final String s;
  final TextStyle? style;
  final TextAlign? textAlign;
  @override
  Widget build(BuildContext context) {
    LangScope.watch(context);
    return Text(tr(s), style: style, textAlign: textAlign);
  }
}
