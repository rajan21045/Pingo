import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'dart:convert';
import 'dart:typed_data';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.userName});

  final String userName;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  double _balance = 0;
  bool _balanceVisible = true;
  final List<_Transaction> _transactions = [];
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    _loadSavedData();
    _initializeNotifications();
  }

  String get _storageKey {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    return 'pingo_$uid';
  }

  Future<void> _loadSavedData() async {
    final preferences = await SharedPreferences.getInstance();
    final savedBalance = preferences.getDouble('${_storageKey}_balance');
    final savedTransactions =
        preferences.getStringList('${_storageKey}_transactions') ?? [];

    final transactions = savedTransactions
        .map((item) {
          try {
            final json = jsonDecode(item) as Map<String, dynamic>;
            return _Transaction(
              title: json['title'] as String,
              subtitle: json['subtitle'] as String,
              amount: json['amount'] as String,
              icon: _iconFromName(json['icon'] as String),
              color: Color(json['color'] as int),
              date: json['date'] as String,
            );
          } catch (_) {
            return null;
          }
        })
        .whereType<_Transaction>()
        .toList();

    if (!mounted) return;
    setState(() {
      _balance = savedBalance ?? 0;
      _transactions
        ..clear()
        ..addAll(transactions);
    });
  }

  Future<void> _saveData() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble('${_storageKey}_balance', _balance);
    await preferences.setStringList(
      '${_storageKey}_transactions',
      _transactions
          .map(
            (transaction) => jsonEncode({
              'title': transaction.title,
              'subtitle': transaction.subtitle,
              'amount': transaction.amount,
              'icon': _iconName(transaction.icon),
              'color': transaction.color.toARGB32(),
              'date': transaction.date,
            }),
          )
          .toList(),
    );
  }

  Future<void> _initializeNotifications() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    await _notifications.initialize(
      const InitializationSettings(android: android, iOS: ios),
    );
    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  Future<void> _showNotification(String title, String body) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'pingo_expenses',
        'Pingo expenses',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      details,
    );
  }

  void _showNotificationsSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final notifications = _transactions.take(5).toList();
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Notifications',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (notifications.isEmpty)
                const ListTile(
                  leading: Icon(Icons.notifications_none_rounded),
                  title: Text('You’re all caught up'),
                  subtitle: Text(
                    'New expense and income updates will appear here',
                  ),
                )
              else
                ...notifications.map(
                  (transaction) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: transaction.color.withValues(
                        alpha: 0.12,
                      ),
                      child: Icon(transaction.icon, color: transaction.color),
                    ),
                    title: Text(transaction.title),
                    subtitle: Text(
                      '${transaction.subtitle} · ${transaction.amount}',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showAddMoneyDialog() async {
    final amountText = await showDialog<String>(
      context: context,
      builder: (_) => const _AddMoneyDialog(),
    );
    final amount = double.tryParse(amountText ?? '');

    if (amount == null || amount <= 0) {
      if (!mounted || amountText == null || amountText.isEmpty) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
      return;
    }

    setState(() {
      _balance += amount;
      _transactions.insert(
        0,
        _Transaction(
          title: 'Income added',
          subtitle: 'Money in',
          amount: '+NPR ${_formatAmount(amount)}',
          icon: Icons.arrow_downward_rounded,
          color: const Color(0xFF16A34A),
          date: 'Today',
        ),
      );
    });
    await _saveData();
    await _showNotification(
      'Income added',
      'NPR ${_formatAmount(amount)} was added to Pingo.',
    );
  }

  Future<void> _showAddExpenseDialog() async {
    final result = await showDialog<_ExpenseResult>(
      context: context,
      builder: (_) => const _AddExpenseDialog(),
    );
    if (result == null || !mounted) return;

    setState(() {
      _balance -= result.amount;
      _transactions.insert(
        0,
        _Transaction(
          title: result.title,
          subtitle: result.category,
          amount: '-NPR ${_formatAmount(result.amount)}',
          icon: Icons.arrow_upward_rounded,
          color: const Color(0xFFDC2626),
          date: 'Today',
        ),
      );
    });
    await _saveData();
    await _showNotification(
      'Expense recorded',
      '${result.title}: NPR ${_formatAmount(result.amount)}',
    );
  }

  String _formatAmount(double amount) {
    final parts = amount.toStringAsFixed(2).split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$whole.${parts.last}';
  }

  String _iconName(IconData icon) {
    if (icon == Icons.arrow_downward_rounded) return 'income';
    if (icon == Icons.arrow_upward_rounded) return 'expense';
    return 'receipt';
  }

  IconData _iconFromName(String name) {
    if (name == 'income') return Icons.arrow_downward_rounded;
    if (name == 'expense') return Icons.arrow_upward_rounded;
    return Icons.receipt_long_rounded;
  }

  String get _greeting {
    final hour = TimeOfDay.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            _buildDashboard(context),
            const _PlaceholderPage(
              title: 'Activity',
              icon: Icons.receipt_long_rounded,
            ),
            const _PlaceholderPage(
              title: 'Cards',
              icon: Icons.credit_card_rounded,
            ),
            _ProfilePage(userName: widget.userName),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz_rounded),
            label: 'Activity',
          ),
          NavigationDestination(
            icon: Icon(Icons.credit_card_outlined),
            selectedIcon: Icon(Icons.credit_card_rounded),
            label: 'Cards',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboard(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final firstName = widget.userName
        .split(RegExp(r'[\s._-]+'))
        .first
        .replaceFirstMapped(
          RegExp(r'^.'),
          (match) => match.group(0)!.toUpperCase(),
        );

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Row(
                children: [
                  CircleAvatar(
                    radius: 23,
                    backgroundColor: colors.primaryContainer,
                    child: Text(
                      firstName.isEmpty ? 'P' : firstName[0].toUpperCase(),
                      style: text.titleMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greeting,
                          style: text.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          firstName,
                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _showNotificationsSheet,
                    tooltip: 'Notifications',
                    icon: const Badge(
                      smallSize: 8,
                      child: Icon(Icons.notifications_none_rounded),
                    ),
                  ),
                  IconButton(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    tooltip: 'Sign out',
                    icon: const Icon(Icons.logout_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _BalanceCard(
                balance: _balance,
                visible: _balanceVisible,
                onToggleVisibility: () =>
                    setState(() => _balanceVisible = !_balanceVisible),
              ),
              const SizedBox(height: 20),
              Text(
                'Quick actions',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ActionButton(
                      icon: Icons.receipt_long_rounded,
                      label: 'Add expense',
                      color: Color(0xFF0F766E),
                      onTap: _showAddExpenseDialog,
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: _ActionButton(
                      icon: Icons.add_circle_outline_rounded,
                      label: 'Add income',
                      color: Color(0xFF2563EB),
                      onTap: _showAddMoneyDialog,
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: _ActionButton(
                      icon: Icons.pie_chart_outline_rounded,
                      label: 'Budget',
                      color: Color(0xFF7C3AED),
                      onTap: () => _showNotification(
                        'Pingo',
                        'Budget insights will appear as you record more expenses.',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Recent activity',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _selectedIndex = 1),
                    child: const Text('See all'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          sliver: SliverList.separated(
            itemCount: _transactions.isEmpty ? 1 : _transactions.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, index) {
              if (_transactions.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No recent activity',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              final transaction = _transactions[index];
              return _TransactionTile(transaction: transaction);
            },
          ),
        ),
      ],
    );
  }
}

class _ExpenseResult {
  const _ExpenseResult({
    required this.title,
    required this.category,
    required this.amount,
  });

  final String title;
  final String category;
  final double amount;
}

class _AddExpenseDialog extends StatefulWidget {
  const _AddExpenseDialog();

  @override
  State<_AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<_AddExpenseDialog> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  String _category = 'Food';

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add expense'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('expense-title'),
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Expense name',
                hintText: 'Lunch, bus fare...',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: const [
                DropdownMenuItem(value: 'Food', child: Text('Food')),
                DropdownMenuItem(value: 'Transport', child: Text('Transport')),
                DropdownMenuItem(value: 'Education', child: Text('Education')),
                DropdownMenuItem(value: 'Shopping', child: Text('Shopping')),
                DropdownMenuItem(value: 'Bills', child: Text('Bills')),
                DropdownMenuItem(value: 'Other', child: Text('Other')),
              ],
              onChanged: (value) =>
                  setState(() => _category = value ?? 'Other'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('expense-amount'),
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: 'NPR ',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final title = _titleController.text.trim();
            final amount = double.tryParse(_amountController.text.trim());
            if (title.isEmpty || amount == null || amount <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Enter an expense name and valid amount'),
                ),
              );
              return;
            }
            Navigator.of(context).pop(
              _ExpenseResult(title: title, category: _category, amount: amount),
            );
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _AddMoneyDialog extends StatefulWidget {
  const _AddMoneyDialog();

  @override
  State<_AddMoneyDialog> createState() => _AddMoneyDialogState();
}

class _AddMoneyDialogState extends State<_AddMoneyDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add income'),
      content: TextField(
        key: const Key('add-money-amount'),
        controller: _controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Amount',
          prefixText: 'NPR ',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.visible,
    required this.onToggleVisibility,
  });

  final double balance;
  final bool visible;
  final VoidCallback onToggleVisibility;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final formatted = balance.toStringAsFixed(2);
    final parts = formatted.split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF115E59), Color(0xFF14B8A6)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF115E59).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Available balance',
                style: TextStyle(color: Colors.white70),
              ),
              IconButton(
                onPressed: onToggleVisibility,
                tooltip: visible ? 'Hide balance' : 'Show balance',
                icon: Icon(
                  visible
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: Colors.white.withValues(alpha: 0.9),
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            visible ? 'NPR $whole.${parts.last}' : 'NPR ••••••',
            style: text.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Spacer(),
              const Icon(
                Icons.account_balance_wallet_rounded,
                color: Colors.white,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          height: 92,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Transaction {
  const _Transaction({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.icon,
    required this.color,
    required this.date,
  });

  final String title;
  final String subtitle;
  final String amount;
  final IconData icon;
  final Color color;
  final String date;
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.transaction});

  final _Transaction transaction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isIncome = transaction.amount.startsWith('+');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: transaction.color.withValues(alpha: 0.12),
            child: Icon(transaction.icon, color: transaction.color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${transaction.subtitle} · ${transaction.date}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Text(
            transaction.amount,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: isIncome ? const Color(0xFF16A34A) : colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({required this.userName});

  final String userName;

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  late String _displayName;
  Uint8List? _photoBytes;

  FirebaseAuth? get _auth {
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _displayName = widget.userName;
    _loadPhoto();
  }

  Future<void> _loadPhoto() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString('pingo_${uid}_profile_photo');
    if (encoded == null || !mounted) return;
    setState(() => _photoBytes = base64Decode(encoded));
  }

  Future<void> _pickPhoto() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 82,
    );
    if (image == null || !mounted) return;
    final bytes = await image.readAsBytes();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        'pingo_${uid}_profile_photo',
        base64Encode(bytes),
      );
    }
    if (!mounted) return;
    setState(() => _photoBytes = bytes);
  }

  String get _initials {
    final parts = _displayName
        .trim()
        .split(RegExp(r'[\s._-]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _editName() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _EditNameDialog(initialName: _displayName),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;

    try {
      await _auth?.currentUser?.updateDisplayName(name.trim());
      await _auth?.currentUser?.reload();
      if (!mounted) return;
      setState(() => _displayName = name.trim());
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update your profile')),
      );
    }
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$feature settings coming soon')));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final user = _auth?.currentUser;
    final email = user?.email ?? 'No email connected';

    return KeyedSubtree(
      key: const Key('profile-page'),
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Text(
                  'Profile',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          CircleAvatar(
                            radius: 48,
                            backgroundColor: colors.primaryContainer,
                            backgroundImage: _photoBytes == null
                                ? null
                                : MemoryImage(_photoBytes!),
                            child: _photoBytes == null
                                ? Text(
                                    _initials,
                                    style: text.headlineMedium?.copyWith(
                                      color: colors.onPrimaryContainer,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  )
                                : null,
                          ),
                          Positioned(
                            right: -4,
                            bottom: -2,
                            child: Material(
                              color: colors.primary,
                              shape: const CircleBorder(),
                              child: IconButton(
                                key: const Key('edit-profile-photo'),
                                tooltip: 'Change profile photo',
                                onPressed: _pickPhoto,
                                icon: Icon(
                                  Icons.photo_camera_rounded,
                                  size: 18,
                                  color: colors.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _displayName,
                        textAlign: TextAlign.center,
                        style: text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        style: text.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Account',
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                _ProfileMenu(
                  children: [
                    _ProfileMenuTile(
                      icon: Icons.person_outline_rounded,
                      title: 'Personal information',
                      onTap: _editName,
                    ),
                    _ProfileMenuTile(
                      icon: Icons.lock_outline_rounded,
                      title: 'Security',
                      onTap: () => _showComingSoon('Security'),
                    ),
                    _ProfileMenuTile(
                      icon: Icons.account_balance_rounded,
                      title: 'Payment methods',
                      onTap: () => _showComingSoon('Payment methods'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Preferences',
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                _ProfileMenu(
                  children: [
                    _ProfileMenuTile(
                      icon: Icons.notifications_none_rounded,
                      title: 'Notifications',
                      onTap: () => _showComingSoon('Notifications'),
                    ),
                    _ProfileMenuTile(
                      icon: Icons.palette_outlined,
                      title: 'Appearance',
                      onTap: () => _showComingSoon('Appearance'),
                    ),
                    _ProfileMenuTile(
                      icon: Icons.help_outline_rounded,
                      title: 'Help & support',
                      onTap: () => _showComingSoon('Help & support'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  key: const Key('profile-sign-out'),
                  onPressed: () => _auth?.signOut(),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    minimumSize: const Size.fromHeight(52),
                    side: BorderSide(
                      color: colors.error.withValues(alpha: 0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit name'),
      content: TextField(
        key: const Key('edit-profile-name-field'),
        controller: _controller,
        textCapitalization: TextCapitalization.words,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Display name'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _ProfileMenu extends StatelessWidget {
  const _ProfileMenu({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 62, color: colors.outlineVariant),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _ProfileMenuTile extends StatelessWidget {
  const _ProfileMenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: colors.surfaceContainerHighest,
        child: Icon(icon, size: 19, color: colors.onSurfaceVariant),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: colors.onSurfaceVariant,
      ),
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: colors.primary),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ],
      ),
    );
  }
}
