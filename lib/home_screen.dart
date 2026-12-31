import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'extras.dart';
import 'i18n.dart';
import 'onboarding.dart';
import 'weekly.dart';

import 'dart:convert';
import 'dart:typed_data';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.userName,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final String userName;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  double _balance = 0;
  bool _balanceVisible = true;
  bool _isLoading = true;
  String? _loadError;
  final List<_Transaction> _transactions = [];
  final List<_Budget> _budgets = [];
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    _loadSavedData();
    _initializeNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() => _readAt = prefs.getInt('${_storageKey}_read_at') ?? 0);
      if (prefs.getBool('${_storageKey}_onboarded') != true) {
        await _openGuide();
        await prefs.setBool('${_storageKey}_onboarded', true);
        await prefs.setString('pingo_lang', appLang.value);
      }
    });
  }

  Future<void> _openGuide() => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const OnboardingScreen()));

  int _readAt = 0;
  bool get _hasUnread =>
      _transactions.take(5).any((t) => (t.createdAt ?? 0) > _readAt);

  String get _storageKey {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    return 'pingo_$uid';
  }

  Future<void> _loadSavedData() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final savedBalance = preferences.getDouble('${_storageKey}_balance');
      final savedTransactions =
          preferences.getStringList('${_storageKey}_transactions') ?? [];
      final savedBudgets =
          preferences.getStringList('${_storageKey}_budgets') ?? [];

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
              createdAt: json['createdAt'] as int?,
            );
          } catch (_) {
            return null;
          }
        })
        .whereType<_Transaction>()
        .toList();
    final budgets = savedBudgets
        .map((item) {
          try {
            final json = jsonDecode(item) as Map<String, dynamic>;
            return _Budget(
              category: json['category'] as String,
              amount: (json['amount'] as num).toDouble(),
            );
          } catch (_) {
            return null;
          }
        })
        .whereType<_Budget>()
        .toList();

      if (!mounted) return;
      setState(() {
        _balance = savedBalance ?? 0;
        _transactions
          ..clear()
          ..addAll(transactions);
        _budgets
          ..clear()
          ..addAll(budgets);
        _isLoading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Could not load saved data';
      });
    }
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
              'createdAt': transaction.createdAt,
            }),
          )
          .toList(),
    );
    await preferences.setStringList(
      '${_storageKey}_budgets',
      _budgets
          .map(
            (budget) => jsonEncode({
              'category': budget.category,
              'amount': budget.amount,
            }),
          )
          .toList(),
    );
  }

  void _showUndo({
    required double previousBalance,
    required List<_Transaction> previousTransactions,
    required List<_Budget> previousBudgets,
    required String message,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            setState(() {
              _balance = previousBalance;
              _transactions
                ..clear()
                ..addAll(previousTransactions);
              _budgets
                ..clear()
                ..addAll(previousBudgets);
            });
            _saveData();
          },
        ),
      ),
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
      isScrollControlled: true,
      builder: (sheetContext) {
        final notifications = _transactions.take(5).toList();
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.78,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              T('Notifications',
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
                    title: T(transaction.title),
                    subtitle: Text(
                      '${transaction.subtitle} · ${transaction.amount}',
                    ),
                  ),
                ),
              if (_hasUnread)
                FilledButton(
                  onPressed: () async {
                    final now = DateTime.now().millisecondsSinceEpoch;
                    setState(() => _readAt = now);
                    Navigator.pop(sheetContext);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setInt('${_storageKey}_read_at', now);
                  },
                  child: const T('Mark all as read'),
                ),
            ],
              ),
            ),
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

    final previousBalance = _balance;
    final previousTransactions = List<_Transaction>.of(_transactions);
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
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    });
    await _saveData();
    _showUndo(
      previousBalance: previousBalance,
      previousTransactions: previousTransactions,
      previousBudgets: List<_Budget>.of(_budgets),
      message: 'Income added',
    );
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

    final previousBalance = _balance;
    final previousTransactions = List<_Transaction>.of(_transactions);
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
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    });
    await _saveData();
    _showUndo(
      previousBalance: previousBalance,
      previousTransactions: previousTransactions,
      previousBudgets: List<_Budget>.of(_budgets),
      message: 'Expense recorded',
    );
    await _showNotification(
      'Expense recorded',
      '${result.title}: NPR ${_formatAmount(result.amount)}',
    );
  }

  Future<void> _showAddBudgetDialog() async {
    final result = await showDialog<_BudgetResult>(
      context: context,
      builder: (_) => const _AddBudgetDialog(),
    );
    if (result == null || !mounted) return;

    final previousBudgets = List<_Budget>.of(_budgets);
    setState(() {
      _budgets.removeWhere((budget) => budget.category == result.category);
      _budgets.add(_Budget(category: result.category, amount: result.amount));
    });
    await _saveData();
    _showUndo(
      previousBalance: _balance,
      previousTransactions: List<_Transaction>.of(_transactions),
      previousBudgets: previousBudgets,
      message: 'Budget updated',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${result.category} budget set to NPR ${_formatAmount(result.amount)}',
        ),
      ),
    );
  }

  Future<void> _editBudget(_Budget budget) async {
    final controller =
        TextEditingController(text: budget.amount.toStringAsFixed(2));
    final amountText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Disposer(controllers: [controller], child: AlertDialog(
        title: Text('Edit ${budget.category} budget'),
        content: TextField(
          key: const Key('edit-budget-amount'),
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Budget amount',
            prefixText: 'NPR ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const T('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const T('Save'),
          ),
        ],
      )),
    );
    final amount = double.tryParse(amountText ?? '');
    if (amount == null || amount <= 0 || !mounted) return;
    final previousBudgets = List<_Budget>.of(_budgets);
    setState(() {
      final index =
          _budgets.indexWhere((item) => item.category == budget.category);
      if (index >= 0) {
        _budgets[index] = _Budget(category: budget.category, amount: amount);
      }
    });
    await _saveData();
    _showUndo(
      previousBalance: _balance,
      previousTransactions: List<_Transaction>.of(_transactions),
      previousBudgets: previousBudgets,
      message: '${budget.category} budget updated',
    );
  }

  Future<void> _editTransaction(_Transaction transaction) async {
    final isIncome = transaction.amount.startsWith('+');
    final amount = double.tryParse(
          transaction.amount.replaceAll(RegExp(r'[^\d.]'), ''),
        ) ??
        0;
    final amountController =
        TextEditingController(text: amount.toStringAsFixed(2));
    final titleController =
        TextEditingController(text: isIncome ? 'Income' : transaction.title);
    String category = transaction.subtitle;

    final result = await showDialog<_EditTransactionResult>(
      context: context,
      builder: (dialogContext) => Disposer(controllers: [amountController, titleController], child: StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isIncome ? 'Edit income' : 'Edit expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isIncome)
                  TextField(
                    key: const Key('edit-expense-title'),
                    controller: titleController,
                    decoration: const InputDecoration(label: T('Expense name')),
                  ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('edit-transaction-amount'),
                  controller: amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    label: T('Amount'),
                    prefixText: 'NPR ',
                  ),
                ),
                if (!isIncome) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(label: T('Category')),
                    items: const [
                      DropdownMenuItem(value: 'Food', child: T('Food')),
                      DropdownMenuItem(
                        value: 'Transport',
                        child: T('Transport'),
                      ),
                      DropdownMenuItem(
                        value: 'Education',
                        child: T('Education'),
                      ),
                      DropdownMenuItem(
                        value: 'Shopping',
                        child: T('Shopping'),
                      ),
                      DropdownMenuItem(value: 'Bills', child: T('Bills')),
                      DropdownMenuItem(value: 'Other', child: T('Other')),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => category = value ?? 'Other'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext,
                  const _EditTransactionResult(title: '', category: '', amount: -1)),
              child: const T('Delete'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const T('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final newAmount =
                    double.tryParse(amountController.text.trim());
                if (newAmount == null || newAmount <= 0) return;
                Navigator.pop(
                  dialogContext,
                  _EditTransactionResult(
                    title: titleController.text.trim(),
                    category: category,
                    amount: newAmount,
                  ),
                );
              },
              child: const T('Save'),
            ),
          ],
        ),
      )),
    );
    if (result == null || !mounted) return;

    final previousBalance = _balance;
    final previousTransactions = List<_Transaction>.of(_transactions);
    if (result.amount < 0) {
      setState(() {
        _balance += isIncome ? -amount : amount;
        _transactions.remove(transaction);
      });
      await _saveData();
      if (!mounted) return;
      _showUndo(
        previousBalance: previousBalance,
        previousTransactions: previousTransactions,
        previousBudgets: List<_Budget>.of(_budgets),
        message: 'Transaction deleted',
      );
      return;
    }
    setState(() {
      if (isIncome) {
        _balance -= amount;
        _balance += result.amount;
      } else {
        _balance += amount;
        _balance -= result.amount;
      }
      final index = _transactions.indexOf(transaction);
      if (index >= 0) {
        _transactions[index] = isIncome
            ? _Transaction(
                title: 'Income updated',
                subtitle: 'Money in',
                amount: '+NPR ${_formatAmount(result.amount)}',
                icon: Icons.arrow_downward_rounded,
                color: const Color(0xFF16A34A),
                date: transaction.date,
                createdAt: transaction.createdAt,
              )
            : _Transaction(
                title: result.title.isEmpty ? 'Expense' : result.title,
                subtitle: result.category,
                amount: '-NPR ${_formatAmount(result.amount)}',
                icon: Icons.arrow_upward_rounded,
                color: const Color(0xFFDC2626),
                date: transaction.date,
                createdAt: transaction.createdAt,
              );
      }
    });
    await _saveData();
    _showUndo(
      previousBalance: previousBalance,
      previousTransactions: previousTransactions,
      previousBudgets: List<_Budget>.of(_budgets),
      message: 'Transaction updated',
    );
  }

  double _spentInCategory(String category) {
    var spent = 0.0;
    for (final transaction in _transactions) {
      if (transaction.amount.startsWith('-') &&
          transaction.subtitle == category) {
        spent +=
            double.tryParse(
              transaction.amount.replaceAll(RegExp(r'[^\d.]'), ''),
            ) ??
            0;
      }
    }
    return spent;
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
    LangScope.watch(context);

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            _buildDashboard(context),
            _ActivityPage(
              transactions: _transactions,
              onEdit: _editTransaction,
            ),
            _InsightsPage(
              transactions: _transactions,
              budgets: _budgets,
              balance: _balance,
              formatAmount: _formatAmount,
            ),
            _ProfilePage(
              userName: widget.userName,
              themeMode: widget.themeMode,
              onThemeModeChanged: widget.onThemeModeChanged,
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: tr('Home'),
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz_rounded),
            label: tr('Activity'),
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights_rounded),
            label: tr('Insights'),
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: tr('Profile'),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboard(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_loadError!, style: text.titleMedium),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                setState(() {
                  _isLoading = true;
                  _loadError = null;
                });
                _loadSavedData();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }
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
                        T(_greeting,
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
                    icon: Badge(
                      isLabelVisible: _hasUnread,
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
              T('Quick actions',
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
                      onTap: _showAddBudgetDialog,
                    ),
                  ),
                ],
              ),
              if (_budgets.isEmpty ||
                  !_transactions.any((t) => t.amount.startsWith('+')) ||
                  !_transactions.any((t) => t.amount.startsWith('-')))
                GettingStarted(
                  done: [
                    _transactions.any((t) => t.amount.startsWith('+')),
                    _transactions.any((t) => t.amount.startsWith('-')),
                    _budgets.isNotEmpty,
                  ],
                  actions: [_showAddMoneyDialog, _showAddExpenseDialog, _showAddBudgetDialog],
                ),
              if (_budgets.isNotEmpty) ...[
                const SizedBox(height: 20),
                _BudgetSummary(
                  budgets: _budgets,
                  spentInCategory: _spentInCategory,
                  formatAmount: _formatAmount,
                  onEdit: _editBudget,
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  T('Recent activity',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _selectedIndex = 1),
                    child: const T('See all'),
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
                  child: T('No recent activity',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              final transaction = _transactions[index];
              return _TransactionTile(
                transaction: transaction,
                onEdit: () => _editTransaction(transaction),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Budget {
  const _Budget({required this.category, required this.amount});

  final String category;
  final double amount;
}

class _BudgetResult {
  const _BudgetResult({required this.category, required this.amount});

  final String category;
  final double amount;
}

class _AddBudgetDialog extends StatefulWidget {
  const _AddBudgetDialog();

  @override
  State<_AddBudgetDialog> createState() => _AddBudgetDialogState();
}

class _AddBudgetDialogState extends State<_AddBudgetDialog> {
  final _amountController = TextEditingController();
  String _category = 'Food';

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const T('Set budget'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(label: T('Category')),
            items: const [
              DropdownMenuItem(value: 'Food', child: T('Food')),
              DropdownMenuItem(value: 'Transport', child: T('Transport')),
              DropdownMenuItem(value: 'Education', child: T('Education')),
              DropdownMenuItem(value: 'Shopping', child: T('Shopping')),
              DropdownMenuItem(value: 'Bills', child: T('Bills')),
              DropdownMenuItem(value: 'Other', child: T('Other')),
            ],
            onChanged: (value) => setState(() => _category = value ?? 'Other'),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('budget-amount'),
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monthly limit',
              prefixText: 'NPR ',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const T('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final amount = double.tryParse(_amountController.text.trim());
            if (amount == null || amount <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Enter a valid budget amount')),
              );
              return;
            }
            Navigator.of(context)
                .pop(_BudgetResult(category: _category, amount: amount));
          },
          child: const T('Save'),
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
      title: const T('Add expense'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('expense-title'),
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                label: T('Expense name'),
                hintText: 'Lunch, bus fare...',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(label: T('Category')),
              items: const [
                DropdownMenuItem(value: 'Food', child: T('Food')),
                DropdownMenuItem(value: 'Transport', child: T('Transport')),
                DropdownMenuItem(value: 'Education', child: T('Education')),
                DropdownMenuItem(value: 'Shopping', child: T('Shopping')),
                DropdownMenuItem(value: 'Bills', child: T('Bills')),
                DropdownMenuItem(value: 'Other', child: T('Other')),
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
                label: T('Amount'),
                prefixText: 'NPR ',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const T('Cancel'),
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
          child: const T('Add'),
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
      title: const T('Add income'),
      content: TextField(
        key: const Key('add-money-amount'),
        controller: _controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        autofocus: true,
        decoration: const InputDecoration(
          label: T('Amount'),
          prefixText: 'NPR ',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const T('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const T('Add'),
        ),
      ],
    );
  }
}

class _BudgetSummary extends StatelessWidget {
  const _BudgetSummary({
    required this.budgets,
    required this.spentInCategory,
    required this.formatAmount,
    required this.onEdit,
  });

  final List<_Budget> budgets;
  final double Function(String category) spentInCategory;
  final String Function(double amount) formatAmount;
  final ValueChanged<_Budget> onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Budget progress',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                '${budgets.length} ${budgets.length == 1 ? 'category' : 'categories'}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...budgets.map((budget) {
            final spent = spentInCategory(budget.category);
            final progress = budget.amount <= 0
                ? 0.0
                : (spent / budget.amount).clamp(0.0, 1.0);
            final overBudget = spent > budget.amount;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        budget.category,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'NPR ${formatAmount(spent)} / ${formatAmount(budget.amount)}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: overBudget
                                  ? colors.error
                                  : colors.onSurfaceVariant,
                              fontWeight: overBudget ? FontWeight.w700 : null,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit budget',
                            onPressed: () => onEdit(budget),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: colors.surfaceContainerHighest,
                      color: overBudget
                          ? colors.error
                          : const Color(0xFF7C3AED),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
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
              const T('Available balance',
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
              T(label,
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
  _Transaction({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.icon,
    required this.color,
    required this.date,
    this.createdAt,
  });

  final String title;
  final String subtitle;
  final String amount;
  final IconData icon;
  final Color color;
  final String date;
  final int? createdAt;
}

class _EditTransactionResult {
  const _EditTransactionResult({
    required this.title,
    required this.category,
    required this.amount,
  });

  final String title;
  final String category;
  final double amount;
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.transaction,
    this.onEdit,
  });

  final _Transaction transaction;
  final VoidCallback? onEdit;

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
                T(transaction.title,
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
          if (onEdit != null) ...[
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Edit transaction',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({
    required this.userName,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final String userName;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  late String _displayName;
  Uint8List? _photoBytes;
  String _phone = '';
  String _address = '';
  String _dateOfBirth = '';
  String _country = '';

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
    _loadPersonalInformation();
  }

  Future<void> _loadPersonalInformation() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _phone = preferences.getString('pingo_${uid}_phone') ?? '';
      _address = preferences.getString('pingo_${uid}_address') ?? '';
      _dateOfBirth = preferences.getString('pingo_${uid}_dob') ?? '';
      _country = preferences.getString('pingo_${uid}_country') ?? '';
    });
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

  Widget _detailRow(IconData icon, String label, String value) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          T(label, style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value.isEmpty ? 'Not added' : value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editPersonalInformation() async {
    final result = await showDialog<_PersonalInformationResult>(
      context: context,
      builder: (_) => _EditPersonalInformationDialog(
        name: _displayName,
        phone: _phone,
        address: _address,
        dateOfBirth: _dateOfBirth,
        country: _country,
      ),
    );
    if (result == null || result.name.trim().isEmpty || !mounted) return;

    try {
      await _auth?.currentUser?.updateDisplayName(result.name.trim());
      await _auth?.currentUser?.reload();
      if (!mounted) return;
      setState(() {
        _displayName = result.name.trim();
        _phone = result.phone.trim();
        _address = result.address.trim();
        _dateOfBirth = result.dateOfBirth.trim();
        _country = result.country.trim();
      });
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString('pingo_${uid}_phone', _phone);
        await preferences.setString('pingo_${uid}_address', _address);
        await preferences.setString('pingo_${uid}_dob', _dateOfBirth);
        await preferences.setString('pingo_${uid}_country', _country);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update your profile')),
      );
    }
  }

  Future<void> _showNotificationSettings() async {
    final preferences = await SharedPreferences.getInstance();
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    bool expenseAlerts = preferences.getBool('pingo_${uid}_expense_alerts') ?? true;
    bool budgetAlerts = preferences.getBool('pingo_${uid}_budget_alerts') ?? true;
    bool productUpdates =
        preferences.getBool('pingo_${uid}_product_updates') ?? false;
    bool emailAnalysis =
        preferences.getBool('pingo_${uid}_email_analysis') ?? false;
    String analysisFrequency =
        preferences.getString('pingo_${uid}_analysis_frequency') ?? 'weekly';
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notification settings',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Expense alerts'),
                  subtitle: const Text('Notify when spending is recorded'),
                  value: expenseAlerts,
                  onChanged: (value) =>
                      setSheetState(() => expenseAlerts = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Budget alerts'),
                  subtitle: const Text('Notify when budget limits are close'),
                  value: budgetAlerts,
                  onChanged: (value) =>
                      setSheetState(() => budgetAlerts = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Product updates'),
                  value: productUpdates,
                  onChanged: (value) =>
                      setSheetState(() => productUpdates = value),
                ),
                const Divider(height: 24),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Email me spending analysis'),
                  subtitle: const Text(
                    'Choose how often you want a summary and a practical suggestion.',
                  ),
                  value: emailAnalysis,
                  onChanged: (value) =>
                      setSheetState(() => emailAnalysis = value),
                ),
                if (emailAnalysis) ...[
                  Padding(
                    padding: const EdgeInsets.only(left: 16, right: 8),
                    child: DropdownButtonFormField<String>(
                      initialValue: analysisFrequency,
                      decoration: const InputDecoration(
                        labelText: 'Analysis frequency',
                        prefixIcon: Icon(Icons.schedule_rounded),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'daily',
                          child: Text('Daily analysis'),
                        ),
                        DropdownMenuItem(
                          value: 'weekly',
                          child: Text('Weekly analysis'),
                        ),
                      ],
                      onChanged: (value) => setSheetState(
                        () => analysisFrequency = value ?? 'weekly',
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 10, 8, 0),
                    child: Text(
                      'Each report can include a spending summary and a suggestion, such as reviewing your highest-spend category. Your choice is saved here; automatic email delivery needs a mail service.',
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () async {
                    await preferences.setBool(
                      'pingo_${uid}_expense_alerts',
                      expenseAlerts,
                    );
                    await preferences.setBool(
                      'pingo_${uid}_budget_alerts',
                      budgetAlerts,
                    );
                    await preferences.setBool(
                      'pingo_${uid}_product_updates',
                      productUpdates,
                    );
                    await preferences.setBool(
                      'pingo_${uid}_email_analysis',
                      emailAnalysis,
                    );
                    await preferences.setString(
                      'pingo_${uid}_analysis_frequency',
                      analysisFrequency,
                    );
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Save preferences'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showHelp() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              T('Help & support',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const ExpansionTile(
                title: Text('How do I add an expense?'),
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      'Open Home, choose Add expense, enter the amount, title, and category.',
                    ),
                  ),
                ],
              ),
              const ExpansionTile(
                title: Text('How do budgets work?'),
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      'Set a budget for a category. Pingo tracks matching expenses against that limit.',
                    ),
                  ),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.email_outlined),
                title: const T('Email support'),
                subtitle: const Text('prabin.codes@outlook.com'),
                onTap: () => Navigator.pop(sheetContext),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSecurity() async {
    final user = FirebaseAuth.instance.currentUser;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              T('Security',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.devices_rounded),
                title: const Text('Active device'),
                subtitle: Text(user?.email == null ? 'Current session' : 'Signed in as ${user!.email}'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.password_rounded),
                title: const Text('Reset password'),
                subtitle: const Text('Send a secure reset email'),
                onTap: () async {
                  if (user?.email != null) {
                    await FirebaseAuth.instance.sendPasswordResetEmail(
                      email: user!.email!,
                    );
                  }
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Password reset email sent'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDataPrivacy() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              T('Data & privacy',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.phone_android_rounded),
                title: Text('Stored by the app on this device'),
                subtitle: Text(
                  'Balance, transactions, budgets and profile details.',
                ),
              ),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.cloud_outlined),
                title: Text('Handled by Firebase'),
                subtitle: Text(
                  'Your sign-in account: name and email.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseLanguage() async {
    final code = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(children: [
        for (final l in const [('en', 'English'), ('ne', 'नेपाली')])
          SimpleDialogOption(
              onPressed: () => Navigator.pop(c, l.$1), child: Text(l.$2)),
      ]),
    );
    if (code == null) return;
    appLang.value = code;
    (await SharedPreferences.getInstance()).setString('pingo_lang', code);
  }

  Future<void> _deleteAccount() async {
    final password = TextEditingController();
    final entered = await showDialog<String>(
      context: context,
      builder: (c) => Disposer(controllers: [password], child: AlertDialog(
        title: const T('Delete account'),
        content: TextField(
          controller: password,
          obscureText: true,
          decoration: const InputDecoration(
            label: T('Password'),
            helperText: 'This permanently deletes your account.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const T('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, password.text),
              child: const T('Delete')),
        ],
      )),
    );
    final user = _auth?.currentUser;
    if (entered == null || entered.isEmpty || user?.email == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await user!.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: user.email!, password: entered));
      final prefs = await SharedPreferences.getInstance();
      final prefix = 'pingo_${user.uid}_';
      await user.delete();
      for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
        await prefs.remove(key);
      }
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not delete. Check your password and internet.')));
    }
  }

  Future<void> _showAppearance() async {
    final mode = await showModalBottomSheet<ThemeMode>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('System'),
              trailing: widget.themeMode == ThemeMode.system
                  ? const Icon(Icons.check_circle_rounded)
                  : null,
              onTap: () =>
                  Navigator.of(sheetContext).pop(ThemeMode.system),
            ),
            ListTile(
              title: const Text('Light'),
              trailing: widget.themeMode == ThemeMode.light
                  ? const Icon(Icons.check_circle_rounded)
                  : null,
              onTap: () =>
                  Navigator.of(sheetContext).pop(ThemeMode.light),
            ),
            ListTile(
              title: const Text('Dark'),
              trailing: widget.themeMode == ThemeMode.dark
                  ? const Icon(Icons.check_circle_rounded)
                  : null,
              onTap: () =>
                  Navigator.of(sheetContext).pop(ThemeMode.dark),
            ),
          ],
        ),
      ),
    );
    if (mode != null) widget.onThemeModeChanged(mode);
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
                T('Profile',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        colors.primaryContainer.withValues(alpha: 0.72),
                        colors.surfaceContainerLow,
                      ],
                    ),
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
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Divider(color: colors.outlineVariant),
                      _detailRow(Icons.phone_outlined, 'Phone', _phone),
                      _detailRow(
                        Icons.cake_outlined,
                        'Date of birth',
                        _readableDate(_dateOfBirth),
                      ),
                      _detailRow(Icons.home_outlined, 'Address', _address),
                      _detailRow(Icons.public_rounded, 'Country', _country),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                T('Account',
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
                      onTap: _editPersonalInformation,
                    ),
                    _ProfileMenuTile(
                      icon: Icons.lock_outline_rounded,
                      title: 'Security',
                      onTap: _showSecurity,
                    ),
                    _ProfileMenuTile(
                      icon: Icons.privacy_tip_outlined,
                      title: 'Data & privacy',
                      onTap: _showDataPrivacy,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                T('Preferences',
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
                      onTap: _showNotificationSettings,
                    ),
                    _ProfileMenuTile(
                      icon: Icons.palette_outlined,
                      title: 'Appearance',
                      onTap: _showAppearance,
                    ),
                    _ProfileMenuTile(
                      icon: Icons.help_outline_rounded,
                      title: 'Help & support',
                      onTap: _showHelp,
                    ),
                    _ProfileMenuTile(
                      icon: Icons.language_rounded,
                      title: 'Language',
                      onTap: _chooseLanguage,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextButton.icon(
                  onPressed: _deleteAccount,
                  icon: const Icon(Icons.delete_forever_rounded),
                  label: const T('Delete account'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error),
                ),
                OutlinedButton.icon(
                  key: const Key('profile-sign-out'),
                  onPressed: () => _auth?.signOut(),
                  icon: const Icon(Icons.logout_rounded),
                  label: const T('Sign out'),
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

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Reads a saved DD/MM/YYYY date. Returns null if it is not a real date.
DateTime? _parseDate(String value) {
  final match = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$')
      .firstMatch(value.trim());
  if (match == null) return null;
  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);
  final date = DateTime(year, month, day);
  if (date.day != day || date.month != month) return null;
  return date;
}

String _storedDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

String _readableDate(String value) {
  final date = _parseDate(value);
  if (date == null) return value;
  return '${date.day} ${_monthNames[date.month - 1]} ${date.year}';
}

class _PersonalInformationResult {
  const _PersonalInformationResult({
    required this.name,
    required this.phone,
    required this.address,
    required this.dateOfBirth,
    required this.country,
  });

  final String name;
  final String phone;
  final String address;
  final String dateOfBirth;
  final String country;
}

class _EditPersonalInformationDialog extends StatefulWidget {
  const _EditPersonalInformationDialog({
    required this.name,
    required this.phone,
    required this.address,
    required this.dateOfBirth,
    required this.country,
  });

  final String name;
  final String phone;
  final String address;
  final String dateOfBirth;
  final String country;

  @override
  State<_EditPersonalInformationDialog> createState() =>
      _EditPersonalInformationDialogState();
}

class _EditPersonalInformationDialogState
    extends State<_EditPersonalInformationDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _dateOfBirth;
  late final TextEditingController _country;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.name);
    _phone = TextEditingController(text: widget.phone);
    _address = TextEditingController(text: widget.address);
    _dateOfBirth = TextEditingController(text: widget.dateOfBirth);
    _country = TextEditingController(text: widget.country);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _dateOfBirth.dispose();
    _country.dispose();
    super.dispose();
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final first = DateTime(1900);
    var initial = _parseDate(_dateOfBirth.text) ?? DateTime(2005);
    if (initial.isBefore(first) || initial.isAfter(now)) {
      initial = DateTime(2005);
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    _dateOfBirth.text = _storedDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const T('Personal information'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('edit-profile-name-field'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (value) =>
                      value!.trim().isEmpty ? 'Enter your name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone number'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _address,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _dateOfBirth,
                  readOnly: true,
                  onTap: _pickDateOfBirth,
                  decoration: const InputDecoration(
                    labelText: 'Date of birth',
                    hintText: 'DD/MM/YYYY',
                    suffixIcon: Icon(Icons.calendar_today_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _country,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Country'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const T('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              _PersonalInformationResult(
                name: _name.text,
                phone: _phone.text,
                address: _address.text,
                dateOfBirth: _dateOfBirth.text,
                country: _country.text,
              ),
            );
          },
          child: const T('Save'),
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
      title: T(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: colors.onSurfaceVariant,
      ),
    );
  }
}

class _InsightsPage extends StatelessWidget {
  const _InsightsPage({
    required this.transactions,
    required this.budgets,
    required this.balance,
    required this.formatAmount,
  });

  final List<_Transaction> transactions;
  final List<_Budget> budgets;
  final double balance;
  final String Function(double amount) formatAmount;

  double get _income => transactions
      .where((item) => item.amount.startsWith('+'))
      .fold(0, (sum, item) {
        final amount =
            double.tryParse(item.amount.replaceAll(RegExp(r'[^\d.]'), '')) ??
                0;
        return sum + amount;
      });

  double get _expenses => transactions
      .where((item) => item.amount.startsWith('-'))
      .fold(0, (sum, item) {
        final amount =
            double.tryParse(item.amount.replaceAll(RegExp(r'[^\d.]'), '')) ??
                0;
        return sum + amount;
      });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final savingsRate =
        _income <= 0 ? 0 : ((_income - _expenses) / _income * 100);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              T('Insights',
                style: text.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colors.primary, colors.tertiary],
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    T('Available balance',
                      style: text.bodyMedium
                          ?.copyWith(color: colors.onPrimary),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'NPR ${formatAmount(balance)}',
                      style: text.headlineMedium?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _InsightMetric(
                      title: 'Income',
                      value: 'NPR ${formatAmount(_income)}',
                      color: const Color(0xFF16A34A),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _InsightMetric(
                      title: 'Expenses',
                      value: 'NPR ${formatAmount(_expenses)}',
                      color: const Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _InsightMetric(
                title: 'Savings rate',
                value: '${savingsRate.clamp(-999, 999).toStringAsFixed(1)}%',
                color: colors.primary,
              ),
              const SizedBox(height: 20),
              WeeklyReport([
                for (final t in transactions)
                  if (t.createdAt != null)
                    (
                      date: DateTime.fromMillisecondsSinceEpoch(t.createdAt!),
                      amount: double.tryParse(t.amount.replaceAll(RegExp(r'[^\d.]'), '')) ?? 0,
                      income: t.amount.startsWith('+'),
                      category: t.subtitle,
                    ),
              ]),
              T('Budget overview',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (budgets.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('No budgets have been set.'),
                  ),
                )
              else
                ...budgets.map(
                  (budget) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.pie_chart_outline_rounded),
                      title: Text(budget.category),
                      subtitle:
                          Text('NPR ${formatAmount(budget.amount)} limit'),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ],
    );
  }
}

class _InsightMetric extends StatelessWidget {
  const _InsightMetric({
    required this.title,
    required this.value,
    required this.color,
  });

  final String title;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          T(title, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _ActivityPage extends StatefulWidget {
  const _ActivityPage({
    required this.transactions,
    required this.onEdit,
  });

  final List<_Transaction> transactions;
  final ValueChanged<_Transaction> onEdit;

  @override
  State<_ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<_ActivityPage> {
  String _query = '';
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.transactions.where((transaction) {
      final matchesQuery =
          '${transaction.title} ${transaction.subtitle}'
              .toLowerCase()
              .contains(_query.toLowerCase());
      final matchesType = _filter == 'All'
          || (_filter == 'Income' && transaction.amount.startsWith('+'))
          || (_filter == 'Expense' && transaction.amount.startsWith('-'));
      return matchesQuery && matchesType;
    }).toList();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              T('Activity',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('activity-search'),
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Search transactions',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final filter in const ['All', 'Income', 'Expense'])
                    ChoiceChip(
                      label: Text(filter),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                ],
              ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          sliver: SliverList.separated(
            itemCount: filtered.isEmpty ? 1 : filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, index) => filtered.isEmpty
                ? const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No matching activity',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : _TransactionTile(
                    transaction: filtered[index],
                    onEdit: () => widget.onEdit(filtered[index]),
                  ),
          ),
        ),
      ],
    );
  }
}
