import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FinancaApp());
}

class TransactionEntry {
  final String id;
  final String description;
  final int cents;
  final bool income;
  final DateTime date;

  const TransactionEntry({
    required this.id,
    required this.description,
    required this.cents,
    required this.income,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'description': description,
    'cents': cents,
    'income': income,
    'date': date.toIso8601String(),
  };

  factory TransactionEntry.fromJson(Map<String, dynamic> json) => TransactionEntry(
    id: json['id'] as String,
    description: json['description'] as String,
    cents: json['cents'] as int,
    income: json['income'] as bool,
    date: DateTime.parse(json['date'] as String),
  );
}

String money(int cents) {
  final sign = cents < 0 ? '-' : '';
  final abs = cents.abs();
  final digits = (abs ~/ 100).toString();
  final grouped = digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');
  return '$sign\u0052\u0024 $grouped,${(abs % 100).toString().padLeft(2, '0')}';
}

int? parseMoney(String input) {
  var value = input.trim().replaceAll('R\u0024', '').replaceAll(' ', '');
  if (value.contains(',')) {
    value = value.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(value)) {
    value = value.replaceAll('.', '');
  }
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  final units = int.tryParse(parts.first);
  if (units == null || units > 9000000000000) return null;
  return units * 100 + (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
}

class FinancaApp extends StatefulWidget {
  const FinancaApp({super.key});
  @override
  State<FinancaApp> createState() => _FinancaAppState();
}

class _FinancaAppState extends State<FinancaApp> {
  final List<TransactionEntry> entries = [];
  bool hidden = true;
  bool loaded = false;
  int tab = 0;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final decoded = jsonDecode(prefs.getString('transactions_v1') ?? '[]') as List;
      entries.addAll(decoded.map((e) => TransactionEntry.fromJson(Map<String, dynamic>.from(e as Map))));
    } catch (_) {
      // Preserve the stored value if parsing fails; do not overwrite it automatically.
    }
    if (!mounted) return;
    setState(() {
      hidden = prefs.getBool('hidden_v1') ?? true;
      loaded = true;
    });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('transactions_v1', jsonEncode(entries.map((e) => e.toJson()).toList()));
  }

  Future<void> _togglePrivacy() async {
    setState(() => hidden = !hidden);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hidden_v1', hidden);
  }

  Future<void> _edit({TransactionEntry? existing}) async {
    final name = TextEditingController(text: existing?.description ?? '');
    final amount = TextEditingController(text: existing == null ? '' : money(existing.cents).replaceAll('R\u0024 ', ''));
    bool income = existing?.income ?? false;
    String? error;
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) return;
    final result = await showModalBottomSheet<TransactionEntry>(
      context: navigatorContext,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF18242C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, update) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(existing == null ? 'Adicionar transação' : 'Editar transação',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Despesa')),
              ButtonSegment(value: true, label: Text('Receita')),
            ],
            selected: {income},
            onSelectionChanged: (v) => update(() => income = v.first)),
          const SizedBox(height: 14),
          TextField(controller: name, maxLength: 80,
            decoration: const InputDecoration(labelText: 'Descrição', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Valor (R\u0024)', hintText: 'Ex.: 20,00', border: OutlineInputBorder())),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 8),
            child: Text(error!, style: const TextStyle(color: Color(0xFFFF8D91)))),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              final cents = parseMoney(amount.text);
              if (name.text.trim().isEmpty || cents == null || cents <= 0) {
                update(() => error = 'Informe uma descrição e um valor válido.');
                return;
              }
              Navigator.of(sheetContext).pop(TransactionEntry(
                id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                description: name.text.trim(), cents: cents, income: income,
                date: existing?.date ?? DateTime.now()));
            },
            child: const Padding(padding: EdgeInsets.all(12), child: Text('Salvar transação'))),
        ]))),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      entries.removeWhere((e) => e.id == result.id);
      entries.add(result);
    });
    await _save();
  }

  Future<void> _delete(TransactionEntry entry) async {
    setState(() => entries.removeWhere((e) => e.id == entry.id));
    await _save();
  }

  Widget _amount(int cents, {double size = 28}) => LayoutBuilder(builder: (context, constraints) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(hidden ? 'R\u0024 ••••••••' : money(cents), maxLines: 1, softWrap: false,
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthly = entries.where((e) => e.date.year == now.year && e.date.month == now.month).toList();
    final income = monthly.where((e) => e.income).fold<int>(0, (sum, e) => sum + e.cents);
    final expenses = monthly.where((e) => !e.income).fold<int>(0, (sum, e) => sum + e.cents);
    final sorted = [...monthly]..sort((a, b) => b.date.compareTo(a.date));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      title: 'Finança',
      theme: ThemeData(useMaterial3: true, brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF37D69B), brightness: Brightness.dark),
        scaffoldBackgroundColor: const Color(0xFF0C141A)),
      home: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(backgroundColor: const Color(0xFF0C141A), title: const Text('Finança', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white)), actions: [
          IconButton(tooltip: hidden ? 'Mostrar valores' : 'Ocultar valores',
            onPressed: _togglePrivacy, icon: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined)),
        ]),
        body: !loaded ? const Center(child: CircularProgressIndicator()) : SafeArea(child: ListView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
          children: [
            Text(tab == 0 ? 'Resumo do mês' : 'Transações', style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w700)),
            const SizedBox(height: 18),
            Card(color: const Color(0xFF18242C), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF37D69B), size: 19), SizedBox(width: 8), Text('Saldo do mês', style: TextStyle(color: Colors.white70))]), const SizedBox(height: 10), _amount(income - expenses, size: 36),
              const Divider(height: 30),
              const Text('Receitas', style: TextStyle(color: Color(0xFF37D69B))), _amount(income, size: 22),
              const SizedBox(height: 12), const Text('Despesas', style: TextStyle(color: Color(0xFFFF8D91))), _amount(expenses, size: 22),
            ]))),
            const SizedBox(height: 18),
            Text('Movimentações', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            if (sorted.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 28), child: Text('Nenhuma movimentação neste mês.')),
            for (final entry in sorted) Card(color: const Color(0xFF18242C), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), child: ListTile(
              title: Text(entry.description, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${entry.date.day.toString().padLeft(2, '0')}/${entry.date.month.toString().padLeft(2, '0')}/${entry.date.year}'),
              trailing: SizedBox(width: 130, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                Expanded(child: _amount(entry.income ? entry.cents : -entry.cents, size: 15)),
                PopupMenuButton<String>(onSelected: (action) => action == 'edit' ? _edit(existing: entry) : _delete(entry),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Editar')),
                    PopupMenuItem(value: 'delete', child: Text('Excluir')),
                  ]),
              ])),
            )),
          ],
        )),
        floatingActionButton: FloatingActionButton.extended(backgroundColor: const Color(0xFF37D69B), foregroundColor: const Color(0xFF081612), onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('Adicionar')),
        bottomNavigationBar: NavigationBar(backgroundColor: const Color(0xFF152128), selectedIndex: tab, onDestinationSelected: (value) => setState(() => tab = value),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Início'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Transações'),
          ]),
      ),
    );
  }
}
