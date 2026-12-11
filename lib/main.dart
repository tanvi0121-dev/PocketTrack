import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database_helper.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PocketTrack());
}

// APP

class PocketTrack extends StatefulWidget {
  const PocketTrack({super.key});

  @override
  State<PocketTrack> createState() => _PocketTrackState();
}

class _PocketTrackState extends State<PocketTrack> {
  bool isDarkMode = false;
  bool isThemeLoading = true;

  @override
  void initState() {
    super.initState();
    loadTheme();
  }

  Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      isDarkMode = prefs.getBool('isDarkMode') ?? false;
      isThemeLoading = false;
    });
  }

  Future<void> toggleTheme(bool value) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('isDarkMode', value);

    if (!mounted) return;

    setState(() {
      isDarkMode = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PocketTrack',

      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,

      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),

      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),

      home: isThemeLoading
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : HomeScreen(isDarkMode: isDarkMode, onThemeChanged: toggleTheme),
    );
  }
}

// EXPENSE MODEL
class Expense {
  final int? id;
  final String title;
  final String category;
  final double amount;
  final DateTime date;

  Expense({
    this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.date,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'category': category,
      'amount': amount,
      'date': date.toIso8601String(),
    };
  }

  factory Expense.fromMap(Map<String, dynamic> map) {
    return Expense(
      id: map['id'] as int,
      title: map['title'] as String,
      category: map['category'] as String,
      amount: (map['amount'] as num).toDouble(),
      date: DateTime.parse(map['date'] as String),
    );
  }
}

// HOME SCREEN

class HomeScreen extends StatefulWidget {
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;

  const HomeScreen({
    super.key,
    required this.isDarkMode,
    required this.onThemeChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Expense> expenses = [];
  bool isLoading = true;
  double monthlyBudget = 30000;
  final TextEditingController searchController = TextEditingController();
  String searchQuery = '';
  String selectedFilter = 'All';
  int selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    loadExpenses();
    loadBudget();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  // LOAD EXPENSES
  Future<void> loadExpenses() async {
    try {
      final data = await DatabaseHelper.instance.getExpenses();

      if (!mounted) return;

      setState(() {
        expenses = data.map((item) => Expense.fromMap(item)).toList();
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      showMessage('Unable to load expenses: $e');
    }
  }

  // LOAD BUDGET
  Future<void> loadBudget() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedBudget = prefs.getDouble('monthlyBudget');

      if (!mounted) return;

      setState(() {
        monthlyBudget = savedBudget ?? 30000;
      });
    } catch (e) {
      showMessage('Unable to load budget: $e');
    }
  }

  // SAVE BUDGET
  Future<void> saveBudget(double amount) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('monthlyBudget', amount);

      if (!mounted) return;

      setState(() {
        monthlyBudget = amount;
      });

      showMessage('Monthly budget updated!');
    } catch (e) {
      showMessage('Unable to save budget: $e');
    }
  }

  // MONTHLY EXPENSE CALCULATION
  double get totalExpenses {
    final now = DateTime.now();

    return expenses
        .where(
          (expense) =>
              expense.date.year == now.year && expense.date.month == now.month,
        )
        .fold(0.0, (sum, expense) => sum + expense.amount);
  }

  double get remainingBalance => monthlyBudget - totalExpenses;

  double get budgetProgress {
    if (monthlyBudget <= 0) return 0;
    return (totalExpenses / monthlyBudget).clamp(0.0, 1.0);
  }

  // FILTERED TRANSACTIONS
  List<Expense> get filteredExpenses {
    final now = DateTime.now();

    return expenses.where((expense) {
      final matchesSearch =
          expense.title.toLowerCase().contains(searchQuery.toLowerCase()) ||
          expense.category.toLowerCase().contains(searchQuery.toLowerCase());

      bool matchesDate = true;

      if (selectedFilter == 'Today') {
        matchesDate =
            expense.date.year == now.year &&
            expense.date.month == now.month &&
            expense.date.day == now.day;
      } else if (selectedFilter == 'This Month') {
        matchesDate =
            expense.date.year == now.year && expense.date.month == now.month;
      }

      return matchesSearch && matchesDate;
    }).toList();
  }

  // BUDGET ALERT
  void checkBudgetAlert() {
    if (monthlyBudget <= 0) return;

    if (totalExpenses >= monthlyBudget) {
      showMessage('Warning! Monthly budget exceeded!');
    } else if (totalExpenses >= monthlyBudget * 0.8) {
      showMessage('Alert! You have used 80% of your budget.');
    }
  }

  // EXPENSE DIALOG WITH DATE PICKER
  Future<Expense?> showExpenseDialog({Expense? expense}) async {
    final titleController = TextEditingController(text: expense?.title ?? '');

    final amountController = TextEditingController(
      text: expense?.amount.toString() ?? '',
    );

    String selectedCategory = expense?.category ?? 'Food';
    DateTime selectedDate = expense?.date ?? DateTime.now();

    try {
      return await showDialog<Expense>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: Text(expense == null ? 'Add Expense' : 'Edit Expense'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'Expense Title',
                          prefixIcon: Icon(Icons.edit),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),

                      TextField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Amount',
                          prefixIcon: Icon(Icons.currency_rupee),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),

                      DropdownButtonFormField<String>(
                        initialValue: selectedCategory,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          border: OutlineInputBorder(),
                        ),
                        items:
                            [
                              'Food',
                              'Travel',
                              'Shopping',
                              'Entertainment',
                              'Other',
                            ].map((category) {
                              return DropdownMenuItem(
                                value: category,
                                child: Text(category),
                              );
                            }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              selectedCategory = value;
                            });
                          }
                        },
                      ),

                      const SizedBox(height: 15),

                      // DATE PICKER
                      OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_month),
                        label: Text(
                          'Date: ${selectedDate.day}/'
                          '${selectedDate.month}/'
                          '${selectedDate.year}',
                        ),
                        onPressed: () async {
                          final pickedDate = await showDatePicker(
                            context: dialogContext,
                            initialDate: selectedDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now(),
                          );

                          if (pickedDate != null) {
                            setDialogState(() {
                              selectedDate = pickedDate;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      final title = titleController.text.trim();

                      final amount = double.tryParse(
                        amountController.text.trim(),
                      );

                      if (title.isEmpty ||
                          amount == null ||
                          !amount.isFinite ||
                          amount <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Enter a valid title and amount!'),
                          ),
                        );
                        return;
                      }

                      Navigator.pop(
                        dialogContext,
                        Expense(
                          id: expense?.id,
                          title: title,
                          category: selectedCategory,
                          amount: amount,
                          date: selectedDate,
                        ),
                      );
                    },
                    child: Text(expense == null ? 'Add' : 'Update'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      titleController.dispose();
      amountController.dispose();
    }
  }

  // ADD EXPENSE
  Future<void> addExpense() async {
    final result = await showExpenseDialog();

    if (result == null) return;

    try {
      final id = await DatabaseHelper.instance.insertExpense(
        result.toMap()..remove('id'),
      );

      if (!mounted) return;

      setState(() {
        expenses.insert(
          0,
          Expense(
            id: id,
            title: result.title,
            category: result.category,
            amount: result.amount,
            date: result.date,
          ),
        );
      });

      showMessage('Expense added successfully!');
      checkBudgetAlert();
    } catch (e) {
      showMessage('Unable to save expense: $e');
    }
  }

  // EDIT EXPENSE
  Future<void> editExpense(Expense expense) async {
    final result = await showExpenseDialog(expense: expense);

    if (result == null || expense.id == null) return;

    try {
      await DatabaseHelper.instance.updateExpense(
        expense.id!,
        result.toMap()..remove('id'),
      );

      if (!mounted) return;

      setState(() {
        final index = expenses.indexWhere((item) => item.id == expense.id);

        if (index != -1) {
          expenses[index] = Expense(
            id: expense.id,
            title: result.title,
            category: result.category,
            amount: result.amount,
            date: result.date,
          );
        }
      });

      showMessage('Expense updated successfully!');
      checkBudgetAlert();
    } catch (e) {
      showMessage('Unable to update expense: $e');
    }
  }

  // DELETE EXPENSE
  Future<void> deleteExpense(Expense expense) async {
    if (expense.id == null) return;

    try {
      await DatabaseHelper.instance.deleteExpense(expense.id!);

      if (!mounted) return;

      setState(() {
        expenses.removeWhere((item) => item.id == expense.id);
      });

      showMessage('Expense deleted successfully!');
    } catch (e) {
      showMessage('Unable to delete expense: $e');
    }
  }

  // BUDGET DIALOG
  Future<void> showBudgetDialog() async {
    final controller = TextEditingController(
      text: monthlyBudget.toStringAsFixed(0),
    );

    try {
      final result = await showDialog<double>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Set Monthly Budget'),
            content: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Monthly Budget',
                prefixIcon: Icon(Icons.currency_rupee),
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  final amount = double.tryParse(controller.text.trim());

                  if (amount == null || !amount.isFinite || amount <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Enter a valid budget amount.'),
                      ),
                    );
                    return;
                  }

                  Navigator.pop(dialogContext, amount);
                },
                child: const Text('Save Budget'),
              ),
            ],
          );
        },
      );

      if (result != null) {
        await saveBudget(result);
      }
    } finally {
      controller.dispose();
    }
  }

  // SNACKBAR
  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  // CATEGORY ICON
  IconData getCategoryIcon(String category) {
    switch (category) {
      case 'Food':
        return Icons.restaurant;
      case 'Travel':
        return Icons.directions_bus;
      case 'Shopping':
        return Icons.shopping_bag;
      case 'Entertainment':
        return Icons.movie;
      default:
        return Icons.category;
    }
  }

  // CATEGORY COLOR
  Color getCategoryColor(String category) {
    switch (category) {
      case 'Food':
        return Colors.orange;
      case 'Travel':
        return Colors.blue;
      case 'Shopping':
        return Colors.pink;
      case 'Entertainment':
        return Colors.purple;
      default:
        return Colors.teal;
    }
  }

  // EXPENSE LIST
  Widget buildExpenseList() {
    if (expenses.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Column(
          children: [
            Icon(Icons.receipt_long, size: 55, color: Colors.grey),
            SizedBox(height: 10),
            Text('No expenses yet!', style: TextStyle(color: Colors.grey)),
            Text(
              'Tap + to add your first expense.',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: expenses.length,
      itemBuilder: (context, index) {
        final expense = expenses[index];

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: getCategoryColor(
                expense.category,
              ).withValues(alpha: 0.15),
              child: Icon(
                getCategoryIcon(expense.category),
                color: getCategoryColor(expense.category),
              ),
            ),
            title: Text(
              expense.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '${expense.category} • '
              '${expense.date.day}/${expense.date.month}/${expense.date.year}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '₹${expense.amount.toStringAsFixed(0)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: Colors.deepPurple,
                  ),
                  onPressed: () => editExpense(expense),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => deleteExpense(expense),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // SUMMARY CARD
  Widget summaryCard(String title, String amount, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 5),
          Text(
            amount,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ],
      ),
    );
  }

  // HOME DASHBOARD
  Widget buildDashboard() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Welcome Back! 👋',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(22),
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.deepPurple,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Remaining Balance',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 10),
                Text(
                  '₹${remainingBalance.toStringAsFixed(0)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                LinearProgressIndicator(
                  value: budgetProgress,
                  backgroundColor: Colors.white30,
                  color: Colors.white,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(10),
                ),
                const SizedBox(height: 8),
                Text(
                  '₹${totalExpenses.toStringAsFixed(0)} spent '
                  'of ₹${monthlyBudget.toStringAsFixed(0)}',
                  style: const TextStyle(color: Colors.white70),
                ),
                if (totalExpenses >= monthlyBudget)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(
                      'Budget exceeded!',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                else if (totalExpenses >= monthlyBudget * 0.8)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(
                      'You have used 80% of your budget.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: summaryCard(
                    'Monthly Budget',
                    '₹${monthlyBudget.toStringAsFixed(0)}',
                    Icons.account_balance_wallet,
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: summaryCard(
                    'This Month',
                    '₹${totalExpenses.toStringAsFixed(0)}',
                    Icons.money_off,
                    Colors.orange,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 25),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Recent Transactions',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 10),
          buildExpenseList(),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  // HISTORY PAGE
  Widget buildHistory() {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Transactions',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: searchController,
            decoration: InputDecoration(
              hintText: 'Search expenses...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  searchController.clear();
                  setState(() => searchQuery = '');
                },
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            onChanged: (value) {
              setState(() => searchQuery = value);
            },
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'All', label: Text('All')),
              ButtonSegment(value: 'Today', label: Text('Today')),
              ButtonSegment(value: 'This Month', label: Text('This Month')),
            ],
            selected: {selectedFilter},
            onSelectionChanged: (values) {
              setState(() {
                selectedFilter = values.first;
              });
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: filteredExpenses.isEmpty
              ? const Center(child: Text('No matching transactions found.'))
              : ListView.builder(
                  itemCount: filteredExpenses.length,
                  itemBuilder: (context, index) {
                    final expense = filteredExpenses[index];

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: getCategoryColor(
                            expense.category,
                          ).withValues(alpha: 0.15),
                          child: Icon(
                            getCategoryIcon(expense.category),
                            color: getCategoryColor(expense.category),
                          ),
                        ),
                        title: Text(expense.title),
                        subtitle: Text(
                          '${expense.category} • '
                          '${expense.date.day}/${expense.date.month}/${expense.date.year}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('₹${expense.amount.toStringAsFixed(0)}'),
                            IconButton(
                              icon: const Icon(Icons.edit),
                              onPressed: () => editExpense(expense),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              onPressed: () => deleteExpense(expense),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // CATEGORY TOTAL
  double getCategoryTotal(String category) {
    final now = DateTime.now();

    return expenses
        .where(
          (expense) =>
              expense.category == category &&
              expense.date.year == now.year &&
              expense.date.month == now.month,
        )
        .fold(0.0, (sum, expense) => sum + expense.amount);
  }

  // MONTHLY REPORT SUMMARY
  Widget buildMonthlyReportCard() {
    final now = DateTime.now();
    final monthExpenses = expenses.where((expense) {
      return expense.date.year == now.year && expense.date.month == now.month;
    }).toList();

    final categoryTotals = <String, double>{};
    for (final expense in monthExpenses) {
      categoryTotals[expense.category] =
          (categoryTotals[expense.category] ?? 0) + expense.amount;
    }

    String highestCategory = 'No spending yet';
    double highestAmount = 0;

    for (final entry in categoryTotals.entries) {
      if (entry.value > highestAmount) {
        highestAmount = entry.value;
        highestCategory = entry.key;
      }
    }

    final isOverBudget = totalExpenses > monthlyBudget;
    final monthName = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ][now.month - 1];

    Widget reportRow(String label, String value, {bool emphasize = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              value,
              style: TextStyle(
                fontWeight: emphasize ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.summarize_outlined, color: Colors.deepPurple),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$monthName ${now.year} Report',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            reportRow(
              'Total spent',
              '₹${totalExpenses.toStringAsFixed(2)}',
              emphasize: true,
            ),
            reportRow('Monthly budget', '₹${monthlyBudget.toStringAsFixed(2)}'),
            reportRow(
              isOverBudget ? 'Amount over budget' : 'Budget remaining',
              '₹${remainingBalance.abs().toStringAsFixed(2)}',
            ),
            reportRow('Transactions', '${monthExpenses.length}'),
            reportRow('Highest spending category', highestCategory),
            if (highestAmount > 0)
              reportRow(
                'Spent in $highestCategory',
                '₹${highestAmount.toStringAsFixed(2)}',
              ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: budgetProgress,
                minHeight: 9,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest,
                color: isOverBudget ? Colors.red : Colors.deepPurple,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isOverBudget
                  ? 'You have exceeded your monthly budget.'
                  : '${(budgetProgress * 100).toStringAsFixed(1)}% of your budget used.',
              style: TextStyle(
                color: isOverBudget ? Colors.red : null,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ANALYTICS PAGE
  Widget buildAnalytics() {
    final categories = ['Food', 'Travel', 'Shopping', 'Entertainment', 'Other'];

    final usedCategories = categories
        .where((category) => getCategoryTotal(category) > 0)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Analytics Overview',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),
          summaryCard(
            'This Month',
            '₹${totalExpenses.toStringAsFixed(2)}',
            Icons.account_balance_wallet,
            Colors.deepPurple,
          ),
          const SizedBox(height: 20),
          buildMonthlyReportCard(),
          const SizedBox(height: 25),
          const Text(
            'Category Breakdown',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 15),
          if (totalExpenses == 0)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: Text(
                  'No expense data for this month yet.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 240,
              child: PieChart(
                PieChartData(
                  centerSpaceRadius: 65,
                  sectionsSpace: 4,
                  sections: usedCategories.map((category) {
                    final amount = getCategoryTotal(category);
                    final percentage = amount / totalExpenses * 100;

                    return PieChartSectionData(
                      color: getCategoryColor(category),
                      value: amount,
                      title: '${percentage.toStringAsFixed(1)}%',
                      radius: 55,
                      titleStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 15),
            ...usedCategories.map((category) {
              final amount = getCategoryTotal(category);
              final percentage = amount / totalExpenses * 100;

              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: getCategoryColor(category),
                    radius: 9,
                  ),
                  title: Text(category),
                  subtitle: Text(
                    '${percentage.toStringAsFixed(1)}% of spending',
                  ),
                  trailing: Text(
                    '₹${amount.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 30),
          buildMonthlySpendingChart(),
        ],
      ),
    );
  }

  // MONTHLY BAR CHART
  Widget buildMonthlySpendingChart() {
    final now = DateTime.now();

    final months = List.generate(
      6,
      (index) => DateTime(now.year, now.month - 5 + index),
    );

    final totals = months.map((month) {
      return expenses
          .where(
            (expense) =>
                expense.date.year == month.year &&
                expense.date.month == month.month,
          )
          .fold<double>(0, (sum, expense) => sum + expense.amount);
    }).toList();

    final highest = totals.fold<double>(
      0,
      (previous, amount) => amount > previous ? amount : previous,
    );

    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Monthly Spending',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 260,
          child: BarChart(
            BarChartData(
              maxY: highest == 0 ? 100 : highest * 1.2,
              minY: 0,
              gridData: const FlGridData(show: true),
              borderData: FlBorderData(show: false),
              barGroups: List.generate(6, (index) {
                return BarChartGroupData(
                  x: index,
                  barRods: [
                    BarChartRodData(
                      toY: totals[index],
                      color: Colors.deepPurple,
                      width: 22,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ],
                );
              }),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: true, reservedSize: 45),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();

                      if (index < 0 || index >= 6) {
                        return const SizedBox();
                      }

                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          monthNames[months[index].month - 1],
                          style: const TextStyle(fontSize: 11),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // EXPORT ALL EXPENSES AS CSV
  Future<void> exportExpensesToCsv() async {
    if (expenses.isEmpty) {
      showMessage('No expenses available to export.');
      return;
    }

    try {
      final rows = <List<dynamic>>[
        ['ID', 'Title', 'Category', 'Amount (INR)', 'Date'],
        ...expenses.map(
          (expense) => [
            expense.id ?? '',
            expense.title,
            expense.category,
            expense.amount.toStringAsFixed(2),
            '${expense.date.year}-'
                '${expense.date.month.toString().padLeft(2, '0')}-'
                '${expense.date.day.toString().padLeft(2, '0')}',
          ],
        ),
      ];

      final csvContent = const ListToCsvConverter().convert(rows);
      final directory = await getTemporaryDirectory();
      final now = DateTime.now();
      final fileName =
          'pockettrack_expenses_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.csv';
      final file = File('${directory.path}/$fileName');

      // UTF-8 BOM helps spreadsheet apps display Indian/Unicode text correctly.
      await file.writeAsString('\uFEFF$csvContent', flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'PocketTrack expense report',
          subject: 'PocketTrack Expenses',
        ),
      );
    } catch (e) {
      showMessage('Unable to export CSV: $e');
    }
  }

  // SETTINGS
  Widget buildSettings() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Settings',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 20),
        Card(
          child: ListTile(
            leading: const CircleAvatar(
              child: Icon(Icons.account_balance_wallet),
            ),
            title: const Text('Monthly Budget'),
            subtitle: Text('₹${monthlyBudget.toStringAsFixed(0)}'),
            trailing: const Icon(Icons.edit),
            onTap: showBudgetDialog,
          ),
        ),
        const SizedBox(height: 15),
        Card(
          child: SwitchListTile(
            secondary: Icon(
              widget.isDarkMode ? Icons.dark_mode : Icons.light_mode,
              color: Colors.deepPurple,
            ),
            title: const Text('Dark Mode'),
            subtitle: Text(
              widget.isDarkMode
                  ? 'Dark theme is enabled'
                  : 'Light theme is enabled',
            ),
            value: widget.isDarkMode,
            onChanged: widget.onThemeChanged,
          ),
        ),
        const SizedBox(height: 15),
        const Card(
          child: ListTile(
            leading: Icon(
              Icons.notifications_active_outlined,
              color: Colors.deepPurple,
            ),
            title: Text('Budget Alerts'),
            subtitle: Text('Warnings at 80% and 100% of budget'),
          ),
        ),
        const SizedBox(height: 15),
        Card(
          child: ListTile(
            leading: const Icon(
              Icons.file_download_outlined,
              color: Colors.deepPurple,
            ),
            title: const Text('Export Expenses'),
            subtitle: const Text('Share all transactions as a CSV file'),
            trailing: const Icon(Icons.chevron_right),
            onTap: exportExpensesToCsv,
          ),
        ),
        const SizedBox(height: 15),
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('About PocketTrack'),
            subtitle: Text('Personal Expense Tracker'),
          ),
        ),
      ],
    );
  }

  // SELECT PAGE
  Widget getSelectedPage() {
    switch (selectedIndex) {
      case 0:
        return buildDashboard();
      case 1:
        return buildHistory();
      case 2:
        return buildAnalytics();
      case 3:
        return buildSettings();
      default:
        return buildDashboard();
    }
  }

  // MAIN BUILD
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'PocketTrack 💰',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : getSelectedPage(),
      floatingActionButton: FloatingActionButton(
        onPressed: addExpense,
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
            icon: Icon(Icons.bar_chart),
            label: 'Analytics',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
